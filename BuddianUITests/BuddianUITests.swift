import XCTest

final class BuddianUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "Final Screenshot"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launchApp(arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private var seededArguments: [String] {
        [
            "-UITestReset",
            "-UITestToken", "uitest-fake-token-123456",
            "-UITestUID", "12345",
            "-UITestEmail", "uitest@buddian.test",
        ]
    }

    private func waitForLoginScreen(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(app.staticTexts["Buddian"].waitForExistence(timeout: 20), file: file, line: line)
        XCTAssertTrue(app.staticTexts["Your private AI companion"].exists, file: file, line: line)
    }

    // MARK: - Auth flow

    func testLoginScreenShowsWhenLoggedOut() {
        let app = launchApp(arguments: ["-UITestReset"])
        waitForLoginScreen(app)
        XCTAssertTrue(app.buttons["Sign in with Google"].exists)
        XCTAssertTrue(app.staticTexts["Your Apple ID or Google account is used to create your account securely."].exists)
        XCTAssertFalse(app.tabBars.firstMatch.exists)
    }

    func testSeededSessionShowsMainTabs() {
        let app = launchApp(arguments: seededArguments)
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 20))
        for tab in ["Feed", "Create", "Assets", "Studio", "Profile"] {
            XCTAssertTrue(app.tabBars.buttons[tab].exists, "missing tab \(tab)")
        }
    }

    func testLogoutReturnsToLoginAndPersists() {
        let app = launchApp(arguments: seededArguments)
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 20))
        app.tabBars.buttons["Profile"].tap()
        let emailLabel = NSPredicate(format: "label CONTAINS %@", "uitest@buddian.test")
        XCTAssertTrue(app.staticTexts.matching(emailLabel).firstMatch.waitForExistence(timeout: 20))
        app.swipeUp()
        XCTAssertTrue(app.buttons["Log Out"].waitForExistence(timeout: 20))
        app.buttons["Log Out"].tap()
        waitForLoginScreen(app)

        let relaunched = launchApp()
        waitForLoginScreen(relaunched)
    }

    // MARK: - Tabs

    func testFeedShowsSearchField() {
        let app = launchApp(arguments: seededArguments)
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.searchFields["Search videos..."].waitForExistence(timeout: 20))
    }

    func testCreateShowsFormWithFreeVideoAvailable() {
        let app = launchApp(arguments: seededArguments)
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 20))
        app.tabBars.buttons["Create"].tap()
        XCTAssertTrue(app.buttons["Standard"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Long-form"].exists)
    }

    func testStudioShowsEmptyStateForFreshUser() {
        let app = launchApp(arguments: seededArguments)
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 20))
        app.tabBars.buttons["Studio"].tap()
        XCTAssertTrue(app.staticTexts["No videos yet"].waitForExistence(timeout: 20))
    }

    func testAssetsOpensWithSearchField() {
        let app = launchApp(arguments: seededArguments)
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 20))
        app.tabBars.buttons["Assets"].tap()
        XCTAssertTrue(app.searchFields["Search assets..."].waitForExistence(timeout: 20))
    }

    func testProfileTabsShowAccountAndPurchases() {
        let app = launchApp(arguments: seededArguments)
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 20))
        app.tabBars.buttons["Profile"].tap()

        let accountSegment = app.segmentedControls.buttons["Account"]
        let purchasesSegment = app.segmentedControls.buttons["Plan & Credits"]
        XCTAssertTrue(accountSegment.waitForExistence(timeout: 20))
        XCTAssertTrue(purchasesSegment.exists)

        purchasesSegment.tap()
        XCTAssertTrue(app.buttons["Restore Purchases"].waitForExistence(timeout: 20))

        accountSegment.tap()
        let emailLabel = NSPredicate(format: "label CONTAINS %@", "uitest@buddian.test")
        XCTAssertTrue(app.staticTexts.matching(emailLabel).firstMatch.waitForExistence(timeout: 20))
        app.swipeUp()
        XCTAssertTrue(app.buttons["Log Out"].waitForExistence(timeout: 20))
    }
}
