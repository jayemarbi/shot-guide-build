import AVFoundation
import CoreImage
import Vision













enum MaskMaker {
    enum MaskError: Error {
        case noVideo
        case cannotRead
        case cannotWrite
    }


    static let shortSide: CGFloat = 1080

    static let closestWindow: CGFloat = 0.25

    static let wholeFrameAbove: CGFloat = 0.7

    static func makeMask(for clipURL: URL, to maskURL: URL, look: CubeLUT? = nil) async throws {
        let asset = AVURLAsset(url: clipURL)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw MaskError.noVideo
        }
        let naturalSize = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let frameRate = try await track.load(.nominalFrameRate)


        let orientation = Self.orientation(of: transform)
        let sideways = orientation == .left || orientation == .right
        let upright = sideways ? CGSize(width: naturalSize.height, height: naturalSize.width) : naturalSize
        let scale = shortSide / max(min(upright.width, upright.height), 1)
        let width = Int((upright.width * scale / 2).rounded()) * 2
        let height = Int((upright.height * scale / 2).rounded()) * 2

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw MaskError.cannotRead }
        reader.add(output)

        try? FileManager.default.removeItem(at: maskURL)
        let writer = try AVAssetWriter(outputURL: maskURL, fileType: .mov)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ])
        guard writer.canAdd(input) else { throw MaskError.cannotWrite }
        writer.add(input)

        guard reader.startReading() else { throw reader.error ?? MaskError.cannotRead }
        guard writer.startWriting() else { throw writer.error ?? MaskError.cannotWrite }


        let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
        let cutout = VNGeneratePersonSegmentationRequest()
        cutout.qualityLevel = .balanced
        cutout.outputPixelFormat = kCVPixelFormatType_OneComponent8


        let handler = VNSequenceRequestHandler()
        let finder = VNDetectHumanRectanglesRequest()
        finder.upperBodyOnly = false

        let findEvery = frameRate >= 50 ? 2 : 1
        var window = Window.whole
        var lastSeen = -1_000
        let holdFrames = Int(max(frameRate, 24))
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let black = CIImage(color: .black).cropped(to: bounds)
        var started = false
        var written = 0
        var frameIndex = 0
        var lookPool: CVPixelBufferPool? = nil


        let tileCutout = VNGeneratePersonSegmentationRequest()
        tileCutout.qualityLevel = .balanced
        tileCutout.outputPixelFormat = kCVPixelFormatType_OneComponent8
        var searchedFrames = 0
        let searchLimit = Int(max(frameRate, 24)) * 4

        while let sample = output.copyNextSampleBuffer() {
            guard let frame = CMSampleBufferGetImageBuffer(sample) else { continue }
            let time = CMSampleBufferGetPresentationTimeStamp(sample)
            if !started {

                writer.startSession(atSourceTime: CMTimeMinimum(time, .zero))
                started = true
            }
            while !input.isReadyForMoreMediaData {
                if writer.status == .failed {
                    reader.cancelReading()
                    try? FileManager.default.removeItem(at: maskURL)
                    throw writer.error ?? MaskError.cannotWrite
                }
                try await Task.sleep(nanoseconds: 2_000_000)
            }
            guard let pool = adaptor.pixelBufferPool else { throw MaskError.cannotWrite }

            let appended: Bool = autoreleasepool {
                let thisFrame = frameIndex
                var finderSawYou = false
                var source = frame
                if let look, let graded = Self.graded(frame, look: look, context: context, pool: &lookPool) {
                    source = graded
                }

                var full = CIImage(cvPixelBuffer: source).oriented(orientation)
                full = full.transformed(by: CGAffineTransform(translationX: -full.extent.minX, y: -full.extent.minY))
                let fullSize = full.extent.size
                guard fullSize.width > 0, fullSize.height > 0 else { return false }


                if frameIndex % findEvery == 0 {
                    let small = full.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                    let found = (try? VNImageRequestHandler(ciImage: small, options: [:]).perform([finder])) != nil
                    let people = found ? (finder.results ?? []).map(\.boundingBox) : []
                    if let target = Window.around(people) {
                        window = window.following(target)
                        lastSeen = frameIndex
                        finderSawYou = true
                    } else if frameIndex - lastSeen > holdFrames {

                        window = .whole
                    }
                }
                frameIndex += 1



                let used = window
                let lost = used == .whole && thisFrame - lastSeen > holdFrames
                let searching = lost && (searchedFrames < searchLimit || thisFrame % Int(max(frameRate, 24)) == 0)
                var combined = black
                if searching {



                    searchedFrames += 1
                    var boxes: [CGRect] = []
                    for tile in Window.tiles {
                        let tileArea = CGRect(x: tile.x * fullSize.width, y: tile.y * fullSize.height,
                                              width: tile.size * fullSize.width, height: tile.size * fullSize.height)
                        let tileZoom = CGFloat(width) / max(tileArea.width, 1)
                        let tilePart = full.cropped(to: tileArea)
                            .transformed(by: CGAffineTransform(translationX: -tileArea.minX, y: -tileArea.minY))
                            .transformed(by: CGAffineTransform(scaleX: tileZoom, y: tileZoom))
                        guard (try? VNImageRequestHandler(ciImage: tilePart, options: [:]).perform([tileCutout])) != nil,
                              let tileBuffer = tileCutout.results?.first?.pixelBuffer else { continue }
                        if let box = Self.personBox(in: tileBuffer, window: tile) {
                            boxes.append(box)
                        }
                        let tileMask = CIImage(cvPixelBuffer: tileBuffer)
                        guard tileMask.extent.width > 0, tileMask.extent.height > 0 else { continue }
                        let placedTile = tileMask
                            .transformed(by: CGAffineTransform(scaleX: tile.size * CGFloat(width) / tileMask.extent.width,
                                                               y: tile.size * CGFloat(height) / tileMask.extent.height))
                            .transformed(by: CGAffineTransform(translationX: tile.x * CGFloat(width),
                                                               y: tile.y * CGFloat(height)))
                        combined = placedTile.applyingFilter("CIMaximumCompositing",
                                                             parameters: [kCIInputBackgroundImageKey: combined])
                    }
                    if let target = Window.around(boxes) {
                        lastSeen = thisFrame
                        window = target
                        searchedFrames = 0
                    }
                } else {
                    let area = CGRect(x: used.x * fullSize.width, y: used.y * fullSize.height,
                                      width: used.size * fullSize.width, height: used.size * fullSize.height)
                    let zoom = CGFloat(width) / max(area.width, 1)
                    let part = full.cropped(to: area)
                        .transformed(by: CGAffineTransform(translationX: -area.minX, y: -area.minY))
                        .transformed(by: CGAffineTransform(scaleX: zoom, y: zoom))
                    guard (try? handler.perform([cutout], on: part)) != nil,
                          let maskBuffer = cutout.results?.first?.pixelBuffer else { return false }
                    let mask = CIImage(cvPixelBuffer: maskBuffer)
                    guard mask.extent.width > 0, mask.extent.height > 0 else { return false }



                    if let box = Self.personBox(in: maskBuffer, window: used) {
                        lastSeen = thisFrame
                        searchedFrames = 0
                        if !finderSawYou, let target = Window.around([box]) {
                            window = window.following(target)
                        }
                    }


                    combined = mask
                        .transformed(by: CGAffineTransform(scaleX: used.size * CGFloat(width) / mask.extent.width,
                                                           y: used.size * CGFloat(height) / mask.extent.height))
                        .transformed(by: CGAffineTransform(translationX: used.x * CGFloat(width),
                                                           y: used.y * CGFloat(height)))
                        .composited(over: black)
                }
                let fitted = combined
                    .cropped(to: bounds)
                    .applyingFilter("CIColorMatrix", parameters: [
                        "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                        "inputGVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                        "inputBVector": CIVector(x: 1, y: 0, z: 0, w: 0),
                        "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1)
                    ])
                var buffer: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
                guard let buffer else { return false }
                context.render(fitted, to: buffer, bounds: bounds, colorSpace: nil)
                return adaptor.append(buffer, withPresentationTime: time)
            }
            if appended {
                written += 1
            }
        }

        input.markAsFinished()
        if reader.status == .failed || written == 0 {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: maskURL)
            throw reader.error ?? MaskError.cannotRead
        }
        await writer.finishWriting()
        guard writer.status == .completed else {
            try? FileManager.default.removeItem(at: maskURL)
            throw writer.error ?? MaskError.cannotWrite
        }
    }



    struct Window: Equatable {
        var x: CGFloat
        var y: CGFloat
        var size: CGFloat

        static let whole = Window(x: 0, y: 0, size: 1)


        static let tiles: [Window] = [
            Window(x: 0, y: 0, size: 0.6), Window(x: 0.4, y: 0, size: 0.6),
            Window(x: 0, y: 0.4, size: 0.6), Window(x: 0.4, y: 0.4, size: 0.6)
        ]



        static func around(_ people: [CGRect]) -> Window? {
            guard let first = people.first else { return nil }
            let box = people.dropFirst().reduce(first) { $0.union($1) }
            let wide = box.width * 1.6
            let tall = box.height * 1.3
            let size = min(max(max(wide, tall), MaskMaker.closestWindow), 1)
            if size >= MaskMaker.wholeFrameAbove {
                return .whole
            }
            return Window(x: box.midX - size / 2, y: box.midY - size / 2, size: size).insideFrame()
        }


        func insideFrame() -> Window {
            Window(x: min(max(x, 0), 1 - size), y: min(max(y, 0), 1 - size), size: size)
        }

        func contains(_ other: Window) -> Bool {
            other.x >= x - 0.0001 && other.y >= y - 0.0001
                && other.x + other.size <= x + size + 0.0001 && other.y + other.size <= y + size + 0.0001
        }



        func following(_ target: Window) -> Window {
            let eased = Window(x: x + (target.x - x) * 0.3, y: y + (target.y - y) * 0.3,
                               size: size + (target.size - size) * 0.3).insideFrame()
            return eased.contains(target) ? eased : target
        }
    }




    static func personBox(in mask: CVPixelBuffer, window: Window) -> CGRect? {
        CVPixelBufferLockBaseAddress(mask, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(mask) else { return nil }
        let width = CVPixelBufferGetWidth(mask)
        let height = CVPixelBufferGetHeight(mask)
        let rowBytes = CVPixelBufferGetBytesPerRow(mask)
        guard width > 0, height > 0, rowBytes >= width else { return nil }
        let pixels = base.assumingMemoryBound(to: UInt8.self)
        let step = 4
        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        var found = 0
        var looked = 0
        var y = 0
        while y < height {
            let row = pixels + y * rowBytes
            var x = 0
            while x < width {
                looked += 1
                if row[x] > 127 {
                    found += 1
                    minX = min(minX, x)
                    maxX = max(maxX, x)
                    minY = min(minY, y)
                    maxY = max(maxY, y)
                }
                x += step
            }
            y += step
        }

        guard found >= 8, Double(found) / Double(max(looked, 1)) >= 0.002 else { return nil }
        let across = CGFloat(width)
        let down = CGFloat(height)
        let left = window.x + CGFloat(minX) / across * window.size
        let right = window.x + CGFloat(min(maxX + step, width)) / across * window.size

        let bottom = window.y + (1 - CGFloat(min(maxY + step, height)) / down) * window.size
        let top = window.y + (1 - CGFloat(minY) / down) * window.size
        guard right > left, top > bottom else { return nil }
        return CGRect(x: left, y: bottom, width: right - left, height: top - bottom)
    }


    static func graded(_ frame: CVPixelBuffer, look: CubeLUT, context: CIContext, pool: inout CVPixelBufferPool?) -> CVPixelBuffer? {
        if pool == nil {
            let attributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: CVPixelBufferGetWidth(frame),
                kCVPixelBufferHeightKey as String: CVPixelBufferGetHeight(frame),
                kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()
            ]
            CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool)
        }
        guard let pool else { return nil }
        var out: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &out)
        guard let out else { return nil }
        context.render(look.apply(to: CIImage(cvPixelBuffer: frame, options: [.colorSpace: NSNull()])), to: out)
        return out
    }


    static func orientation(of transform: CGAffineTransform) -> CGImagePropertyOrientation {
        let degrees = Int((atan2(Double(transform.b), Double(transform.a)) * 180 / Double.pi).rounded())
        switch degrees {
        case 90: return .right
        case -90: return .left
        case 180, -180: return .down
        default: return .up
        }
    }
}
