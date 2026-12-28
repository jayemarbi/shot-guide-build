import AVFoundation
import VideoToolbox








final class LogRecorder: NSObject {
    let videoOutput = AVCaptureVideoDataOutput()
    let audioOutput = AVCaptureAudioDataOutput()
    private let queue = DispatchQueue(label: "shotguide.camera.log", qos: .userInitiated)


    struct Take {
        let url: URL

        let transform: CGAffineTransform
        let fps: Int
        let metadata: [AVMetadataItem]

        let audioSettings: [String: Any]?

        let clock: CMClock
    }

    enum RecorderError: LocalizedError {
        case cannotWrite
        var errorDescription: String? { "The movie couldn't be written." }
    }


    private var take: Take?
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var audioInput: AVAssetWriterInput?
    private var sessionStart: CMTime = .invalid
    private var lastVideoEnd: CMTime = .invalid
    private var started = false
    private var failed = false
    private var onStarted: ((Double) -> Void)?
    private var onFailed: ((String, Bool, URL?) -> Void)?

    private var stopTime: CMTime = .invalid
    private var stopCompletion: ((URL?, String?) -> Void)?

    private var audioFormat: CMAudioFormatDescription?



    private var pendingAudio: [CMSampleBuffer] = []




    private var pressTime: CMTime = .invalid
    private var pressedAt: Date? = nil

    private static let pressWait: TimeInterval = 2.5

    private static let audioKept = CMTime(seconds: 3, preferredTimescale: 600)

    private static let audioWaitingLimit = 600

    private var takeNumber = 0

    override init() {
        super.init()

        videoOutput.alwaysDiscardsLateVideoFrames = false
        videoOutput.setSampleBufferDelegate(self, queue: queue)
        audioOutput.setSampleBufferDelegate(self, queue: queue)
    }



