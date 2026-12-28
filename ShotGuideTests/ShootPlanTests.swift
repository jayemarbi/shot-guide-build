import XCTest
@testable import ShotGuide

final class ShootPlanTests: XCTestCase {
    private struct Case: Decodable {
        let plan: ShootPlan
        let filmed: [String]
        let next: String?
        let complete: Bool
        let left: [String]
    }

    func testNextAndCompleteMatchThePCEngine() throws {
        let cases = try Fixtures.load([Case].self, "next.json")
        XCTAssertGreaterThan(cases.count, 100)
        for (number, one) in cases.enumerated() {
            let filmed = Set(one.filmed)
            XCTAssertEqual(one.plan.next(filmed: filmed)?.id, one.next, "case \(number)")
            XCTAssertEqual(one.plan.isCovered(filmed: filmed), one.complete, "case \(number)")
            XCTAssertEqual(one.plan.essentialsLeft(filmed: filmed).map { $0.id }, one.left, "case \(number)")
        }
    }

    private func guided() throws -> (ShootPlan, ShotCatalogue) {
        let catalogue = try Fixtures.catalogue()
        let plan = ShootPlanner.plan(context: "travel", sub: "hike", mode: "standard", gear: ["tripod"], people: 1,
                                     light: "day", lightEnd: nil, recent: [], catalogue: catalogue,
                                     guides: try Fixtures.guides())
        return (plan, catalogue)
    }

    func testSkipIsNeverFilmed() throws {
        var (plan, _) = try guided()
        let first = try XCTUnwrap(plan.items.first)
        plan.skip(first.id)
        plan.skip(first.id)
        plan.skip("nothing")
        XCTAssertEqual(plan.skipped, [first.id])
        XCTAssertNotEqual(plan.next(filmed: [])?.id, first.id)
        plan.unskip(first.id)
        XCTAssertEqual(plan.next(filmed: [])?.id, first.id)
    }

    func testSwapKeepsThePlaceAndOffersTheOldShot() throws {
        var (plan, catalogue) = try guided()
        let at = try XCTUnwrap(plan.items.firstIndex { !$0.alts.isEmpty })
        let old = plan.items[at]
        let new = old.alts[0]
        plan.swap(old.id, to: new, catalogue: catalogue)
        XCTAssertEqual(plan.items[at].id, new)
        XCTAssertEqual(plan.items[at].ref, new)
        XCTAssertEqual(plan.items[at].covers, old.covers)
        XCTAssertEqual(plan.items[at].alts.first, old.id)
        XCTAssertFalse(plan.ideas.contains { $0.ref == new })
    }

    func testAnAddedIdeaLeavesTheIdeasAndIsStillOffered() throws {
        var (plan, catalogue) = try guided()
        let idea = try XCTUnwrap(plan.ideas.first)
        let filmed = Set(plan.items.map { $0.id })
        let count = plan.items.count
        plan.add(idea.id, catalogue: catalogue, filmed: filmed)
        plan.add(idea.id, catalogue: catalogue, filmed: filmed)
        XCTAssertEqual(plan.items.count, count + 1)
        XCTAssertFalse(plan.ideas.contains { $0.id == idea.id })
        XCTAssertEqual(plan.next(filmed: filmed)?.id, idea.id)
        plan.remove(idea.id)
        XCTAssertEqual(plan.items.count, count)
    }

    func testASavedPlanComesBackTheSame() throws {
        var (plan, _) = try guided()
        plan.skip(plan.items[0].id)
        plan.places = [ShootPlace(id: "one", name: "Lorem")]
        plan.scripts = [ShootScript(id: "s", title: "Ipsum", kind: "talk", text: "Dolor")]
        let data = try JSONEncoder().encode(plan)
        XCTAssertEqual(try JSONDecoder().decode(ShootPlan.self, from: data), plan)
    }

    func testAPlanThatCannotBeReadNeverFails() throws {
        let json = #"{"source":7,"mode":"epic","people":"two","items":[{"id":"a","level":3},"x"],"places":5}"#
        let plan = try JSONDecoder().decode(ShootPlan.self, from: Data(json.utf8))
        XCTAssertEqual(plan.source, "list")
        XCTAssertEqual(plan.mode, "epic")
        XCTAssertEqual(plan.people, 1)
        XCTAssertEqual(plan.items.count, 2)
        XCTAssertEqual(plan.items.first?.level, "supporting")
        XCTAssertTrue(plan.places.isEmpty)
        XCTAssertNoThrow(try JSONDecoder().decode(ShootPlan.self, from: Data("[1]".utf8)))
    }
}
