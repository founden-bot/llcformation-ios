import XCTest

/// Taps through what a reader does: price a state, start with a service, rank the states, save a company.
final class WalkTests: XCTestCase {
    private func open(_ arguments: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        // The first launch on a cold test machine takes far longer than any on a phone.
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 120), "the app did not open")
        return app
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testPriceAStateAndStart() {
        let app = open()
        XCTAssertTrue(app.navigationBars["Wyoming LLC"].waitForExistence(timeout: 20))
        app.buttons.containing(NSPredicate(format: "label CONTAINS 'Wyoming'")).firstMatch.tap()
        let search = app.searchFields["Find a state"]
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        search.typeText("Dela")
        keep("10-state-picker")
        app.buttons["Delaware"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Delaware LLC"].waitForExistence(timeout: 10))
        app.buttons["C corporation"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Delaware C corp"].waitForExistence(timeout: 10))
        keep("11-delaware-corp")
        app.buttons["LLC"].firstMatch.tap()
        let service = app.buttons.containing(NSPredicate(format: "label CONTAINS 'then $'")).firstMatch
        for _ in 0..<6 where !service.isHittable { app.swipeUp() }
        service.tap()
        XCTAssertTrue(app.navigationBars["The full bill"].waitForExistence(timeout: 10))
        let start = app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Start with'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 20))
        sleep(10)
        keep("12-safari")
    }

    func testRankAndOpenAState() {
        let app = open(["-tab", "compare"])
        XCTAssertTrue(app.navigationBars["Every state"].waitForExistence(timeout: 20))
        app.buttons["Five years"].firstMatch.tap()
        keep("20-five-years")
        app.buttons.containing(NSPredicate(format: "label CONTAINS 'Arizona'")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Arizona LLC"].waitForExistence(timeout: 10))
        keep("21-arizona")
    }

    func testSaveACompany() {
        let app = open(["-tab", "deadlines"])
        XCTAssertTrue(app.staticTexts["Never miss a filing"].waitForExistence(timeout: 20))
        keep("30-empty")
        app.buttons["Add a company"].firstMatch.tap()
        let name = app.textFields["Company name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.tap()
        name.typeText("Test Harbor LLC")
        keep("31-editor")
        app.buttons["Save"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 8) { allow.tap() }
        XCTAssertTrue(app.staticTexts["Form 5472 with pro forma 1120"].waitForExistence(timeout: 10))
        keep("32-saved")
        app.staticTexts["Wyoming LLC"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Get its EIN, the US tax ID"].waitForExistence(timeout: 10))
        let step = app.buttons["Mark as done: Get its EIN, the US tax ID"]
        step.tap()
        XCTAssertTrue(step.isSelected)
        keep("33-company")
        app.buttons["I filed it"].tap()
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.switches["Track its state filing"].waitForExistence(timeout: 10))
        keep("34-edit")
        app.buttons["Cancel"].tap()
        // Saved companies are still there after the app is closed.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["Wyoming LLC"].waitForExistence(timeout: 20))
    }

    /// A language opens in its own words, with dates it can write: the four tabs, one after the other.
    private func walk(_ language: String, cost: String, about: String) {
        let app = open(["-AppleLanguages", "(\(language))", "-demoCompany", "-state", "WY"])
        XCTAssertTrue(app.navigationBars[cost].waitForExistence(timeout: 60), language)
        keep("40-\(language)-cost")
        let tabs = app.tabBars.buttons
        for (i, name) in ["compare", "deadlines", "about"].enumerated() {
            tabs.element(boundBy: i + 1).tap()
            sleep(2)
            keep("4\(i + 1)-\(language)-\(name)")
        }
        XCTAssertTrue(app.navigationBars[about].waitForExistence(timeout: 30), language)
    }
    func testGerman() { walk("de", cost: "LLC in Wyoming", about: "Info") }
    func testArabic() { walk("ar", cost: "\u{200F}LLC في ولاية Wyoming", about: "حول") }
    func testJapanese() { walk("ja", cost: "Wyoming LLC", about: "情報") }
    func testUrdu() { walk("ur", cost: "\u{200F}Wyoming LLC", about: "تعارف") }
}
