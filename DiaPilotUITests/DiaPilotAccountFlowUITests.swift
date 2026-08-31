import XCTest

final class DiaPilotAccountFlowUITests: XCTestCase {
    @MainActor
    func testSignedOutLaunchIsGatedWithoutProtectedContentFlash() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-ui-test-authentication",
            "-reset-ui-test-auth-session",
            "-ui-test-auth-resolution-delay"
        ]
        app.launch()

        XCTAssertTrue(app.buttons["auth-continue-apple"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["Home"].exists)
        XCTAssertTrue(app.buttons["auth-continue-google"].exists)
    }

    @MainActor
    func testCreateRestoreEditSignOutAndSignInAccountFlow() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-ui-test-authentication",
            "-ui-test-prefill-authentication",
            "-ui-test-prefill-profile-edit",
            "-reset-ui-test-auth-session",
            "-reset-ui-test-store"
        ]
        app.launch()

        XCTAssertTrue(app.buttons["auth-email-sign-up"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["Home"].exists)
        app.buttons["auth-email-sign-up"].tap()

        let displayName = app.textFields["account-display-name-field"]
        let email = app.textFields["account-email-field"]
        let password = app.secureTextFields["account-password-field"]
        let confirmation = app.secureTextFields["account-confirm-password-field"]
        XCTAssertTrue(displayName.waitForExistence(timeout: 5))
        XCTAssertEqual(displayName.value as? String, "Pilot Person")
        XCTAssertEqual(email.value as? String, "pilot@example.com")
        XCTAssertTrue(password.exists)
        XCTAssertTrue(confirmation.exists)
        attachScreenshot(named: "account-01-create", to: self)
        app.buttons["account-create-account-button"].tap()

        openProfile(in: app)
        XCTAssertTrue(app.staticTexts["pilot@example.com"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["profile-edit-button"].exists)
        XCTAssertTrue(app.buttons["profile-sign-out-button"].exists)
        attachScreenshot(named: "account-02-profile", to: self)

        app.terminate()
        app.launchArguments = [
            "-ui-test-authentication",
            "-ui-test-prefill-authentication",
            "-ui-test-prefill-profile-edit"
        ]
        app.launch()
        openProfile(in: app)
        XCTAssertTrue(app.staticTexts["pilot@example.com"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Pilot Person"].exists)

        app.buttons["profile-edit-button"].tap()
        let profileName = app.textFields["profile-display-name-field"]
        XCTAssertTrue(profileName.waitForExistence(timeout: 5))
        XCTAssertEqual(profileName.value as? String, "Updated Pilot")
        app.buttons["profile-save-button"].tap()
        XCTAssertTrue(app.staticTexts["Updated Pilot"].waitForExistence(timeout: 5))

        app.buttons["profile-sign-out-button"].tap()
        let destructiveSignOut = app.sheets.buttons["Sign Out"]
        XCTAssertTrue(destructiveSignOut.waitForExistence(timeout: 5))
        XCTAssertTrue(app.sheets.staticTexts["Your medication and log history will remain on this device."].exists)
        destructiveSignOut.tap()
        XCTAssertTrue(app.buttons["auth-email-sign-in"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.tabBars.buttons["Home"].exists)

        app.buttons["auth-email-sign-in"].tap()
        let signInEmail = app.textFields["account-email-field"]
        let signInPassword = app.secureTextFields["account-password-field"]
        XCTAssertTrue(signInEmail.waitForExistence(timeout: 5))
        XCTAssertEqual(signInEmail.value as? String, "pilot@example.com")
        XCTAssertTrue(signInPassword.exists)
        app.buttons["account-sign-in-button"].tap()
        openProfile(in: app)
        XCTAssertTrue(app.staticTexts["pilot@example.com"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSuccessfulGoogleAuthenticationEntersApplication() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-authentication", "-reset-ui-test-auth-session"]
        app.launch()

        let google = app.buttons["auth-continue-google"]
        XCTAssertTrue(google.waitForExistence(timeout: 5))
        google.tap()

        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["authentication-gate"].exists)
    }

    @MainActor
    func testDarkModeAccessibilityTextAndPasswordRecoveryControls() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-ui-test-authentication",
            "-ui-test-prefill-authentication",
            "-reset-ui-test-auth-session",
            "-ui-test-dark-mode",
            "-AppleInterfaceStyle", "Dark",
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityExtraExtraExtraLarge"
        ]
        app.launch()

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
    private func openProfile(in app: XCUIApplication) {
        let profile = app.tabBars.buttons["Profile"]
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        profile.tap()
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