    func chooseTenBit() -> Bool {
        let tenBit = kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange
        guard videoOutput.availableVideoPixelFormatTypes.contains(tenBit) else { return false }
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: tenBit]
        return true
    }





    func start(_ take: Take, onStarted: @escaping (Double) -> Void, onFailed: @escaping (String, Bool, URL?) -> Void) {

        let pressed = CMClockGetTime(take.clock)
        queue.async {
            self.clear()
            self.takeNumber += 1
            let number = self.takeNumber
            self.take = take
            self.pressTime = pressed
            self.pressedAt = Date()
            self.onStarted = onStarted
            self.onFailed = onFailed

            self.queue.asyncAfter(deadline: .now() + 6) {
                guard self.takeNumber == number, self.take != nil, !self.started, !self.failed else { return }
                self.fail("No picture came from the camera.")
            }
        }
    }





    func stop(at time: CMTime, completion: @escaping (URL?, String?) -> Void) {
        queue.async {
            guard self.writer != nil, self.started, !self.failed else {
                let wasFailed = self.failed
                self.writer?.cancelWriting()
                if let url = self.take?.url {

                    Salvage.setAside(url)
                }
                self.clear()

                if !wasFailed {
                    completion(nil, nil)
                }
                return
            }
            self.stopTime = time
            self.stopCompletion = completion
            let number = self.takeNumber
            self.queue.asyncAfter(deadline: .now() + 2) {
                guard self.takeNumber == number, self.stopCompletion != nil else { return }
                self.finish()
            }
        }
    }


    private func finish() {
        guard let writer, let completion = stopCompletion else { return }
        stopCompletion = nil

        drainAudio()
        if lastVideoEnd.isValid {

            writer.endSession(atSourceTime: lastVideoEnd)
        }
        videoInput?.markAsFinished()
        audioInput?.markAsFinished()

        let url = writer.outputURL
        clear()
        writer.finishWriting {
            if writer.status == .completed {
                completion(url, nil)
            } else {

                let problem = Self.describe(writer.error)
                Salvage.keepOrSetAside(url) { kept in
                    completion(kept, problem)
                }
            }
        }
    }

    private func clear() {
        take = nil
        writer = nil
        videoInput = nil
        audioInput = nil
        sessionStart = .invalid
        lastVideoEnd = .invalid
        started = false
        failed = false
        onStarted = nil
        onFailed = nil
        stopTime = .invalid
        stopCompletion = nil
        pressTime = .invalid
        pressedAt = nil
    }

    private func fail(_ problem: String) {
        guard !failed else { return }
        failed = true
        let hadStarted = started
        let failing = writer
        let url = take?.url
        writer = nil
        videoInput = nil
        audioInput = nil
        take = nil

        stopCompletion = nil
        let callback = onFailed
        func report(_ kept: URL?) {
            DispatchQueue.main.async { callback?(problem, hadStarted, kept) }
        }
        guard hadStarted, let url, let failing else {

            failing?.cancelWriting()
            if let url {
                Salvage.setAside(url)
            }
            report(nil)
            return
        }


        if failing.status == .writing {
            failing.inputs.forEach { $0.markAsFinished() }
            failing.finishWriting {
                Salvage.keepOrSetAside(url) { report($0) }
            }
        } else {
            Salvage.keepOrSetAside(url) { report($0) }
        }
    }

    static func describe(_ error: Error?) -> String {
        guard let error = error as NSError? else { return "The movie couldn't be written." }
        if error.domain == NSCocoaErrorDomain && error.code == NSFileWriteOutOfSpaceError {
            return "The phone is out of space."
        }
        return error.localizedFailureReason ?? error.localizedDescription
    }



    private func appendVideo(_ sample: CMSampleBuffer) {
        guard let take, !failed else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(sample)
        if stopTime.isValid, CMTimeCompare(time, stopTime) > 0 {

            finish()
            return
        }
        if writer == nil {


            if pressTime.isValid, CMTimeCompare(time, pressTime) < 0,
               let pressedAt, Date().timeIntervalSince(pressedAt) < Self.pressWait {
                return
            }
            guard let pixels = CMSampleBufferGetImageBuffer(sample) else { return }
            do {
                try begin(take, width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels), at: time)
            } catch {
                fail(Self.describe(error))
                return
            }
        }
        guard let writer, let input = videoInput else { return }

        guard input.isReadyForMoreMediaData else { return }
        if input.append(sample) {
            let frame = CMTime(value: 1, timescale: CMTimeScale(max(take.fps, 1)))
            lastVideoEnd = CMTimeAdd(time, frame)
            if !started {
                started = true

                let now = CMTimeGetSeconds(CMClockGetTime(take.clock))
                let age = now - CMTimeGetSeconds(time)
                let lag = age.isFinite ? min(max(age, 0), 1.5) : 0
                let callback = onStarted
                DispatchQueue.main.async { callback?(lag) }
            }

            drainAudio()
        } else if writer.status == .failed {
            fail(Self.describe(writer.error))
        }
    }

    private func appendAudio(_ sample: CMSampleBuffer) {
        if let format = CMSampleBufferGetFormatDescription(sample) {
            audioFormat = format
        }

        pendingAudio.append(Self.ownCopy(of: sample) ?? sample)
        if started, !failed, audioInput != nil, sessionStart.isValid {
            drainAudio()
        } else {

            forgetOldAudio()
        }
    }



    static func ownCopy(of sample: CMSampleBuffer) -> CMSampleBuffer? {
        guard let data = CMSampleBufferGetDataBuffer(sample),
              let format = CMSampleBufferGetFormatDescription(sample) else { return nil }
        var block: CMBlockBuffer?
        guard CMBlockBufferCreateContiguous(allocator: kCFAllocatorDefault, sourceBuffer: data,
                                            blockAllocator: kCFAllocatorDefault, customBlockSource: nil,
                                            offsetToData: 0, dataLength: 0, flags: kCMBlockBufferAlwaysCopyDataFlag,
                                            blockBufferOut: &block) == kCMBlockBufferNoErr,
              let block else { return nil }
        var copy: CMSampleBuffer?
        guard CMAudioSampleBufferCreateReadyWithPacketDescriptions(
            allocator: kCFAllocatorDefault, dataBuffer: block, formatDescription: format,
            sampleCount: CMSampleBufferGetNumSamples(sample),
            presentationTimeStamp: CMSampleBufferGetPresentationTimeStamp(sample),
            packetDescriptions: nil, sampleBufferOut: &copy) == noErr else { return nil }
        return copy
    }


    private func forgetOldAudio() {
        guard let newest = pendingAudio.last else { return }
        let cutoff = CMTimeSubtract(CMSampleBufferGetPresentationTimeStamp(newest), Self.audioKept)
        let keepFrom = pendingAudio.firstIndex { CMTimeCompare(CMSampleBufferGetPresentationTimeStamp($0), cutoff) >= 0 }
        if let keepFrom, keepFrom > 0 {
            pendingAudio.removeFirst(keepFrom)
        }
    }



    private func drainAudio() {
        guard let input = audioInput, sessionStart.isValid else { return }
        var used = 0
        for sample in pendingAudio {
            if CMTimeCompare(CMSampleBufferGetPresentationTimeStamp(sample), sessionStart) >= 0 {
                guard input.isReadyForMoreMediaData, input.append(sample) else { break }
            }
            used += 1
        }
        if used > 0 {
            pendingAudio.removeFirst(used)
        }

        if pendingAudio.count > Self.audioWaitingLimit {
            pendingAudio.removeFirst(pendingAudio.count - Self.audioWaitingLimit)
        }
    }


    private func begin(_ take: Take, width: Int, height: Int, at time: CMTime) throws {
        let writer = try AVAssetWriter(outputURL: take.url, fileType: .mov)
        writer.shouldOptimizeForNetworkUse = false

        writer.movieFragmentInterval = CMTime(seconds: 5, preferredTimescale: 600)
        writer.metadata = take.metadata

        guard let settings = Self.videoSettings(width: width, height: height, fps: take.fps, writer: writer) else {
            throw RecorderError.cannotWrite
        }
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        video.expectsMediaDataInRealTime = true
        video.transform = take.transform
        guard writer.canAdd(video) else { throw RecorderError.cannotWrite }
        writer.add(video)

        var audio: AVAssetWriterInput? = nil
        if let settings = audioSettings(take, writer: writer) {
            let input = AVAssetWriterInput(mediaType: .audio, outputSettings: settings)
            input.expectsMediaDataInRealTime = true
            if writer.canAdd(input) {
                writer.add(input)
                audio = input
            }
        }

        guard writer.startWriting() else { throw writer.error ?? RecorderError.cannotWrite }
        writer.startSession(atSourceTime: time)
        self.writer = writer
        videoInput = video
        audioInput = audio
        sessionStart = time
    }



    static func videoSettings(width: Int, height: Int, fps: Int, writer: AVAssetWriter) -> [String: Any]? {
        let full: [String: Any] = [
            AVVideoAverageBitRateKey: bitRate(width: width, height: height, fps: fps),
            AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main10_AutoLevel as String,
            AVVideoExpectedSourceFrameRateKey: fps,

            AVVideoMaxKeyFrameIntervalKey: max(fps, 1),
            AVVideoAllowFrameReorderingKey: true
        ]
        let tenBitOnly: [String: Any] = [
            AVVideoAverageBitRateKey: bitRate(width: width, height: height, fps: fps),
            AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main10_AutoLevel as String
        ]
        let rateOnly: [String: Any] = [
            AVVideoAverageBitRateKey: bitRate(width: width, height: height, fps: fps)
        ]

        for compression in [full, tenBitOnly, rateOnly] {
            let settings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.hevc,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height,
                AVVideoCompressionPropertiesKey: compression
            ]
            if writer.canApply(outputSettings: settings, forMediaType: .video) {
                return settings
            }
        }
        return nil
    }



    static func bitRate(width: Int, height: Int, fps: Int) -> Int {
        let size = Double(width * height) / (3840 * 2160)
        let speed = pow(Double(max(fps, 1)) / 30, 0.75)
        return max(Int(60_000_000 * size * speed), 20_000_000)
    }



    private func audioSettings(_ take: Take, writer: AVAssetWriter) -> [String: Any]? {
        if let suggested = take.audioSettings, !suggested.isEmpty,
           writer.canApply(outputSettings: suggested, forMediaType: .audio) {
            return suggested
        }
        guard let format = audioFormat,
              let description = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee else { return nil }
        let channels = max(1, min(Int(description.mChannelsPerFrame), 2))
        var settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: description.mSampleRate > 0 ? description.mSampleRate : 48_000,
            AVNumberOfChannelsKey: channels,
            AVEncoderBitRateKey: channels == 2 ? 256_000 : 128_000
        ]
        if channels == 2 {
            var layout = AudioChannelLayout()
            layout.mChannelLayoutTag = kAudioChannelLayoutTag_Stereo
            settings[AVChannelLayoutKey] = Data(bytes: &layout, count: MemoryLayout<AudioChannelLayout>.size)
        }
        return writer.canApply(outputSettings: settings, forMediaType: .audio) ? settings : nil
    }
}

extension LogRecorder: AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output === videoOutput {
            appendVideo(sampleBuffer)
        } else if output === audioOutput {
            appendAudio(sampleBuffer)
        }
    }
}
