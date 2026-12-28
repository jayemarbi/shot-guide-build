import XCTest
@testable import ShotGuide

final class CatalogueTests: XCTestCase {
    private func decode(_ json: String) throws -> ShotCatalogue {
        try JSONDecoder().decode(ShotCatalogue.self, from: Data(json.utf8))
    }

    func testTheFixtureCatalogueAndGuidesLoad() throws {
        let catalogue = try Fixtures.catalogue()
        XCTAssertEqual(catalogue.shots.count, 95)
        XCTAssertEqual(catalogue.all.count, 100)
        XCTAssertEqual(try Fixtures.guides().contexts.count, 9)
        for item in catalogue.all {
            XCTAssertEqual(catalogue.resolve(item.ref)?.name, item.name)
        }
        XCTAssertNil(catalogue.resolve("SC-999"))
        XCTAssertNil(catalogue.resolve("SC-001+nothing"))
        XCTAssertNil(catalogue.resolve(""))
    }

    func testOnlyIdAndNameAreRequired() throws {
        let catalogue = try decode(#"{"shots":[{"id":"SC-001","name":"One","plan_s":"soon","film":7}]}"#)
        let shot = try XCTUnwrap(catalogue.shots.first)
        XCTAssertEqual(shot.setup, "handheld")
        XCTAssertEqual(shot.setupAlone, "handheld")
        XCTAssertEqual(shot.light, "any")
        XCTAssertEqual(shot.planS, 30)
        XCTAssertEqual(shot.film, FilmSpec())
        XCTAssertNil(shot.places)
        XCTAssertThrowsError(try decode(#"{"shots":[{"id":"SC-001"}]}"#))
    }

    func testFilmUseAndAppAreRead() throws {
        let catalogue = try decode("""
        {"shots":[{"id":"SC-001","name":"One","use":{"landscape_option":true},
        "app":{"status":"exact","master_lines":["A line"]},
        "film":{"native":true,"shot":"WIDE","lens":"tele","fps":60,"mount":"tripod","time_lapse":true,
        "length_s":12,"stop_by_self":true}}]}
        """)
        let shot = try XCTUnwrap(catalogue.shots.first)
        XCTAssertTrue(shot.landscapeOption)
        XCTAssertEqual(shot.appStatus, "exact")
        XCTAssertEqual(shot.masterLines, ["A line"])
        XCTAssertTrue(shot.film.native && shot.film.timeLapse && shot.film.stopByItself)
        XCTAssertEqual(shot.film.lengthS, 12)
        XCTAssertEqual(shot.film.fps, 60)
    }

    func testSearchAndFilters() throws {
        let catalogue = try decode("""
        {"contexts":[{"id":"running-fitness","name":"Running"}],"shots":[
        {"id":"SC-001","name":"Caf\u{00E9} Walk","category":"Moving","contexts":["running-fitness"],"setup":"tripod",
         "setup_alone":"tripod","named_variations":[{"key":"two","name":"Both of us","needs_extra":"Another person",
         "contexts":["everyday-life"]}]},
        {"id":"SC-002","name":"Dusk","one_line":"Quiet water","category":"Light","light":"low","setup":"handheld"}]}
        """)
        func refs(_ text: String, _ filter: LibraryFilter = LibraryFilter()) -> [String] {
            catalogue.search(text, filter: filter).map { $0.ref }
        }
        XCTAssertEqual(refs(""), ["SC-001", "SC-001+two", "SC-002"])
        XCTAssertEqual(refs("CAFE walk"), ["SC-001"])
        XCTAssertEqual(refs("water"), ["SC-002"])
        XCTAssertEqual(refs("running"), ["SC-001"])
        XCTAssertEqual(refs("", LibraryFilter(context: "everyday-life")), ["SC-001+two"])
        XCTAssertEqual(refs("", LibraryFilter(category: "Light")), ["SC-002"])
        XCTAssertEqual(refs("", LibraryFilter(aloneOnly: true)), ["SC-001", "SC-002"])
        XCTAssertEqual(refs("", LibraryFilter(noTripod: true)), ["SC-002"])
        XCTAssertEqual(refs("", LibraryFilter(lowLight: true)), ["SC-002"])
    }
}
