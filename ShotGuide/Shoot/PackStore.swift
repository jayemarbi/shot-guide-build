import Foundation
import CryptoKit


struct PackCheck: Equatable {

    var problems: [String] = []
    var version: String? = nil
    var newShots = 0
    var changed = 0
}

private struct PackError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

private struct PackFile: Decodable, Sendable {
    let path: String
    let bytes: Int
    let sha256: String
}

private struct PackManifest: Decodable, Sendable {
    let packVersion: String
    let files: [PackFile]
    let catalogue: String
    let guides: String

    enum CodingKeys: String, CodingKey {
        case files, catalogue, guides
        case packVersion = "pack_version"
    }
}


private struct PackHeader: Decodable {
    let schema: String?
    let schemaVersion: Int?
    let minApp: String?

    enum CodingKeys: String, CodingKey {
        case schema
        case schemaVersion = "schema_version"
        case minApp = "min_app"
    }
}


private struct PackPointer: Codable, Sendable {
    var current: String? = nil
    var previous: String? = nil
    var opened = false
}


private enum PackFiles {
    static let schema = 1
    static let appVersion = "1.61"

    static func parts(_ version: String) -> [Int] {
        version.split(separator: ".").map { Int($0) ?? 0 }
    }


    static func root(of folder: URL) -> URL {
        let files = FileManager.default
        func holds(_ url: URL) -> Bool {
            files.fileExists(atPath: url.appendingPathComponent("pack.json").path)
        }
        if holds(folder) { return folder }
        let named = folder.appendingPathComponent("Shot Guide Pack", isDirectory: true)
        if holds(named) { return named }
        let inside = (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return inside.sorted { $0.lastPathComponent < $1.lastPathComponent }.first(where: holds) ?? folder
    }

    private static func header(_ url: URL, kind: String, what: String) throws -> PackHeader {
        guard let data = try? Data(contentsOf: url),
              let header = try? JSONDecoder().decode(PackHeader.self, from: data) else {
            throw PackError(message: "\(what) is missing or damaged.")
        }
        guard header.schema == kind else {
            throw PackError(message: what == "pack.json" ? "This folder is not a Shot Guide pack."
                            : "\(what) is not the right kind of file.")
        }
        let name = what == "pack.json" ? "pack" : what.replacingOccurrences(of: "The ", with: "")
        guard let version = header.schemaVersion else {
            throw PackError(message: "The \(name) has no valid version number.")
        }
        if version > schema {
            throw PackError(message: "The \(name) was made for a newer Shot Guide. Update the app first.")
        }
        return header
    }


    static func manifest(_ folder: URL) throws -> PackManifest {
        let url = folder.appendingPathComponent("pack.json")
        let first = try header(url, kind: "shot-guide-pack", what: "pack.json")
        let wanted = first.minApp ?? "0"
        let own = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? appVersion
        let have = parts(own).lexicographicallyPrecedes(parts(appVersion)) ? appVersion : own
        if parts(have).lexicographicallyPrecedes(parts(wanted)) {
            throw PackError(message: "This pack needs Shot Guide \(wanted) or later.")
        }
        guard let data = try? Data(contentsOf: url),
              let manifest = try? JSONDecoder().decode(PackManifest.self, from: data) else {
            throw PackError(message: "pack.json is missing or damaged.")
        }
        for file in manifest.files {
            let steps = file.path.replacingOccurrences(of: "\\", with: "/").components(separatedBy: "/")
            if file.path.hasPrefix("/") || file.path.contains(":") || steps.contains("..") {
                throw PackError(message: "The pack lists a file outside itself: \(file.path)")
            }
        }
        for (path, what) in [(manifest.catalogue, "catalogue"), (manifest.guides, "guides")]
        where !manifest.files.contains(where: { $0.path == path }) {
            throw PackError(message: "pack.json does not list the \(what).")
        }
        return manifest
    }

    static func size(_ url: URL) -> Int? {
        (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
    }


    static func sha256(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        var more = true
        while more {
            try autoreleasepool {
                if let piece = try handle.read(upToCount: 1 << 20), !piece.isEmpty {
                    hasher.update(data: piece)
                } else {
                    more = false
                }
            }
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func verify(_ url: URL, _ file: PackFile) throws {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw PackError(message: "A file is missing: \(file.path)")
        }
        guard size(url) == file.bytes, try sha256(url) == file.sha256.lowercased() else {
            throw PackError(message: "A file is damaged: \(file.path)")
        }
    }


    static func contents(_ folder: URL, _ manifest: PackManifest) throws -> (ShotCatalogue, ShootGuides) {
        let catalogueURL = folder.appendingPathComponent(manifest.catalogue)
        let guidesURL = folder.appendingPathComponent(manifest.guides)
        _ = try header(catalogueURL, kind: "shot-guide-catalogue", what: "The catalogue")
        _ = try header(guidesURL, kind: "shot-guide-guides", what: "The guides")
        guard let catalogueData = try? Data(contentsOf: catalogueURL),
              let guidesData = try? Data(contentsOf: guidesURL),
              let catalogue = try? JSONDecoder().decode(ShotCatalogue.self, from: catalogueData),
              let guides = try? JSONDecoder().decode(ShootGuides.self, from: guidesData) else {
            throw PackError(message: "The pack is damaged and could not be read.")
        }
        let ids = catalogue.shots.map { $0.id }
        if ids.isEmpty || Set(ids).count != ids.count {
            throw PackError(message: "The catalogue has no shots, or two shots share an id.")
        }
        for context in guides.contexts {
            for slot in context.slots {
                for ref in slot.shots where catalogue.resolve(ref) == nil {
                    throw PackError(message: "A guide asks for a shot the catalogue does not have: \(ref)")
                }
            }
        }
        let listed = Set(manifest.files.map { $0.path })
        for shot in catalogue.shots {
            for clip in shot.clips where !listed.contains("clips/\(clip).mp4") {
                throw PackError(message: "The catalogue names a clip the pack does not have: \(clip)")
            }
        }
        return (catalogue, guides)
    }

    static func freeSpace(_ url: URL) -> Int64? {
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
        if let important = values.volumeAvailableCapacityForImportantUsage, important > 0 { return important }
        return values.volumeAvailableCapacity.map { Int64($0) }
    }


    static func copy(from folder: URL, to target: URL, report: (Double) -> Void) throws {
        let files = FileManager.default
        let manifest = try self.manifest(folder)
        let total = manifest.files.reduce(0) { $0 + max($1.bytes, 0) }
        if let free = freeSpace(target.deletingLastPathComponent()), free < Int64(total) + 200_000_000 {
            let needed = (total + 200_000_000) / 1_000_000
            throw PackError(message: "There isn't enough free space. About \(needed) MB is needed.")
        }
        try files.createDirectory(at: target, withIntermediateDirectories: true)
        var done = 0
        for file in manifest.files {
            try Task.checkCancellation()
            let source = folder.appendingPathComponent(file.path)
            let copy = target.appendingPathComponent(file.path)
            guard files.fileExists(atPath: source.path) else {
                throw PackError(message: "A file is missing: \(file.path)")
            }
            try files.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.copyItem(at: source, to: copy)
            try verify(copy, file)
            done += max(file.bytes, 0)
            report(total > 0 ? Double(done) / Double(total) : 1)
        }
        try files.copyItem(at: folder.appendingPathComponent("pack.json"),
                           to: target.appendingPathComponent("pack.json"))
        _ = try contents(target, self.manifest(target))
    }
}



@MainActor
final class PackStore: ObservableObject {
    @Published private(set) var catalogue: ShotCatalogue = .empty
    @Published private(set) var guides: ShootGuides = .empty
    @Published private(set) var packVersion: String? = nil
    @Published private(set) var hasClips = false

    @Published private(set) var hasPrevious = false

    private let root: URL
    private let bundle: Bundle
    private var installing = false
    private var loaded: String? = nil
    private var clipFiles: [String: URL] = [:]
    private var thumbFiles: [String: URL] = [:]

    private var packs: URL { root.appendingPathComponent("packs", isDirectory: true) }
    private var pointerFile: URL { root.appendingPathComponent("active.json") }


    init(root: URL? = nil, bundle: Bundle = .main) {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.root = root ?? support.appendingPathComponent("ShotPacks", isDirectory: true)
        self.bundle = bundle
        prepare()
        load()
    }

    func clipURLs(for shot: CatalogueShot) -> [URL] {
        shot.clips.compactMap { clipFiles[$0] }
    }

    func thumbURL(for shot: CatalogueShot) -> URL? {
        thumbFiles[shot.id]
    }


    func check(folder: URL) async -> PackCheck {
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        let now = catalogue
        let work = Task.detached(priority: .userInitiated) { () -> PackCheck in
            var result = PackCheck()
            do {
                let pack = PackFiles.root(of: folder)
                let manifest = try PackFiles.manifest(pack)
                result.version = manifest.packVersion
                for file in manifest.files {
                    let url = pack.appendingPathComponent(file.path)
                    if file.path == manifest.catalogue || file.path == manifest.guides {
                        try PackFiles.verify(url, file)
                    } else if !FileManager.default.fileExists(atPath: url.path) {
                        result.problems.append("A file is missing: \(file.path)")
                    } else if PackFiles.size(url) != file.bytes {
                        result.problems.append("A file is damaged: \(file.path)")
                    }
                }
                let (next, _) = try PackFiles.contents(pack, manifest)
                for shot in next.shots {
                    if let old = now.resolve(shot.id)?.shot {
                        if old != shot { result.changed += 1 }
                    } else {
                        result.newShots += 1
                    }
                }
            } catch {
                result.problems.append(error.localizedDescription)
            }
            return result
        }
        return await work.value
    }


    func install(from folder: URL, progress: @escaping (Double) -> Void) async throws {
        guard !installing else { throw PackError(message: "A pack is already being copied.") }
        installing = true
        defer { installing = false }
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }

        prepare()
        let before = pointer()
        sweep(keeping: [before.current, before.previous])
        let name = freeName()
        let target = packs.appendingPathComponent(name, isDirectory: true)

        let (stream, feed) = AsyncStream<Double>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let work = Task.detached(priority: .userInitiated) { () throws -> Void in
            defer { feed.finish() }
            try PackFiles.copy(from: PackFiles.root(of: folder), to: target) { feed.yield($0) }
        }
        for await value in stream {
            progress(value)
        }
        do {
            try await work.value

            let previous = (before.opened || before.previous == nil) ? before.current : before.previous
            try point(PackPointer(current: name, previous: previous, opened: false))
            sweep(keeping: [name, previous])
        } catch {
            try? FileManager.default.removeItem(at: target)
            throw PackError(message: "Kept the current pack. " + error.localizedDescription)
        }
        load()
    }


    func confirmOpened() {
        var now = pointer()
        guard let current = now.current, current == loaded, !installing else { return }
        now.previous = nil
        now.opened = true
        guard (try? point(now)) != nil else { return }
        sweep(keeping: [current])
        hasPrevious = false
    }


    func goBack() {
        let now = pointer()
        guard !installing, let previous = now.previous, read(previous) != nil else { return }
        guard (try? point(PackPointer(current: previous, previous: nil, opened: true))) != nil else { return }
        sweep(keeping: [previous])
        load()
    }



    private func prepare() {
        try? FileManager.default.createDirectory(at: packs, withIntermediateDirectories: true)
        var folder = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
    }

    private func pointer() -> PackPointer {
        guard let data = try? Data(contentsOf: pointerFile),
              let pointer = try? JSONDecoder().decode(PackPointer.self, from: data) else { return PackPointer() }
        return pointer
    }

    private func point(_ pointer: PackPointer) throws {
        try JSONEncoder().encode(pointer).write(to: pointerFile, options: .atomic)
    }

    private func freeName() -> String {
        var number = 1
        while FileManager.default.fileExists(atPath: packs.appendingPathComponent("pack-\(number)").path) {
            number += 1
        }
        return "pack-\(number)"
    }


    private func sweep(keeping names: [String?]) {
        let keep = Set(names.compactMap { $0 })

        guard !keep.isEmpty || !FileManager.default.fileExists(atPath: pointerFile.path) else { return }
        let found = (try? FileManager.default.contentsOfDirectory(at: packs, includingPropertiesForKeys: nil)) ?? []
        for url in found where !keep.contains(url.lastPathComponent) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private func read(_ name: String) -> (PackManifest, ShotCatalogue, ShootGuides)? {
        let folder = packs.appendingPathComponent(name, isDirectory: true)
        guard let manifest = try? PackFiles.manifest(folder),
              let contents = try? PackFiles.contents(folder, manifest) else { return nil }
        return (manifest, contents.0, contents.1)
    }


    private func load() {
        var now = pointer()
        var found: (PackManifest, ShotCatalogue, ShootGuides)? = now.current.flatMap { read($0) }
        if found == nil, let previous = now.previous, let old = read(previous) {
            now = PackPointer(current: previous, previous: nil, opened: true)
            try? point(now)
            found = old
        }
        clipFiles = [:]
        thumbFiles = [:]
        guard let pack = found, let name = now.current else {
            loaded = nil
            packVersion = nil
            hasPrevious = false
            hasClips = false
            self.catalogue = bundled("catalogue", ShotCatalogue.self) ?? .empty
            self.guides = bundled("guides", ShootGuides.self) ?? .empty
            return
        }
        let (manifest, catalogue, guides) = pack
        let folder = packs.appendingPathComponent(name, isDirectory: true)
        for file in manifest.files {
            let url = folder.appendingPathComponent(file.path)
            let stem = url.deletingPathExtension().lastPathComponent
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            if file.path.hasPrefix("clips/") {
                clipFiles[stem] = url
            } else if file.path.hasPrefix("thumbs/") {
                thumbFiles[stem] = url
            }
        }
        loaded = name
        packVersion = manifest.packVersion
        hasClips = !clipFiles.isEmpty
        hasPrevious = now.previous != nil
        self.catalogue = catalogue
        self.guides = guides
    }

    private func bundled<T: Decodable>(_ name: String, _ type: T.Type) -> T? {
        guard let url = bundle.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
