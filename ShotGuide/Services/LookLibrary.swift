import CoreImage
import Foundation


struct CubeLUT {
    let size: Int
    let data: Data

    var fromLog2 = false


    static func parse(_ text: String) -> CubeLUT? {
        var size = 0
        var values: [Float] = []
        var minimum: [Float] = [0, 0, 0]
        var maximum: [Float] = [1, 1, 1]
        for raw in text.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard let first = parts.first else { continue }
            switch first.uppercased() {
            case "LUT_3D_SIZE":
                size = parts.count > 1 ? Int(String(parts[1])) ?? 0 : 0
            case "LUT_1D_SIZE":
                return nil
            case "DOMAIN_MIN":
                minimum = parts.dropFirst().compactMap { Float(String($0)) }
            case "DOMAIN_MAX":
                maximum = parts.dropFirst().compactMap { Float(String($0)) }
            case "TITLE", "LUT_3D_INPUT_RANGE", "LUT_1D_INPUT_RANGE":
                continue
            default:
                let numbers = parts.compactMap { Float(String($0)) }
                if numbers.count == 3 {
                    values.append(contentsOf: numbers)
                }
            }
        }
        guard size >= 2, size <= 128, values.count == size * size * size * 3 else { return nil }
        if minimum.count == 3, maximum.count == 3, minimum != [0, 0, 0] || maximum != [1, 1, 1] {

            for i in 0..<values.count {
                let c = i % 3
                values[i] = (values[i] - minimum[c]) / max(maximum[c] - minimum[c], 0.0001)
            }
        }
        var rgba = [Float](repeating: 1, count: size * size * size * 4)
        for i in 0..<(size * size * size) {
            rgba[i * 4] = values[i * 3]
            rgba[i * 4 + 1] = values[i * 3 + 1]
            rgba[i * 4 + 2] = values[i * 3 + 2]
        }
        let data = rgba.withUnsafeBufferPointer { Data(buffer: $0) }
        return CubeLUT(size: size, data: data)
    }


    func apply(to image: CIImage) -> CIImage {
        var input = image
        if fromLog2, let convert = CubeLUT.appleLog2 {
            input = convert.applyTable(to: input)
        }
        return applyTable(to: input)
    }

    private func applyTable(to image: CIImage) -> CIImage {
        image.applyingFilter("CIColorCube", parameters: [
            "inputCubeDimension": size,
            "inputCubeData": data
        ])
    }


    func forProfile(_ profile: String?) -> CubeLUT {
        forLog2(profile == Clip.appleLog2)
    }

    func forLog2(_ log2: Bool) -> CubeLUT {
        var copy = self
        copy.fromLog2 = log2
        return copy
    }



    static let appleLog2: CubeLUT? = {
        guard let url = Bundle.main.url(forResource: "AppleLog2", withExtension: "cube"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return parse(text)
    }()


    static let standard: CubeLUT? = {
        guard let url = Bundle.main.url(forResource: "Standard", withExtension: "cube"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return parse(text)
    }()
}



struct Look: Identifiable, Hashable {

    let fileName: String?



    static let asRecordedFile = "apple-log"
    static let standard = Look(fileName: nil)
    static let asRecorded = Look(fileName: asRecordedFile)



    static let reelsPrefix = "reels-"
    static let fromReels: [Look] = ["Cinematic", "Golden", "Bright"].map { Look(fileName: Look.reelsPrefix + $0) }

    var isAsRecorded: Bool { fileName == Look.asRecordedFile }

    var reelsResource: String? {
        guard let fileName, fileName.hasPrefix(Look.reelsPrefix) else { return nil }
        return String(fileName.dropFirst(Look.reelsPrefix.count))
    }

    var isBuiltIn: Bool { fileName == nil || isAsRecorded || reelsResource != nil }

    var id: String { fileName ?? "standard" }
    var name: String {
        if isAsRecorded {
            return "Apple Log (no look)"
        }
        if let reelsResource {
            return reelsResource
        }
        return fileName.map { ($0 as NSString).deletingPathExtension } ?? "Standard"
    }


    var shortName: String { isAsRecorded ? "No look" : name }


    var detail: String? {
        if isAsRecorded {
            return "The flat, grey picture as it's recorded, with the most left for grading"
        }
        if fileName == nil {
            return "Apple Log made to look like the normal camera"
        }
        switch reelsResource ?? "" {
        case "Cinematic": return "From 19 of your reels: teal skies and water, lush greens, cream highlights"
        case "Golden": return "From 12 of your reels: warm glow and peachy clouds, made for golden hour"
        case "Bright": return "From 29 of your reels: deep blue skies, turquoise water, fresh greens"
        default: return nil
        }
    }
}



final class LookLibrary: ObservableObject {
    @Published private(set) var looks: [Look] = [Look.standard] + Look.fromReels + [Look.asRecorded]
    @Published var selectedFile: String? {
        didSet {
            UserDefaults.standard.set(selectedFile, forKey: Self.selectedKey)
            LookRenderer.shared.setCube(cube(for: selected))
        }
    }

    static let selectedKey = "look.file"
    let folder: URL
    private var cache: [String: CubeLUT] = [:]

    init() {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        folder = documents.appendingPathComponent("Looks", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        selectedFile = UserDefaults.standard.string(forKey: Self.selectedKey)
        reload()
        LookRenderer.shared.setCube(cube(for: selected))
    }

    var selected: Look {
        looks.first { $0.fileName == selectedFile } ?? .standard
    }


    func cube(for look: Look) -> CubeLUT? {
        if look.isAsRecorded {
            return nil
        }
        guard let fileName = look.fileName else { return CubeLUT.standard }
        if let cached = cache[fileName] { return cached }
        if let resource = look.reelsResource {
            guard let url = Bundle.main.url(forResource: resource, withExtension: "cube"),
                  let text = try? String(contentsOf: url, encoding: .utf8), let cube = CubeLUT.parse(text) else {
                return CubeLUT.standard
            }
            cache[fileName] = cube
            return cube
        }
        let url = folder.appendingPathComponent(fileName)
        guard let text = try? String(contentsOf: url, encoding: .utf8), let cube = CubeLUT.parse(text) else {
            return CubeLUT.standard
        }
        cache[fileName] = cube
        return cube
    }

    var currentCube: CubeLUT? { cube(for: selected) }



    var gradingLook: Look { selected.isAsRecorded ? .standard : selected }

    var gradingCube: CubeLUT? { cube(for: gradingLook) }

    func reload() {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        let custom = files
            .filter { ($0 as NSString).pathExtension.lowercased() == "cube" }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            .map { Look(fileName: $0) }
        let builtIn: [Look] = [Look.standard] + Look.fromReels + [Look.asRecorded]
        looks = builtIn + custom
        if let selectedFile, !looks.contains(where: { $0.fileName == selectedFile }) {
            self.selectedFile = nil
        }
    }

    enum AddError: LocalizedError {
        case notACube
        var errorDescription: String? { "That isn't a 3D .cube LUT the app can read." }
    }


    func add(from source: URL) throws {
        let text = try String(contentsOf: source, encoding: .utf8)
        guard CubeLUT.parse(text) != nil else { throw AddError.notACube }
        let base = SongLibrary.cleanName(source.deletingPathExtension().lastPathComponent)
        let fileName = TripStore.freeName(base + ".cube", in: folder)
        try text.write(to: folder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
        cache[fileName] = nil
        reload()
        selectedFile = fileName
    }

    func delete(_ look: Look) {
        guard !look.isBuiltIn, let fileName = look.fileName else { return }
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(fileName))
        cache[fileName] = nil
        reload()
    }
}
