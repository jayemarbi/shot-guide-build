import XCTest
@testable import ShotGuide


@MainActor
final class ShootStoreTests: XCTestCase {
    private var store: TripStore!
    private var made: [UUID] = []

    override func setUp() async throws {
        store = TripStore()
        made = []
    }

    override func tearDown() async throws {
        for id in made {
            store.deleteTrip(id)
        }
        store = nil
    }

    private func clip(_ file: String, item: String? = nil, quick: Bool? = nil) -> Clip {
        var clip = Clip(fileName: file, shot: "BROLL", take: 1, variant: nil, recordedAt: Date(), timeZoneID: "UTC",
                        durationSeconds: 5, latitude: nil, longitude: nil, light: "Day", lens: "1x", fps: 30,
                        resolution: "4K", inShot: false, tags: [], favourite: false, notes: "")
        clip.catalogID = item.map { String($0.prefix(6)) }
        clip.planItem = item
        clip.quick = quick
        return clip
    }

    private var plan: ShootPlan {
        var plan = ShootPlan(source: "guided", context: "fitness", sub: "run", mode: "light")
        plan.items = [ShootItem(id: "SC-071", ref: "SC-071", level: "essential", when: "start"),
                      ShootItem(id: "SC-082", ref: "SC-082", level: "essential", when: "main", setup: "tripod"),
                      ShootItem(id: "SC-094", ref: "SC-094", level: "essential", when: "end")]
        return plan
    }

    private func start() throws -> UUID {
        let trip = try store.startShoot(name: "Test shoot", plan: plan, near: nil, latitude: nil, longitude: nil)
        made.append(trip.id)
        return trip.id
    }

    private func csvRows(_ trip: Trip) -> [[String: String]] {
        let lines = TripStore.catalogCSV(for: trip).replacingOccurrences(of: "\u{FEFF}", with: "")
            .components(separatedBy: "\r\n").filter { !$0.isEmpty }
        let names = fields(lines[0])
        return lines.dropFirst().map { line in
            let values = fields(line)
            XCTAssertEqual(values.count, names.count, "a value for every column")
            return Dictionary(uniqueKeysWithValues: zip(names, values))
        }
    }


    private func fields(_ line: String) -> [String] {
        var out = [""]
        var quoted = false
        for character in line {
            if character == "\"" {
                quoted.toggle()
            } else if character == "," && !quoted {
                out.append("")
            } else {
                out[out.count - 1].append(character)
            }
        }
        return out
    }

    func testFilmedSkippedAndQuickAreNeverMixedUp() throws {
        let id = try start()
        XCTAssertEqual(store.trip(id: id)?.nextItem?.id, "SC-071")
        store.addClip(clip("a.mov", quick: true), to: id)
        XCTAssertEqual(store.trip(id: id)?.filmedItems, [])
        XCTAssertEqual(store.trip(id: id)?.nextItem?.id, "SC-071")
        store.updateShoot(id) { $0.skip("SC-071") }
        XCTAssertEqual(store.trip(id: id)?.filmedItems, [])
        XCTAssertEqual(store.trip(id: id)?.nextItem?.id, "SC-082")
        store.addClip(clip("b.mov", item: "SC-082"), to: id)
        store.addClip(clip("c.mov", item: "SC-094"), to: id)
        let trip = try XCTUnwrap(store.trip(id: id))
        XCTAssertEqual(trip.filmedItems, ["SC-082", "SC-094"])
        XCTAssertNil(trip.nextItem)
        XCTAssertFalse(trip.essentialsFilmed)
        XCTAssertEqual(trip.shoot?.skipped, ["SC-071"])
        XCTAssertEqual(trip.shootProgressLine, "2 of 3")
    }

    func testUnusableAndRecoveredTakesDontCount() throws {
        let id = try start()
        var bad = clip("a.mov", item: "SC-071")
        bad.usable = false
        var found = clip("b.mov", item: "SC-082")
        found.recovered = true
        store.addClip(bad, to: id)
        store.addClip(found, to: id)
        XCTAssertEqual(store.trip(id: id)?.filmedItems, [])
    }

    func testDeletingTheTakeBringsTheShotBack() throws {
        let id = try start()
        let take = clip("a.mov", item: "SC-071")
        store.addClip(take, to: id)
        XCTAssertEqual(store.trip(id: id)?.nextItem?.id, "SC-082")
        store.deleteClip(take.id, from: id)
        XCTAssertEqual(store.trip(id: id)?.nextItem?.id, "SC-071")
    }

    func testAShootIsStillThereAfterReopening() throws {
        let id = try start()
        store.addClip(clip("a.mov", item: "SC-071"), to: id)
        store.updateShoot(id) { $0.skip("SC-082") }
        let again = TripStore()
        let trip = try XCTUnwrap(again.trip(id: id))
        XCTAssertEqual(trip.shoot, store.trip(id: id)?.shoot)
        XCTAssertEqual(trip.filmedItems, ["SC-071"])
        XCTAssertEqual(trip.nextItem?.id, "SC-094")
    }


