import XCTest




final class TourTests: XCTestCase {

    static let pages = [
        "home",
        "new-journey", "journey",
        "new-spot", "pin", "spot", "spot-open", "spot-more", "spot-quick", "spot-travel", "spot-broll",
        "spot-sounds", "spot-creative", "spot-after", "spot-info",
        "new-experience", "experience",
        "new-stay", "stay",
        "new-idea", "idea",
        "completed",
        "scenes", "scene"
    ]

    func testTour() throws {
        continueAfterFailure = true

        let wanted = (ProcessInfo.processInfo.environment["TOUR_PAGES"] ?? "")
            .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        for (index, page) in Self.pages.enumerated() where wanted.isEmpty || wanted.contains(page) {
            let app = XCUIApplication()
            app.launchArguments = ["-tour", page]
            app.launch()
            sleep(4)
            var last: Data? = nil
            for shot in 1...8 {
                let screen = XCUIScreen.main.screenshot()
                let middle = Self.middle(of: screen)
                if let last, last == middle {
                    break
                }
                let attachment = XCTAttachment(screenshot: screen)
                attachment.name = String(format: "%02d-%@-%d", index + 1, page, shot)
                attachment.lifetime = .keepAlways
                add(attachment)
                last = middle
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.88))
                let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
                start.press(forDuration: 0.1, thenDragTo: end)
                sleep(2)
            }
            app.terminate()
        }
    }



    private static func middle(of screen: XCUIScreenshot) -> Data {
        guard let image = screen.image.cgImage else { return screen.pngRepresentation }
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        let box = CGRect(x: 0, y: height * 0.15, width: width * 0.94, height: height * 0.7)
        guard let cropped = image.cropping(to: box) else { return screen.pngRepresentation }
        return UIImage(cgImage: cropped).pngData() ?? screen.pngRepresentation
    }
}
