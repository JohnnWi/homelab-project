import XCTest

@MainActor
final class HomelabUITests: XCTestCase {
    private let app = XCUIApplication()

    private func launchAndCompleteOnboarding() {
        continueAfterFailure = false
        app.launchArguments = [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            // Replay onboarding even when another test already completed it.
            "-homelab_has_completed_onboarding", "NO"
        ]
        app.launch()
        tap(app.buttons["Continue"])
        tap(app.buttons["No, skip for now"])
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        waitForSelection(app.tabBars.buttons["Home"])
    }

    private func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 10))
        element.tap()
    }

    private func waitForSelection(_ tab: XCUIElement) {
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        XCTAssertTrue(tab.wait(for: \.isSelected, toEqual: true, timeout: 10))
    }

    private func selectTab(_ label: String) {
        let tab = app.tabBars.buttons[label]
        tap(tab)
        waitForSelection(tab)
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testOnboardingLandsOnHomeWithScreenshot() {
        launchAndCompleteOnboarding()
        screenshot("Home")
    }

    func testTabNavigationScreenshots() {
        launchAndCompleteOnboarding()
        selectTab("Servarr")
        screenshot("Media")
        selectTab("Bookmarks")
        screenshot("Bookmarks")
        selectTab("Settings")
        screenshot("Settings")
    }

    func testSettingsOpensServiceManagement() {
        launchAndCompleteOnboarding()
        selectTab("Settings")
        tap(app.buttons["Configured Services"])
        XCTAssertTrue(app.navigationBars["Configured Services"].waitForExistence(timeout: 10))
        screenshot("Configured Services")
    }
}
