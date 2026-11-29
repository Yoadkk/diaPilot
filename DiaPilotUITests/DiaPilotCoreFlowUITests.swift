import XCTest

final class DiaPilotCoreFlowUITests: XCTestCase {
    @MainActor
    func testQuickAddSheetDismissesAndContinuesToMedicationWorkflow() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-reset-ui-test-store"]
        app.launch()
        try requireAuthenticatedSession(in: app)

        let quickAdd = app.buttons["home-quick-add"]
        XCTAssertTrue(quickAdd.waitForExistence(timeout: 5))
        quickAdd.tap()
        XCTAssertTrue(app.otherElements["quick-add-sheet"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["quick-add-medication"].exists)
        XCTAssertFalse(app.buttons["quick-add-log"].isEnabled)
        app.buttons["quick-add-done"].tap()
        XCTAssertTrue(app.otherElements["quick-add-sheet"].waitForNonExistence(timeout: 5))

        quickAdd.tap()
        app.buttons["quick-add-medication"].tap()
        XCTAssertTrue(
            app.searchFields["Brand, ingredient, or presentation"].waitForExistence(timeout: 5)
        )
    }

    @MainActor
    func testCompleteMedicationInstanceReplacementAndHistoryFlow() throws {
        try runCompleteFlow(appearance: .light)
    }

    @MainActor
    func testDarkAppearanceMedicationInstanceReplacementAndHistoryFlow() throws {
        try runCompleteFlow(appearance: .dark)
    }

    @MainActor
    private func runCompleteFlow(appearance: InterfaceAppearance) throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-reset-ui-test-store"] + appearance.launchArguments
        app.launch()
        try requireAuthenticatedSession(in: app)
        XCTAssertTrue(app.buttons["empty-add-medication"].waitForExistence(timeout: 5))
        attachScreenshot(named: "01-empty-home")
        app.buttons["empty-add-medication"].tap()

