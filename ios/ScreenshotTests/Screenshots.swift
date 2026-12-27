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

    /// Not for the listing: "Enjoying Teli?" comes up by itself after a few ratings, but not right away.
    private func launchForReview(ratings: Int = 3) {
        app.terminate()
        let now = Date().timeIntervalSinceReferenceDate
        let timing = "{\"firstUse\":\(now - 30 * 86_400),\"ratings\":\(ratings),\"readyAt\":\(now),\"asks\":0,\"isDone\":false}"
        // In quotes: a launch value that starts with a brace would arrive as a dictionary, not as text.
        app.launchArguments = seen + ["-teli.review", "\"" + timing.replacingOccurrences(of: "\"", with: "\\\"") + "\""]
        app.launch()
        XCTAssertTrue(app.buttons["Rate"].firstMatch.waitForExistence(timeout: 30))
    }

    func testReviewFeedback() throws {
        launchForReview()
        let question = app.staticTexts["Enjoying Teli?"]
        XCTAssertFalse(question.exists)
        XCTAssertTrue(question.waitForExistence(timeout: 40))
        sleep(1)
        try shoot("review-question")
        app.buttons["Not really"].tap()
        let box = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == %@", "What didn’t you like?")).firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Send"].isEnabled)
        XCTAssertTrue(app.buttons["Write an App Store review"].exists)
        box.tap()
        box.typeText("Automated test, please ignore")
        sleep(1)
        try shoot("review-feedback")
        app.buttons["Send"].tap()
        XCTAssertTrue(app.staticTexts["Thank you"].waitForExistence(timeout: 5))
        try shoot("review-thanks")
        XCTAssertTrue(app.staticTexts["Thank you"].waitForNonExistence(timeout: 10))
    }

    func testReviewYes() throws {
        launchForReview()
        let yes = app.buttons["Yes, I like it"]
        XCTAssertTrue(yes.waitForExistence(timeout: 40))
        yes.tap()
        // Apple's own pop-up is drawn by the system: it may count as the app's or as the Home Screen's.
        let apple = [app!, XCUIApplication(bundleIdentifier: "com.apple.springboard")].map { $0.buttons["Not Now"] }
        let end = Date().addingTimeInterval(40)
        while !apple.contains(where: \.exists), Date() < end { sleep(1) }
        sleep(1)
        try shoot("review-apple")
        if !apple.contains(where: \.exists) { print("NO RATING", app.debugDescription) }
        XCTAssertTrue(apple.contains(where: \.exists), "Apple's rating didn't come up")
    }

    func testReviewStaysAway() throws {
        launchForReview(ratings: 2)
        XCTAssertFalse(app.staticTexts["Enjoying Teli?"].waitForExistence(timeout: 20), "too few ratings")
        launchForReview()
        app.buttons["Rate"].firstMatch.tap()
        XCTAssertFalse(app.staticTexts["Enjoying Teli?"].waitForExistence(timeout: 20), "came up while rating")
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
