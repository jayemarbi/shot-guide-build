import XCTest
@testable import ShotGuide

final class FilmingBriefTests: XCTestCase {
    private struct Item: Decodable, Equatable {
        let id: String
        let ref: String?
        let title: String?
        let level: String
        let setup: String
        let prop: Bool
        let minutes: Double
        let location: String?
        let script: String?
        let instructions: String?
        let note: String?
        let recordS: Double?
        let orientation: String?
    }

    private struct Expected: Decodable {
        let name: String
        let context: String?
        let sub: String?
        let gear: [String]
        let people: Int
        let minutes: Double
        let items: [Item]
        let briefID: String?
        let projectID: String?
        let storyID: String?
        let places: [String]
        let scripts: [String]
    }

    private struct Case: Decodable {
        let name: String
        let text: String
        let errors: [String]
        let warnings: [String]
        let expect: Expected?
    }

    func testBriefsMatchThePCChecks() throws {
        let catalogue = try Fixtures.catalogue()
        let guides = try Fixtures.guides()
        let cases = try Fixtures.load([Case].self, "briefs.json")
        XCTAssertGreaterThan(cases.count, 30)
        for one in cases {
            do {
                let read = try FilmingBrief.read(data: Data(one.text.utf8), catalogue: catalogue, guides: guides)
                XCTAssertTrue(one.errors.isEmpty, one.name)
                XCTAssertEqual(read.warnings, one.warnings, one.name)
                let want = try XCTUnwrap(one.expect, one.name)
                let plan = read.plan
                XCTAssertEqual(read.name, want.name, one.name)
                XCTAssertEqual(plan.source, "planned", one.name)
                XCTAssertEqual(plan.context, want.context, one.name)
                XCTAssertEqual(plan.sub, want.sub, one.name)
                XCTAssertEqual(plan.gear, want.gear, one.name)
                XCTAssertEqual(plan.people, want.people, one.name)
                XCTAssertEqual(plan.minutes, want.minutes, accuracy: 0.001, one.name)
                XCTAssertEqual(plan.briefID, want.briefID, one.name)
                XCTAssertEqual(plan.projectID, want.projectID, one.name)
                XCTAssertEqual(plan.storyID, want.storyID, one.name)
                XCTAssertEqual(plan.places.map { $0.id }, want.places, one.name)
                XCTAssertEqual(plan.scripts.map { $0.id }, want.scripts, one.name)
                let items = plan.items.map { item in
                    Item(id: item.id, ref: item.ref, title: item.title, level: item.level, setup: item.setup,
                         prop: item.propPhone, minutes: item.minutes, location: item.location, script: item.script,
                         instructions: item.instructions, note: item.note, recordS: item.recordS,
                         orientation: item.orientation)
                }
                XCTAssertEqual(items, want.items, one.name)
            } catch let problem as FilmingBrief.Problem {
                XCTAssertEqual(problem.messages, one.errors, one.name)
            }
        }
    }

    func testAFileThatIsNotJSON() throws {
        let catalogue = try Fixtures.catalogue()
        XCTAssertThrowsError(try FilmingBrief.read(data: Data("{oops".utf8), catalogue: catalogue)) { error in
            XCTAssertTrue(error.localizedDescription.hasPrefix("The file is not valid JSON"))
        }
        XCTAssertThrowsError(try FilmingBrief.read(data: Data([0xFF, 0xFE, 0x00]), catalogue: catalogue))
    }
}
