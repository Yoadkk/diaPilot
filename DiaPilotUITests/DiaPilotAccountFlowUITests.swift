import XCTest

final class DiaPilotAccountFlowUITests: XCTestCase {
    @MainActor
    func testSignedOutLaunchIsGatedWithoutProtectedContentFlash() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        try skipUnlessCloudAccountsAreConfigured(in: app)

        XCTAssertTrue(app.buttons["auth-continue-apple"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
        XCTAssertTrue(app.buttons["auth-continue-google"].exists)
    }

    @MainActor
    func testInvalidEmailAuthenticationNeverUnlocksProtectedContent() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-ui-test-prefill-authentication"
        ]
        app.launch()
        try skipUnlessCloudAccountsAreConfigured(in: app)

        XCTAssertTrue(app.buttons["auth-email-sign-in"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
        app.buttons["auth-email-sign-in"].tap()

        let email = app.textFields["account-email-field"]
        let password = app.secureTextFields["account-password-field"]
        XCTAssertTrue(email.waitForExistence(timeout: 5))
        XCTAssertEqual(email.value as? String, "pilot@example.com")
        XCTAssertTrue(password.exists)
        app.buttons["account-sign-in-button"].tap()

        XCTAssertTrue(app.alerts["Unable to sign in"].waitForExistence(timeout: 10))
        app.alerts.buttons["OK"].tap()
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
    }

    @MainActor
    func testSocialAuthenticationButtonsDoNotLocallyUnlockApplication() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        try skipUnlessCloudAccountsAreConfigured(in: app)

        XCTAssertTrue(app.buttons["auth-continue-google"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["auth-continue-apple"].exists)
        XCTAssertFalse(app.tabBars.buttons["Today"].exists)
    }

    @MainActor
    func testDarkModeAccessibilityTextAndPasswordRecoveryControls() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-ui-test-prefill-authentication",
            "-ui-test-dark-mode",
            "-AppleInterfaceStyle", "Dark",
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityExtraExtraExtraLarge"
        ]
        app.launch()
        try skipUnlessCloudAccountsAreConfigured(in: app)

        XCTAssertTrue(app.buttons["auth-email-sign-in"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["auth-email-sign-up"].exists)
        XCTAssertTrue(app.buttons["auth-continue-apple"].exists)
        XCTAssertTrue(app.buttons["auth-continue-google"].exists)
        attachScreenshot(named: "account-03-dark-accessibility", to: self)
        scrollToHittable(app.buttons["auth-email-sign-in"], in: app)
        app.buttons["auth-email-sign-in"].tap()

        XCTAssertTrue(app.textFields["account-email-field"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.secureTextFields["account-password-field"].exists)
        XCTAssertTrue(app.buttons["account-sign-in-button"].exists)
        let forgot = app.buttons["account-forgot-password-button"]
        scrollToHittable(forgot, in: app)
        forgot.tap()

        XCTAssertTrue(app.textFields["account-email-field"].waitForExistence(timeout: 5))
        let reset = app.buttons["account-send-reset-button"]
        scrollToHittable(reset, in: app)
        XCTAssertTrue(reset.isEnabled)
        attachScreenshot(named: "account-04-recovery-dark-accessibility", to: self)
    }

    @MainActor
    func testHebrewAuthenticationUsesLocalizedRTLNavigation() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-hebrew"]
        app.launch()
        try skipUnlessCloudAccountsAreConfigured(in: app)

        let emailSignIn = app.buttons["auth-email-sign-in"]
        XCTAssertTrue(emailSignIn.waitForExistence(timeout: 5))
        XCTAssertEqual(emailSignIn.label, "כניסה באמצעות דוא״ל")
        XCTAssertTrue(app.staticTexts["מעקב תרופות ברור, רגוע ותמיד בהישג יד."].exists)
        attachScreenshot(named: "account-05-hebrew-rtl", to: self)

        emailSignIn.tap()
        let navigationBar = app.navigationBars["כניסה"]
        XCTAssertTrue(navigationBar.waitForExistence(timeout: 5))
        XCTAssertTrue(navigationBar.buttons["ביטול"].exists)
        XCTAssertTrue(app.textFields["account-email-field"].exists)
        XCTAssertTrue(app.secureTextFields["account-password-field"].exists)
        attachScreenshot(named: "account-06-hebrew-sign-in-rtl", to: self)
    }

    /// The cloud sign-in screens exist only when the build carries a Supabase configuration.
    /// Without one the gate offers a private on-device profile instead.
    @MainActor
    private func skipUnlessCloudAccountsAreConfigured(in app: XCUIApplication) throws {
        let deviceOnly = app.buttons["auth-continue-on-device"]
        let cloudSignIn = app.buttons["auth-email-sign-in"]
        let tabBar = app.tabBars.firstMatch
        let deadline = Date.now.addingTimeInterval(5)
        while Date.now < deadline, !deviceOnly.exists, !cloudSignIn.exists, !tabBar.exists {
            RunLoop.current.run(until: Date.now.addingTimeInterval(0.2))
        }
        // A device-only profile from an earlier test run restores straight into the tabs.
        if deviceOnly.exists || (!cloudSignIn.exists && tabBar.exists) {
            throw XCTSkip("This build has no Supabase configuration; cloud sign-in is not offered.")
        }
    }

    @MainActor
    private func scrollToHittable(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 where !element.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }

    @MainActor
    private func attachScreenshot(named name: String, to testCase: XCTestCase) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        testCase.add(attachment)
    }
}
