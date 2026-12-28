import XCTest


final class ShootPagesTests: XCTestCase {
    private var app: XCUIApplication!
    private var step = 0

    override func setUpWithError() throws {
        continueAfterFailure = true
        app = XCUIApplication()
        let pack = Bundle(for: ShootPagesTests.self).resourceURL?.appendingPathComponent("Fixtures/pack-full").path ?? ""
        app.launchArguments = ["-shootPack", pack]
        addUIInterruptionMonitor(withDescription: "Permissions") { alert in
            for name in ["Allow While Using App", "Allow", "OK", "Allow Once"] where alert.buttons[name].exists {
                alert.buttons[name].tap()
                return true
            }
            return false
        }
        app.launch()
        XCTAssertTrue(app.buttons["Quick capture"].waitForExistence(timeout: 30))
    }


    private func allow() {
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<4 {
            let names = ["Allow While Using App", "Allow", "OK"]
            guard let answer = names.map({ system.alerts.buttons[$0] }).first(where: { $0.exists }) else { return }
            answer.tap()
            sleep(1)
        }
    }

    private func picture(_ name: String) {
        allow()
        step += 1
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = String(format: "%02d-%@", step, name)
        attachment.lifetime = .keepAlways
        add(attachment)
    }


    private func item(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    private func button(_ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    @discardableResult
    private func tap(_ text: String, wait: TimeInterval = 10) -> Bool {
        let target = button(text)
        guard target.waitForExistence(timeout: wait) else {
            XCTFail("No button: \(text)")
            picture("missing-\(text.filter { $0.isLetter })")
            return false
        }
        for _ in 0..<5 where !target.isHittable {
            app.swipeUp()
        }
        target.tap()
        sleep(1)
        return true
    }

    func test1GuidedShoot() throws {
        sleep(3)
        picture("home")
        tap("Guided shoot")
        picture("guided")
        let contexts = app.scrollViews.buttons
        XCTAssertTrue(contexts.firstMatch.waitForExistence(timeout: 10))
        contexts.element(boundBy: min(1, max(contexts.count - 1, 0))).tap()
        sleep(1)
        picture("setup")
        for mode in ["Light", "Standard", "Cinematic"] {
            XCTAssertTrue(button(mode).exists, mode)
        }
        tap("Make my plan")
        sleep(1)
        picture("shoot")
        XCTAssertTrue(button("Film it").waitForExistence(timeout: 10))
        app.swipeUp()
        picture("shoot-lower")
        XCTAssertTrue(item("More ideas").exists)
        app.swipeDown()
        app.swipeDown()
        let before = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Next'")).firstMatch.label
        tap("Swap this shot")
        picture("swap")
        XCTAssertTrue(button("Choose from the library").waitForExistence(timeout: 10))
        tap("Cancel")
        tap("Skip this shot")
        picture("skipped")
        XCTAssertNotEqual(app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Next'")).firstMatch.label, before)
        XCTAssertTrue(item("Skipped").exists)
        XCTAssertFalse(app.images["Filmed"].exists)
        tap("Film it")
        sleep(4)
        picture("camera")
        app.terminate()
        app.launch()
        XCTAssertTrue(item("Continue").waitForExistence(timeout: 20))
        picture("home-continue")
    }

    func test2QuickCaptureIsOneTap() throws {
        app.buttons["Quick capture"].tap()
        sleep(4)
        XCTAssertFalse(app.buttons["Guided shoot"].isHittable)
        picture("quick-capture")
    }

    func test3LibraryAndCard() throws {
        sleep(3)
        tap("Shot library")
        sleep(2)
        picture("library")
        let shots = app.scrollViews.buttons
        XCTAssertGreaterThan(shots.count, 4)
        let search = app.textFields.firstMatch.exists ? app.textFields.firstMatch : app.searchFields.firstMatch
        XCTAssertTrue(search.exists)

        let card = shots.allElementsBoundByIndex.first { $0.frame.height > 150 && $0.isHittable }
        try XCTUnwrap(card).tap()
        sleep(3)
        picture("card")
        XCTAssertTrue(button("Film it").waitForExistence(timeout: 10))
        for name in ["Half speed", "Pause"] where button(name).exists {
            button(name).tap()
        }
        picture("card-half-speed")

        app.swipeUp()
        sleep(1)
        let more = app.buttons.matching(NSPredicate(format: "label == 'More'")).allElementsBoundByIndex.last
        try XCTUnwrap(more).tap()
        sleep(1)
        picture("card-more")
        XCTAssertTrue(app.staticTexts["Camera"].exists || app.staticTexts["Evidence"].exists)
        XCTAssertFalse(item("No camera is available").exists)
    }

    func test4PlannedAndPack() throws {
        tap("Planned shoot")
        picture("planned")
        XCTAssertTrue(item("Import a brief").exists)
        tap("Shot Guide Pack")
        picture("pack")
    }

    func test5MyShoots() throws {
        tap("My shoots")
        sleep(1)
        picture("shoots")
        XCTAssertTrue(item("older way").waitForExistence(timeout: 10))
    }
}
