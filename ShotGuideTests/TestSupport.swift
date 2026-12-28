import XCTest
@testable import ShotGuide


enum Fixtures {
    private final class Token {}

    static var bundle: Bundle { Bundle(for: Token.self) }

    static func url(_ name: String) throws -> URL {
        let folder = try XCTUnwrap(bundle.resourceURL).appendingPathComponent("Fixtures", isDirectory: true)
        return folder.appendingPathComponent(name)
    }

    static func load<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(contentsOf: url(name)))
    }

    static func catalogue() throws -> ShotCatalogue {
        try load(ShotCatalogue.self, "catalogue.json")
    }

    static func guides() throws -> ShootGuides {
        try load(ShootGuides.self, "guides.json")
    }
}
