import AVFoundation





enum ClipPieces {

    static let limitBytes: Int64 = 400_000_000

    static let pieceBytes: Int64 = 340_000_000

    static let folderName = "Pieces"

    struct Summary {

        var made: [String] = []

        var kept = 0

        var failed: [String] = []
    }


    static func count(for bytes: Int64) -> Int {
        max(2, Int((Double(bytes) / Double(pieceBytes)).rounded(.up)))
    }


    static func base(of fileName: String) -> String {
        (fileName as NSString).deletingPathExtension
    }


    static func pieceName(_ fileName: String, part: Int, of count: Int) -> String {
        let fileExtension = (fileName as NSString).pathExtension
        return base(of: fileName) + "_part\(part)of\(count)." + (fileExtension.isEmpty ? "mov" : fileExtension)
    }


    static func isPiece(_ name: String) -> Bool {
        name.range(of: #"_part\d+of\d+\.[A-Za-z0-9]+$"#, options: .regularExpression) != nil
    }


    static func pieceBase(_ name: String) -> String {
        guard let range = name.range(of: #"_part\d+of\d+\.[A-Za-z0-9]+$"#, options: .regularExpression) else {
            return name
        }
        return String(name[..<range.lowerBound])
    }



    static func starts(duration: Double, count: Int, keyframes: [CMTime]) -> [CMTime] {
        var starts: [CMTime] = [.zero]
        for index in 1..<max(count, 1) {
            let start = ClipTrimmer.keyframe(atOrBefore: duration * Double(index) / Double(count), in: keyframes)
            if let last = starts.last, CMTimeCompare(start, last) > 0 {
                starts.append(start)
            }
        }
        return starts
    }



    static func save(_ source: URL, fileName: String, bytes: Int64, into folder: URL,
                     progress: (Int, Int) async -> Void) async throws -> [String] {
        let length = try await ClipTrimmer.length(of: source)
        guard length.isFinite, length > 0 else { throw ClipTrimmer.TrimError.cantTrim }
        let keyframes = await ClipTrimmer.keyframes(of: source)
        let cuts = starts(duration: length, count: count(for: bytes), keyframes: keyframes)
        let names = (1...cuts.count).map { pieceName(fileName, part: $0, of: cuts.count) }
        for (index, name) in names.enumerated() {
            await progress(index + 1, names.count)
            let end: CMTime? = index + 1 < cuts.count ? cuts[index + 1] : nil
            let temporary = FileManager.default.temporaryDirectory
                .appendingPathComponent("piece-" + UUID().uuidString)
                .appendingPathExtension((name as NSString).pathExtension)
            defer { try? FileManager.default.removeItem(at: temporary) }
            try await ClipTrimmer.export(source, to: temporary, cut: TrimCut(start: cuts[index], end: end))
            let destination = folder.appendingPathComponent(name)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.copyItem(at: temporary, to: destination)
        }
        return names
    }
}