        let search = app.searchFields["Brand, ingredient, or presentation"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Lantus")
        let lantus = app.buttons["catalog-product-MED-0017"]
        XCTAssertTrue(lantus.waitForExistence(timeout: 5))
        attachScreenshot(named: "02-medication-selection")
        lantus.tap()

        let lifetime = app.textFields["setup-lifetime-days"]
        XCTAssertTrue(lifetime.waitForExistence(timeout: 5))
        let quantity = app.textFields["setup-starting-quantity"]
        scrollToComfortablyVisible(quantity, in: app)
        quantity.tap()
        quantity.typeText("10")
        scrollToComfortablyVisible(lifetime, in: app)
        lifetime.tap()
        lifetime.typeText("28")
        attachScreenshot(named: "03-medication-setup")
        app.buttons["setup-add"].tap()

        XCTAssertTrue(app.staticTexts["Lantus"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "28 days left", in: app).waitForExistence(timeout: 5))
        attachScreenshot(named: "04-active-home")
        app.buttons["home-quick-add"].tap()
        XCTAssertTrue(app.otherElements["quick-add-sheet"].waitForExistence(timeout: 5))
        app.buttons["quick-add-log"].tap()

        let logAmount = app.textFields["log-amount"]
        XCTAssertTrue(logAmount.waitForExistence(timeout: 5))
        XCTAssertEqual(logAmount.value as? String, "1")
        attachScreenshot(named: "04a-add-log-sheet")
        app.buttons["log-save"].tap()

        XCTAssertTrue(element(containing: "1 unit", in: app).waitForExistence(timeout: 5))
        app.staticTexts["Lantus"].firstMatch.tap()
        XCTAssertTrue(element(containing: "9 units", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["delete-archived-pen"].exists)
        attachScreenshot(named: "05-medication-detail")
        app.buttons["finish-medication"].tap()
        app.sheets.buttons["Finish Medication"].tap()

        XCTAssertTrue(app.buttons["start-replacement"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Finished"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["delete-archived-pen"].exists)
        app.swipeDown()
        attachScreenshot(named: "06-finished-state")
        app.buttons["start-replacement"].tap()
        XCTAssertTrue(app.buttons["replacement-start"].waitForExistence(timeout: 5))
        attachScreenshot(named: "07-replacement-flow")
        app.buttons["replacement-start"].tap()
        XCTAssertTrue(app.buttons["detail-log-use"].waitForExistence(timeout: 5))

        app.tabBars.buttons["History"].tap()
        attachScreenshot(named: "08-log-timeline")
        app.buttons["previous-medications"].tap()
        let historicalInstance = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'history-instance-'"))
            .element(boundBy: 1)
        XCTAssertTrue(historicalInstance.waitForExistence(timeout: 5))
        attachScreenshot(named: "09-previous-instance")
        historicalInstance.tap()
        XCTAssertTrue(element(containing: "1 unit", in: app).waitForExistence(timeout: 5))
        let deleteArchivedPen = app.buttons["delete-archived-pen"]
        XCTAssertTrue(deleteArchivedPen.waitForExistence(timeout: 5))
        deleteArchivedPen.tap()
        XCTAssertTrue(app.sheets.buttons["Cancel"].waitForExistence(timeout: 5))
        app.sheets.buttons["Cancel"].tap()
        XCTAssertTrue(deleteArchivedPen.exists)
        deleteArchivedPen.tap()
        XCTAssertTrue(app.sheets.buttons["Delete"].waitForExistence(timeout: 5))
        app.sheets.buttons["Delete"].tap()
        XCTAssertTrue(deleteArchivedPen.waitForNonExistence(timeout: 5))

        app.terminate()
        app.launchArguments = appearance.launchArguments
        app.launch()
        XCTAssertTrue(app.staticTexts["Lantus"].waitForExistence(timeout: 5))
        app.tabBars.buttons["History"].tap()
        XCTAssertTrue(element(containing: "1 unit", in: app).waitForExistence(timeout: 5))
        app.buttons["previous-medications"].tap()
        XCTAssertTrue(app.staticTexts["No previous medications"].waitForExistence(timeout: 5))
        XCTAssertFalse(
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH 'history-instance-'"))
                .firstMatch
                .exists
        )

        app.terminate()
        app.launchArguments = [appearance.validationLaunchArgument]
        app.launch()
        let fallback = app.staticTexts["Oral deferred"]
        for _ in 0..<5 where !fallback.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(fallback.waitForExistence(timeout: 5))
        attachScreenshot(named: "10-fallback-visuals")
    }

    @MainActor
    private func element(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", text))
            .firstMatch
    }

    @MainActor
    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func requireAuthenticatedSession(in app: XCUIApplication) throws {
        // Builds without a Supabase configuration offer a private on-device profile.
        let continueOnDevice = app.buttons["auth-continue-on-device"]
        if continueOnDevice.waitForExistence(timeout: 5) {
            continueOnDevice.tap()
            return
        }
        if app.buttons["auth-email-sign-in"].exists {
            throw XCTSkip(
                "Protected product UI tests require a real Supabase session; no mock authentication bypass is available."
            )
        }
    }

    @MainActor
    private func scrollToHittable(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<5 where !element.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
    }

    @MainActor
    private func scrollToComfortablyVisible(_ element: XCUIElement, in app: XCUIApplication) {
        let safeBottom = app.frame.maxY - 96
        for _ in 0..<5 where !element.isHittable || element.frame.maxY > safeBottom {
            app.swipeUp()
        }
        XCTAssertTrue(element.isHittable)
        XCTAssertLessThanOrEqual(element.frame.maxY, safeBottom)
    }

}

private enum InterfaceAppearance {
    case light
    case dark

    var launchArguments: [String] {
        return switch self {
        case .light: []
        case .dark: ["-ui-test-dark-mode", "-AppleInterfaceStyle", "Dark"]
        }
    }

    var validationLaunchArgument: String {
        switch self {
        case .light: "-device-visual-validation"
        case .dark: "-device-visual-validation-dark"
        }
    }
}
