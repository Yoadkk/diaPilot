import XCTest
import UIKit
@testable import DiaPilot

final class BrandingTests: XCTestCase {
    func testOfficialProductNameAndDisplayNamesUseApprovedCapitalization() throws {
        XCTAssertEqual(AppBrand.name, "diaPilot")
        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let appInfo = try propertyList(at: repository.appendingPathComponent("DiaPilot/Resources/Info.plist"))
        let widgetInfo = try propertyList(at: repository.appendingPathComponent("DiaPilotWidgets/Info.plist"))

        XCTAssertEqual(appInfo["CFBundleDisplayName"] as? String, "diaPilot")
        XCTAssertEqual(widgetInfo["CFBundleDisplayName"] as? String, "diaPilot Widgets")
    }

    func testBrandLogoResolvesAsAnOriginalImageAsset() {
        let image = UIImage(named: "diaPilot Icon")
        XCTAssertNotNil(image)
    }

    private func propertyList(at url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        return try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        )
    }
}
