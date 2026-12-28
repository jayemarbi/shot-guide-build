import AVFoundation
import Foundation





enum Salvage {
    static let setAsideExtension = "unplayable"


    static func playableSeconds(_ url: URL) async -> Double? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let asset = AVURLAsset(url: url)
        do {
            let tracks = try await asset.loadTracks(withMediaType: .video)
            guard !tracks.isEmpty else { return nil }
            let seconds = CMTimeGetSeconds(try await asset.load(.duration))
            return seconds.isFinite && seconds >= 0.3 ? seconds : nil
        } catch {
            return nil
        }
    }


    static func keepOrSetAside(_ url: URL, completion: @escaping (URL?) -> Void) {
        Task.detached {
            if await playableSeconds(url) != nil {
                completion(url)
            } else {
                setAside(url)
                completion(nil)
            }
        }
    }


    @discardableResult
    static func setAside(_ url: URL) -> URL? {
        let fileManager = FileManager.default
        let size = ((try? fileManager.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.intValue ?? 0
        guard fileManager.fileExists(atPath: url.path) else { return nil }
        guard size > 0 else {
            try? fileManager.removeItem(at: url)
            return nil
        }
        var target = url.appendingPathExtension(setAsideExtension)
        var number = 2
        while fileManager.fileExists(atPath: target.path) {
            target = url.appendingPathExtension("\(number).\(setAsideExtension)")
            number += 1
        }
        do {
            try fileManager.moveItem(at: url, to: target)
            return target
        } catch {
            return nil
        }
    }


    static func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
