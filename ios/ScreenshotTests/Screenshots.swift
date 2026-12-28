import XCTest

/// Takes the App Store screenshots, as PNGs in /tmp/teli-shots on the Mac running the simulator.
/// The workflow puts listing/demo-data.py's logbook in the app first.
final class Screenshots: XCTestCase {
    private var app: XCUIApplication!
    /// As if you'd already seen what's new in this version.
    private let seen = ["-teli.version.seen", "99.0"]

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = seen
        app.launch()
        // The map opens whole, then flies to the first pick.
        XCTAssertTrue(app.buttons["Rate"].firstMatch.waitForExistence(timeout: 30))
        sleep(6)
    }

    private func shoot(_ name: String) throws {
        let dir = URL(fileURLWithPath: "/tmp/teli-shots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: dir.appendingPathComponent("\(name).png"))
    }

    private var filters: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Filters'")).firstMatch
    }

    func testPicks() throws { try shoot("picks") }

    func testGalaxy() throws {
        // Once zoomed all the way in, a tap on the zoom button flies out to the whole map.
        for _ in 0..<2 { app.pinch(withScale: 8, velocity: 8) }
        sleep(1)
        app.descendants(matching: .any)["Zoom"].firstMatch.tap()
        sleep(4)
        try shoot("galaxy")
    }

    func testRate() throws {
        app.buttons["Rate"].firstMatch.tap()
        let good = app.buttons["Good"].firstMatch
        XCTAssertTrue(good.waitForExistence(timeout: 5))
        good.tap()
        app.switches.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        sleep(1)
        try shoot("rate")
    }

    func testFilters() throws {
        filters.tap()
        sleep(2)
        try shoot("filters")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Watched'")).firstMatch.tap()
        sleep(1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show '")).firstMatch.tap()
        sleep(4)
        try shoot("watched")
    }

    /// Not for the listing: checks what's new comes up after an update, and goes away.
    func testWhatsNew() throws {
        app.terminate()
        app.launchArguments = ["-teli.version.seen", "1.19.4"]
        app.launch()
        let done = app.buttons["Continue"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 20))
        sleep(2)
        try shoot("whats-new")
        done.tap()
        XCTAssertTrue(app.buttons["Rate"].firstMatch.waitForExistence(timeout: 10))
    }

    /// Not for the listing: checks the ad consent form comes up for someone in the EU.
    func testConsent() throws {
        app.terminate()
        app.launchArguments = seen + ["-inEurope"]
        app.launch()
        let form = app.webViews.firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 90))
        sleep(4)
        try shoot("consent")
        let agree = app.buttons["Consent"].firstMatch
        XCTAssertTrue(agree.waitForExistence(timeout: 5))
        agree.tap()
        sleep(4)
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ad privacy choices'")).firstMatch.waitForExistence(timeout: 10))
        try shoot("consent-settings")
    }

    /// Not for the listing: checks a rating asks to send reminders, and Settings then shows them on.
    func testReminder() throws {
        app.buttons["Rate"].firstMatch.tap()
        let good = app.buttons["Good"].firstMatch
        XCTAssertTrue(good.waitForExistence(timeout: 5))
        good.tap()
        app.buttons["Finish"].firstMatch.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"].firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 15))
        allow.tap()
        sleep(2)
        app.buttons["Settings"].firstMatch.tap()
        let toggle = app.switches.matching(NSPredicate(format: "label CONTAINS 'Weekly reminder'")).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        sleep(1)
        XCTAssertEqual(toggle.value as? String, "1")
        try shoot("reminder")
    }

    func testStats() throws {
        app.buttons["Settings"].firstMatch.tap()
        sleep(2)
        try shoot("settings")  // for the Remove ads purchase's review, not the listing
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your stats'")).firstMatch.tap()
        sleep(3)
        try shoot("stats")
    }
}
