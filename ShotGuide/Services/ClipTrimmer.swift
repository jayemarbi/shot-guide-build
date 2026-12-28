import AVFoundation
import UIKit


struct TrimCut {

    var start: CMTime

    var end: CMTime?

    var fileBytes: Int64? = nil

    var startSeconds: Double { max(CMTimeGetSeconds(start), 0) }
    var endSeconds: Double? { end.map { CMTimeGetSeconds($0) } }
}




enum ClipTrimmer {
    enum TrimError: LocalizedError {
        case cantTrim
        case busy
        case changed
        case noSpace

        var errorDescription: String? {
            switch self {
            case .cantTrim: return "It isn't a video on your phone."
            case .busy: return "It's already being trimmed."
            case .changed: return "It changed in the meantime: set the ends again to trim it."
            case .noSpace: return "There isn't enough space left on your phone."
            }
        }
    }


    static let spareBytes: Int64 = 100_000_000



    static func keyframes(of url: URL) async -> [CMTime] {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let cursor = track.makeSampleCursorAtFirstSampleInDecodeOrder() else { return [] }


        let segments = ((try? await track.load(.segments)) ?? []).filter { !$0.isEmpty }
        var times: [CMTime] = []
        repeat {
            if isSet(cursor.currentSampleSyncInfo.sampleIsFullSync),
               let time = onTimeline(cursor.presentationTimeStamp, segments: segments) {
                times.append(time)
            }
        } while cursor.stepInDecodeOrder(byCount: 1) == 1
        return times.sorted { CMTimeCompare($0, $1) < 0 }
    }


    private static func isSet(_ flag: ObjCBool) -> Bool { flag.boolValue }
    private static func isSet(_ flag: Bool) -> Bool { flag }



    private static func onTimeline(_ time: CMTime, segments: [AVAssetTrackSegment]) -> CMTime? {
        guard !segments.isEmpty else { return time }
        let slack = CMTime(value: 1, timescale: 1000)
        for segment in segments {
            let source = segment.timeMapping.source
            let target = segment.timeMapping.target
            guard CMTimeCompare(time, CMTimeSubtract(source.start, slack)) >= 0,
                  CMTimeCompare(time, CMTimeRangeGetEnd(source)) < 0 else { continue }
            let sourceLength = CMTimeGetSeconds(source.duration)
            let speed = sourceLength > 0 ? CMTimeGetSeconds(target.duration) / sourceLength : 1
            let into = max(CMTimeGetSeconds(CMTimeSubtract(time, source.start)), 0) * speed
            let seconds = CMTimeGetSeconds(target.start) + into
            return CMTime(value: CMTimeValue((seconds * 60_000).rounded(.up)), timescale: 60_000)
        }
        return nil
    }



    static func keyframe(atOrBefore seconds: Double, in keyframes: [CMTime]) -> CMTime {
        guard seconds > 0.05 else { return .zero }
        let wanted = CMTime(seconds: seconds, preferredTimescale: 60_000)
        guard !keyframes.isEmpty else { return wanted }

        let limit = CMTime(seconds: seconds + 0.001, preferredTimescale: 60_000)
        var best = CMTime.zero
        for time in keyframes {
            if CMTimeCompare(time, limit) <= 0 {
                best = time
            } else {
                break
            }
        }
        return best
    }


    static func export(_ source: URL, to destination: URL, cut: TrimCut) async throws {
        let asset = AVURLAsset(url: source, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetPassthrough) else {
            throw TrimError.cantTrim
        }
        if let end = cut.end {
            session.timeRange = CMTimeRange(start: cut.start, end: end)
        } else {
            session.timeRange = CMTimeRange(start: cut.start, duration: .positiveInfinity)
        }
        session.shouldOptimizeForNetworkUse = false
        try await session.export(to: destination, as: fileType(for: source))
    }


    static func fileType(for url: URL) -> AVFileType {
        switch url.pathExtension.lowercased() {
        case "mp4": return .mp4
        case "m4v": return .m4v
        default: return .mov
        }
    }


    static func length(of url: URL) async throws -> Double {
        let asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let duration = try await asset.load(.duration)
        return CMTimeGetSeconds(duration)
    }


    static func sizeText(_ bytes: Int64) -> String {
        let megabytes = Double(max(bytes, 0)) / 1_000_000
        if megabytes >= 1000 {
            return String(format: "%.1f GB", megabytes / 1000)
        }
        if megabytes >= 100 {
            return "\(Int((megabytes / 10).rounded()) * 10) MB"
        }
        return "\(max(Int(megabytes.rounded()), 1)) MB"
    }
}


final class BackgroundTime {
    private var identifier: UIBackgroundTaskIdentifier = .invalid

    init(_ name: String) {
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            self?.end()
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
