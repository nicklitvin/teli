import XCTest

/// Takes the App Store screenshots, as PNGs in /tmp/teli-shots on the Mac running the simulator.
/// The workflow puts listing/demo-data.py's logbook in the app first.
final class Screenshots: XCTestCase {
    private var app: XCUIApplication!
    /// As if you'd already seen what's new in this version.
    private let seen = ["-teli.version.seen", "99.0", "-noReminderQuestion"]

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
        app.launchArguments = ["-teli.version.seen", "1.19.4", "-noReminderQuestion"]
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

    /// Not for the listing: erases everything, then gets it back from the auto-save.
    func testAutoSave() throws {
        let row = { (start: String) in self.app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch }
        app.buttons["Settings"].firstMatch.tap()
        sleep(2)
        try shoot("auto-save")
        row("Reset everything").tap()
        app.alerts.buttons["Erase all"].tap()
        sleep(2)
        XCTAssertTrue(row("Import backup").label.contains("Teli auto-save.json"))
        row("Import backup").tap()
        XCTAssertTrue(row("Choose another file").waitForExistence(timeout: 5))
        sleep(1)
        try shoot("auto-save-import")

        // Next time, as if the data had gone missing rather than been erased.
        app.terminate()
        app.launchArguments = seen + ["-teli.autosave.answered", "none"]
        app.launch()
        let alert = app.alerts["Backup found"]
        XCTAssertTrue(alert.waitForExistence(timeout: 30))
        try shoot("auto-save-found")
        alert.buttons["Import"].tap()
        sleep(3)
        app.buttons["Settings"].firstMatch.tap()
        XCTAssertTrue(row("Your stats").waitForExistence(timeout: 10))
        XCTAssertFalse(row("Your stats").label.contains("Nothing"))
    }

    /// Not for the listing: checks opening Teli asks to send reminders, and Settings then shows them on.
    func testReminder() throws {
        app.terminate()
        app.launchArguments = ["-teli.version.seen", "99.0"]
        app.launch()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"].firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 30))
        allow.tap()
        sleep(2)
        app.buttons["Settings"].firstMatch.tap()
        let toggle = app.switches.matching(NSPredicate(format: "label CONTAINS 'Weekly reminder'")).firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        sleep(1)
        XCTAssertEqual(toggle.value as? String, "1")
        try shoot("reminder")
    }

    /// Not for the listing: writes to support from Settings.
    func testSupport() throws {
        app.buttons["Settings"].firstMatch.tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Contact support'")).firstMatch
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your stats'")).firstMatch.waitForExistence(timeout: 10))
        for _ in 0..<5 where !row.exists || !row.isHittable { app.swipeUp() }
        row.tap()
        let box = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == 'Your message'")).firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Send"].isEnabled)
        box.tap()
        box.typeText("Test message from the screenshot run")
        sleep(1)
        try shoot("support")
        XCTAssertTrue(app.buttons["Send"].isEnabled)
    }

    /// Not for the listing: a title's page has no X, and a swipe down closes it.
    func testTitlePage() throws {
        let rate = app.buttons["Rate"].firstMatch
        rate.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: -50)).tap()
        let save = app.buttons["Rate it"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        sleep(1)
        try shoot("title")
        XCTAssertFalse(app.navigationBars.buttons.firstMatch.exists)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
    }

    func testStats() throws {
        app.buttons["Settings"].firstMatch.tap()
        sleep(2)
        try shoot("settings")  // for the Remove ads purchase's review, not the listing
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Your stats'")).firstMatch.tap()
        sleep(3)
        try shoot("stats")
        XCTAssertTrue(app.buttons["Export galaxy"].exists)
        app.swipeUp()
        sleep(2)
        try shoot("stats-more")
        app.swipeUp()
        sleep(2)
        try shoot("stats-end")
    }
}