    func testGoingBackToAnOlderVersionLosesNothing() throws {
        let id = try start()
        store.addClip(clip("a.mov", item: "SC-071"), to: id)
        store.addClip(clip("q.mov", quick: true), to: id)
        let trip = try XCTUnwrap(store.trip(id: id))
        let file = store.folderURL(for: trip).appendingPathComponent("trip.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["shoot"] = nil
        json["clips"] = (json["clips"] as? [[String: Any]])?.map { old in
            old.filter { !["catalogID", "variation", "level", "planItem", "scriptID", "shootPlace", "shootTitle", "quick"]
                .contains($0.key) }
        }
        try JSONSerialization.data(withJSONObject: json).write(to: file)
        let back = try XCTUnwrap(TripStore().trip(id: id))
        XCTAssertEqual(back.shoot, trip.shoot)
        XCTAssertEqual(back.filmedItems, ["SC-071"])
        XCTAssertEqual(back.clips.filter { $0.quick == true }.count, 1)
    }


    func testADamagedPlanNeverHidesTheOuting() throws {
        let id = try start()
        store.addClip(clip("a.mov", item: "SC-071"), to: id)
        let folder = store.folderURL(for: try XCTUnwrap(store.trip(id: id)))
        let file = folder.appendingPathComponent("trip.json")
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        json["shoot"] = ["items": "broken", "people": "many", "skipped": 4]
        try JSONSerialization.data(withJSONObject: json).write(to: file)
        try Data("not json".utf8).write(to: folder.appendingPathComponent("shoot.json"))
        XCTAssertEqual(TripStore().trip(id: id)?.clips.count, 1)
    }


    func testAnOutingFrom159OpensUnchanged() throws {
        let text = """
        {"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","place":"Old falls","fileCode":"OLDFALLS","state":"","country":"",
        "countryCode":"","continent":"","createdAt":"2026-12-01T01:00:00Z","folderPath":"Library/Old falls","category":"spot",
        "kind":"falls","listVersion":1,"clips":[{"id":"7F9619FF-8B86-D011-B42D-00C04FC964FF","fileName":"a.mov","shot":"WIDE",
        "take":1,"recordedAt":"2026-12-01T01:05:00Z","timeZoneID":"UTC","durationSeconds":8,"light":"Day","lens":"1x","fps":30,
        "resolution":"4K","inShot":false,"tags":["forest"],"favourite":true,"notes":"","shotLine":"S3"}]}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let trip = try decoder.decode(Trip.self, from: Data(text.utf8))
        XCTAssertFalse(trip.isShoot)
        XCTAssertTrue(trip.isMasterSpot)
        XCTAssertNil(trip.shoot)
        XCTAssertTrue(trip.clips[0].favourite)
        let row = csvRows(trip)[0]
        XCTAssertEqual(row["shot_line"], "S3")
        for name in ["catalogue_id", "variation", "shoot_mode", "level", "context", "brief_id", "shoot_place"] {
            XCTAssertEqual(row[name], "", name)
        }
    }

    func testTheExportColumnsKeepTheirPlaces() throws {
        let columns = TripStore.catalogColumns
        XCTAssertEqual(Array(columns.suffix(11)), ["catalogue_id", "variation", "shoot_mode", "level", "context", "project_id",
                                                   "story_id", "brief_id", "brief_item", "script_id", "shoot_place"])
        XCTAssertEqual(columns[columns.count - 12], "battery")
        XCTAssertEqual(Array(columns.prefix(3)), ["file", "place", "state"])
        XCTAssertEqual(Set(columns).count, columns.count)
        let id = try start()
        var take = clip("a.mov", item: "SC-071")
        take.level = "essential"
        store.addClip(take, to: id)
        store.addClip(clip("q.mov", quick: true), to: id)
        let rows = csvRows(try XCTUnwrap(store.trip(id: id)))
        XCTAssertEqual(rows[0]["catalogue_id"], "SC-071")
        XCTAssertEqual(rows[0]["shoot_mode"], "guided")
        XCTAssertEqual(rows[0]["level"], "essential")
        XCTAssertEqual(rows[0]["context"], "fitness/run")
        XCTAssertEqual(rows[0]["brief_item"], "")
        XCTAssertEqual(rows[1]["shoot_mode"], "quick")
        XCTAssertEqual(rows[1]["catalogue_id"], "")
    }

    func testQuickCaptureGoesToTheOpenShootOrToday() throws {
        let id = try start()
        XCTAssertEqual(try store.quickCaptureShoot(open: id).id, id)
        XCTAssertEqual(store.activeShoot()?.id, id)
        let today = try store.quickCaptureShoot(open: nil)
        made.append(today.id)
        XCTAssertNotNil(today.quickDay)
        XCTAssertEqual(try store.quickCaptureShoot(open: nil).id, today.id)
        XCTAssertNotEqual(store.activeShoot()?.id, today.id)
        let later = try store.quickCaptureShoot(open: nil, now: Date().addingTimeInterval(3 * 86400))
        made.append(later.id)
        XCTAssertNotEqual(later.id, today.id)
        store.setCompleted(true, tripID: id)
        XCTAssertNotEqual(try store.quickCaptureShoot(open: id).id, id)
    }


    func testReferenceMediaStaysOutOfTheShootsFolder() throws {
        let id = try start()
        store.addClip(clip("a.mov", item: "SC-071"), to: id)
        let folder = store.folderURL(for: try XCTUnwrap(store.trip(id: id)))
        let names = Set(try FileManager.default.contentsOfDirectory(atPath: folder.path))
        XCTAssertTrue(names.isSubset(of: ["trip.json", "catalog.csv", "shoot.json", "facts.txt", "costs.csv"]), "\(names)")
        XCTAssertFalse(folder.path.contains("ShotPacks"))
    }



    private func apply(_ film: FilmOverride) -> ShotPlan {
        var plan = film.shot.plan(take: 1, inShot: film.youInIt, variant: film.variant ?? 0, role: nil)
        film.apply(to: &plan)
        return plan
    }

    func testEveryShotOpensAPossibleCamera() throws {
        let catalogue = try Fixtures.catalogue()
        XCTAssertEqual(catalogue.shots.count, 95)
        for resolved in catalogue.all {
            for people in [1, 2] {
                let setup = ShootPlanner.setup(of: resolved.shot, gear: ["tripod", "gimbal"], people: people).name
                let item = ShootItem(id: resolved.ref, ref: resolved.ref, setup: setup)
                let film = FilmOverride.make(resolved, item: item, plan: nil)
                XCTAssertEqual(film.catalogID, resolved.shot.id)
                XCTAssertEqual(film.planItem, resolved.ref)
                let plan = apply(film)
                if !film.native {
                    XCTAssertEqual(plan.lens.rawValue, resolved.shot.film.lens, resolved.ref)
                    XCTAssertEqual(plan.fps, resolved.shot.film.fps, resolved.ref)
                    XCTAssertTrue(plan.steps.isEmpty, resolved.ref)
                    XCTAssertNil(plan.overlay, resolved.ref)
                    XCTAssertNil(plan.zoomRamp, resolved.ref)
                    XCTAssertNil(plan.role, resolved.ref)
                    XCTAssertFalse([ShotType.oneTake, .dance, .voiceover, .matchCut, .clone].contains(film.shot), resolved.ref)
                }
                if film.youInIt {
                    XCTAssertEqual(film.mount, .tripod, resolved.ref)
                }
            }
        }
    }

    func testAloneAShotOfYouIsNeverHandheld() throws {
        let catalogue = try Fixtures.catalogue()
        for id in ["SC-036", "SC-053", "SC-068", "SC-076", "SC-082", "SC-086", "SC-089", "SC-090"] {
            let shot = try XCTUnwrap(catalogue.resolve(id)).shot
            let alone = ShootPlanner.setup(of: shot, gear: ["tripod"], people: 1)
            XCTAssertEqual(alone.name, "tripod", id)
            XCTAssertTrue(ShootPlanner.setup(of: shot, gear: [], people: 1).prop, id)
        }
    }

    func testABriefsLineAndPlaceReachTheCamera() {
        var plan = ShootPlan(source: "planned")
        plan.places = [ShootPlace(id: "top", name: "The top")]
        plan.scripts = [ShootScript(id: "s1", title: "Line", kind: "line", text: "We made it")]
        let item = ShootItem(id: "one", ref: nil, title: "At the sign", level: "essential", location: "top", script: "s1",
                             instructions: "Keep the sign on the left", recordS: 12, orientation: "landscape")
        let film = FilmOverride.make(nil, item: item, plan: plan)
        XCTAssertEqual(film.title, "At the sign")
        XCTAssertEqual(film.place, "The top")
        XCTAssertEqual(film.scriptID, "s1")
        XCTAssertNil(film.catalogID)
        XCTAssertTrue(film.before.contains("We made it"))
        XCTAssertTrue(film.before.contains("Keep the sign on the left."))
        let used = apply(film)
        XCTAssertEqual(used.filming, .landscape)
        XCTAssertEqual(used.manualLength, 12)
        XCTAssertNil(used.autoStop)
    }

    func testQuickCaptureNeverFillsAPlannedShot() {
        let film = FilmOverride.quickCapture
        XCTAssertNil(film.planItem)
        XCTAssertNil(film.catalogID)
        XCTAssertTrue(film.quick)
        XCTAssertEqual(apply(film).filming, .either)
    }

    func testACatalogueShotKeepsItsOwnTiming() {
        let plan = apply(FilmOverride.quickCapture)
        let before = TimingStore.load(.bRoll, plan: plan)
        let own = ShotTiming(countdown: 3, stopsByItself: true, length: 41)
        TimingStore.save(own, shot: .bRoll, plan: plan, catalogue: "test-only")
        XCTAssertEqual(TimingStore.load(.bRoll, plan: plan, catalogue: "test-only"), own)
        XCTAssertEqual(TimingStore.load(.bRoll, plan: plan), before)
        UserDefaults.standard.removeObject(forKey: "timing.catalogue.test-only")
    }
}
