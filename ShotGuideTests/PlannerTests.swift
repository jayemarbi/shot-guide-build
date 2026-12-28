import XCTest
@testable import ShotGuide


final class PlannerTests: XCTestCase {
    private struct Item: Decodable, Equatable {
        let ref: String
        let level: String
        let when: String
        let covers: String
        let setup: String
        let prop: Bool
        let minutes: Double
        let line: String?
        let alts: [String]
    }

    private struct Expected: Decodable {
        let items: [Item]
        let ideas: [Item]
        let minutes: Double
        let gear: [String]
    }

    private struct Case: Decodable {
        let context: String
        let sub: String?
        let mode: String
        let gear: [String]
        let people: Int
        let light: String
        let lightEnd: String?
        let recent: [String]
        let expect: Expected

        enum CodingKeys: String, CodingKey {
            case context, sub, mode, gear, people, light, recent, expect
            case lightEnd = "light_end"
        }
    }

    private func plain(_ item: ShootItem) -> Item {
        XCTAssertEqual(item.id, item.ref)
        return Item(ref: item.ref ?? "", level: item.level, when: item.when, covers: item.covers, setup: item.setup,
                    prop: item.propPhone, minutes: item.minutes, line: item.line, alts: item.alts)
    }

    func testPlansMatchThePCEngine() throws {
        let catalogue = try Fixtures.catalogue()
        let guides = try Fixtures.guides()
        let cases = try Fixtures.load([Case].self, "plans.json")
        XCTAssertGreaterThan(cases.count, 100)
        for (number, one) in cases.enumerated() {
            let plan = ShootPlanner.plan(context: one.context, sub: one.sub, mode: one.mode, gear: Set(one.gear),
                                         people: one.people, light: one.light, lightEnd: one.lightEnd,
                                         recent: Set(one.recent), catalogue: catalogue, guides: guides)
            let tag = "case \(number): \(one.context)/\(one.sub ?? "-")/\(one.mode)"
            XCTAssertEqual(plan.items.map { plain($0) }, one.expect.items, tag)
            XCTAssertEqual(plan.ideas.map { plain($0) }, one.expect.ideas, tag)
            XCTAssertEqual(plan.minutes, one.expect.minutes, tag)
            XCTAssertEqual(plan.gear, one.expect.gear, tag)
            XCTAssertEqual(plan.source, "guided")
        }
    }
}
