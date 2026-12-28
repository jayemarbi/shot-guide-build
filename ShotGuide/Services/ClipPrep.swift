import Foundation



enum ClipPrep {
    static let talkingShots: Set<String> = [
        ShotType.talk.rawValue,
        ShotType.reaction.rawValue,
        ShotType.stay.rawValue,
        ShotType.voiceover.rawValue
    ]


    static let longTake: Double = 120



    static func needsMask(_ clip: Clip) -> Bool {
        clip.isOnPhone && clip.inShot && clip.shot != ShotType.timelapse.rawValue && clip.maskFileName == nil
    }

    static func needsCaptions(_ clip: Clip) -> Bool {
        clip.isOnPhone && talkingShots.contains(clip.shot) && clip.transcript == nil
    }

    static func baseName(_ fileName: String) -> String {
        (fileName as NSString).deletingPathExtension
    }


    struct Report {

        var missedCutouts: [String] = []


        var note: String? {
            guard !missedCutouts.isEmpty else { return nil }
            let names = missedCutouts.joined(separator: ", ")
            let what = missedCutouts.count == 1 ? "The cutout for \(names) couldn't be made" : "The cutouts for \(names) couldn't be made"
            return what + ". Copy again before you free up space and they'll be tried again."
        }
    }


    static func shortName(_ clip: Clip) -> String {
        "\(clip.shot)_\(String(format: "%02d", clip.take))"
    }



    @MainActor
    @discardableResult
    static func prepare(tripID: UUID, store: TripStore, status: @escaping (String) -> Void) async -> Report {
        var report = Report()
        guard let trip = store.trip(id: tripID) else { return report }
        let folder = store.folderURL(for: trip)

        let maskClips = trip.clips.filter { needsMask($0) }
        for (index, clip) in maskClips.enumerated() {
            let long = clip.durationSeconds > longTake
                ? " This one's \(clockString(clip.durationSeconds)) long, so it takes a few minutes."
                : ""
            status("Making cutouts of you: \(index + 1) of \(maskClips.count)…" + long)
            let maskName = baseName(clip.fileName) + "_mask.mov"

            var made = false
            for _ in 0..<2 where !made {
                do {

                    try await MaskMaker.makeMask(
                        for: folder.appendingPathComponent(clip.fileName),
                        to: folder.appendingPathComponent(maskName),
                        look: clip.isLog ? CubeLUT.standard?.forProfile(clip.colourProfile) : nil)
                    made = true
                } catch {

                }
            }
            if made, var current = store.trip(id: tripID)?.clips.first(where: { $0.id == clip.id }) {
                current.maskFileName = maskName
                store.updateClip(current, in: tripID)
            } else if !made {
                report.missedCutouts.append(shortName(clip))
            }
        }

        let talkClips = trip.clips.filter { needsCaptions($0) }
        guard !talkClips.isEmpty else { return report }
        guard await Transcriber.requestPermission() else { return report }
        for (index, clip) in talkClips.enumerated() {
            status("Writing captions of what you said: \(index + 1) of \(talkClips.count)…")
            do {
                let result = try await Transcriber.transcribe(folder.appendingPathComponent(clip.fileName))
                guard var current = store.trip(id: tripID)?.clips.first(where: { $0.id == clip.id }) else { continue }
                if let result {
                    let captionsName = baseName(clip.fileName) + ".srt"
                    try Data(result.srt.utf8).write(to: folder.appendingPathComponent(captionsName), options: .atomic)
                    current.captionsFileName = captionsName
                    current.transcript = result.text
                } else {

                    current.transcript = ""
                }
                store.updateClip(current, in: tripID)
            } catch {

            }
        }
        return report
    }
}
