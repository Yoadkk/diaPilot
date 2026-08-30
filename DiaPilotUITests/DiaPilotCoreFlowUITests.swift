import XCTest

final class DiaPilotCoreFlowUITests: XCTestCase {
    @MainActor
    func testAddLogFinishHistoryAndRelaunchPersistence() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-reset-ui-test-store"]
        app.launch()
        XCTAssertTrue(app.buttons["home-add-medication"].waitForExistence(timeout: 5))
        app.buttons["home-add-medication"].tap()

        let search = app.searchFields["Brand, ingredient, or presentation"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("Lantus")
        let lantus = app.buttons["catalog-product-MED-0017"]
        XCTAssertTrue(lantus.waitForExistence(timeout: 5))
        lantus.tap()

        let lifetime = app.textFields["setup-lifetime-days"]
        XCTAssertTrue(lifetime.waitForExistence(timeout: 5))
        lifetime.tap()
        lifetime.typeText("28")
        let quantity = app.textFields["setup-starting-quantity"]
        quantity.tap()
        quantity.typeText("10")
        app.buttons["setup-add"].tap()

        XCTAssertTrue(app.staticTexts["Lantus"].waitForExistence(timeout: 5))
        XCTAssertTrue(element(containing: "28 days left", in: app).waitForExistence(timeout: 5))
        attachScreenshot(named: "01-active-home")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'log-use-button-'" )).firstMatch.tap()

        let logAmount = app.textFields["log-amount"]
        XCTAssertTrue(logAmount.waitForExistence(timeout: 5))
        XCTAssertEqual(logAmount.value as? String, "1")
        app.buttons["log-save"].tap()

        XCTAssertTrue(element(containing: "1 unit", in: app).waitForExistence(timeout: 5))
        app.staticTexts["Lantus"].firstMatch.tap()
        XCTAssertTrue(element(containing: "9 units", in: app).waitForExistence(timeout: 5))
        attachScreenshot(named: "02-medication-detail")
        app.buttons["finish-medication"].tap()
        app.sheets.buttons["Finish Medication"].tap()

        app.tabBars.buttons["Log"].tap()
        attachScreenshot(named: "03-log-timeline")
        app.buttons["previous-medications"].tap()
        XCTAssertTrue(app.staticTexts["Lantus"].waitForExistence(timeout: 5))
        app.staticTexts["Lantus"].tap()
        XCTAssertTrue(element(containing: "1 unit", in: app).waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = []
        app.launch()
        app.tabBars.buttons["Log"].tap()
        app.buttons["previous-medications"].tap()
        XCTAssertTrue(app.staticTexts["Lantus"].waitForExistence(timeout: 5))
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

}
