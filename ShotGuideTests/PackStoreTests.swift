import XCTest
@testable import ShotGuide

@MainActor
final class PackStoreTests: XCTestCase {
    private let files = FileManager.default

    private func folder() throws -> URL {
        let url = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }


    private func pack(_ name: String, in parent: URL? = nil, as own: String? = nil) throws -> URL {
        let target = try (parent ?? folder()).appendingPathComponent(own ?? name, isDirectory: true)
        try files.copyItem(at: Fixtures.url(name), to: target)
        return target
    }

    private func store(_ root: URL) -> PackStore {
        PackStore(root: root, bundle: Fixtures.bundle)
    }

    private func kept(_ root: URL) -> Int {
        let packs = root.appendingPathComponent("packs")
        return (try? files.contentsOfDirectory(atPath: packs.path))?.count ?? 0
    }

    private func refused(_ store: PackStore, _ folder: URL, saying word: String) async {
        do {
            try await store.install(from: folder) { _ in }
            XCTFail("installed: \(word)")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains(word), error.localizedDescription)
        }
    }

    func testWithNoPackTheAppStillRuns() throws {
        let empty = store(try folder())
        XCTAssertTrue(empty.catalogue.shots.isEmpty)
        XCTAssertTrue(empty.guides.contexts.isEmpty)
        XCTAssertNil(empty.packVersion)
        XCTAssertFalse(empty.hasClips)
        empty.confirmOpened()
        empty.goBack()
    }

    func testInstallThenUpdateKeepsThePreviousUntilOpened() async throws {
        let root = try folder()
        let packs = store(root)
        var progress: [Double] = []
        try await packs.install(from: pack("pack")) { progress.append($0) }
        XCTAssertEqual(progress.last, 1)
        XCTAssertEqual(packs.packVersion, "t1")
        XCTAssertEqual(packs.catalogue.shots.count, 2)
        XCTAssertTrue(packs.hasClips)
        let shot = try XCTUnwrap(packs.catalogue.shots.first)
        XCTAssertEqual(packs.clipURLs(for: shot).count, 1)
        XCTAssertNotNil(packs.thumbURL(for: shot))
        packs.confirmOpened()

        let next = try pack("pack2")
        let check = await packs.check(folder: next)
        XCTAssertEqual(check, PackCheck(problems: [], version: "t2", newShots: 1, changed: 1))
        try await packs.install(from: next) { _ in }
        XCTAssertEqual(packs.packVersion, "t2")
        XCTAssertEqual(kept(root), 2)
        XCTAssertTrue(packs.hasPrevious)
        packs.confirmOpened()
        XCTAssertFalse(packs.hasPrevious)
        XCTAssertEqual(kept(root), 1)
        XCTAssertEqual(store(root).packVersion, "t2")
    }

    func testGoingBack() async throws {
        let root = try folder()
        let packs = store(root)
        try await packs.install(from: pack("pack")) { _ in }
        packs.confirmOpened()
        try await packs.install(from: pack("pack2")) { _ in }
        packs.goBack()
        XCTAssertEqual(packs.packVersion, "t1")
        XCTAssertEqual(kept(root), 1)
    }

    func testAPackThatNoLongerOpensFallsBack() async throws {
        let root = try folder()
        let packs = store(root)
        try await packs.install(from: pack("pack")) { _ in }
        packs.confirmOpened()
        try await packs.install(from: pack("pack2")) { _ in }
        let active = try Data(contentsOf: root.appendingPathComponent("active.json"))
        let pointer = try XCTUnwrap(try JSONSerialization.jsonObject(with: active) as? [String: Any])
        let current = try XCTUnwrap(pointer["current"] as? String)
        try Data("{".utf8).write(to: root.appendingPathComponent("packs/\(current)/catalogue.json"))
        XCTAssertEqual(store(root).packVersion, "t1")
    }

    func testABadPackNeverReplacesTheGoodOne() async throws {
        let root = try folder()
        let packs = store(root)
        try await packs.install(from: pack("pack")) { _ in }
        packs.confirmOpened()

        let damaged = try pack("pack2")
        let clip = damaged.appendingPathComponent("clips/SC-001-R1.mp4")
        var bytes = try Data(contentsOf: clip)
        bytes[0] = bytes[0] ^ 0xFF
        try bytes.write(to: clip)
        await refused(packs, damaged, saying: "damaged")

        let missing = try pack("pack2")
        try files.removeItem(at: missing.appendingPathComponent("thumbs/SC-001.jpg"))
        let lost = await packs.check(folder: missing)
        XCTAssertTrue(lost.problems.contains { $0.contains("missing") })
        await refused(packs, missing, saying: "missing")

        let newer = try pack("pack2")
        let manifest = newer.appendingPathComponent("pack.json")
        let text = try String(contentsOf: manifest, encoding: .utf8)
        try text.replacingOccurrences(of: "\"schema_version\": 1", with: "\"schema_version\": 2")
            .write(to: manifest, atomically: true, encoding: .utf8)
        await refused(packs, newer, saying: "newer")

        await refused(packs, try folder(), saying: "pack.json")

        XCTAssertEqual(packs.packVersion, "t1")
        XCTAssertEqual(kept(root), 1)
        XCTAssertEqual(store(root).packVersion, "t1")
    }

    func testTheParentFolderCanBeChosen() async throws {
        let parent = try folder()
        _ = try pack("pack", in: parent, as: "Shot Guide Pack")
        let packs = store(try folder())
        try await packs.install(from: parent) { _ in }
        XCTAssertEqual(packs.packVersion, "t1")
    }
}
