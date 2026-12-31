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
        dismissUpdatePopupIfPresent()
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

    private func settle(_ seconds: TimeInterval = 1.0) {
        let exp = XCTestExpectation(description: "settle")
        _ = XCTWaiter.wait(for: [exp], timeout: seconds)
    }

    /// The update popup can appear over Home once the launch update check
    /// completes; while it is up it covers the tab bar and the content.
    /// Give the check a moment to finish, then dismiss the popup if present.
    private func dismissUpdatePopupIfPresent() {
        settle(2)
        let close = app.buttons["Close"]
        if close.exists {
            close.tap()
            settle()
        }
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

    /// Full marketing screenshot set from a fresh launch, in one flow:
    /// Welcome (before Continue), Home in the light theme, Settings and
    /// Home in the dark theme. Restores the Auto theme at the end so the
    /// other tests keep the default appearance.
    func testMarketingScreenshots() {
        continueAfterFailure = false
        app.launchArguments = [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "-homelab_has_completed_onboarding", "NO"
        ]
        app.launch()
        screenshot("Welcome")
        tap(app.buttons["Continue"])
        tap(app.buttons["No, skip for now"])
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 10))
        waitForSelection(app.tabBars.buttons["Home"])
        dismissUpdatePopupIfPresent()
        screenshot("HomeLight")

        dismissUpdatePopupIfPresent()
        selectTab("Settings")
        // Hide the "new version" banner so the capture shows the settings
        // themselves, not update noise.
        let dismissBanner = app.buttons["Dismiss"]
        if dismissBanner.waitForExistence(timeout: 3) {
            // The async update check can present the popup over the banner after leaving Home.
            dismissUpdatePopupIfPresent()
            dismissBanner.tap()
            settle()
        }
        // Scope to the theme segmented control: the app-icon picker below
        // also has a "Dark" button, so a plain buttons["Dark"] is ambiguous.
        let dark = app.segmentedControls.buttons["Dark"]
        if !dark.waitForExistence(timeout: 5) {
            app.swipeUp()
        }
        dismissUpdatePopupIfPresent()
        tap(dark)
        XCTAssertTrue(dark.wait(for: \.isSelected, toEqual: true, timeout: 10))
        settle()
        screenshot("SettingsDark")
        selectTab("Home")
        settle()
        screenshot("HomeDark")

        selectTab("Settings")
        let auto = app.segmentedControls.buttons["Auto"]
        if auto.waitForExistence(timeout: 5) {
            auto.tap()
        }
    }
}
