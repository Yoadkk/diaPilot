import XCTest
@testable import DiaPilot

final class MedicationCatalogTests: XCTestCase {
    func testBundledCatalogLoadsAllAnalyzedProducts() throws {
        let catalog = try MedicationCatalog.bundled()
        XCTAssertEqual(catalog.products.count, 119)
    }

    func testSearchMatchesBrandIngredientAndPresentation() throws {
        let catalog = try MedicationCatalog.bundled()
        XCTAssertTrue(catalog.search("Lantus").contains { $0.name == "Lantus" })
        XCTAssertTrue(catalog.search("insulin glargine").contains { $0.name == "Lantus" })
        XCTAssertTrue(catalog.search("SoloStar U 100").contains { $0.name == "Lantus" })
    }

    func testCatalogPresentationUsesMedicationRelevantUnits() throws {
        let catalog = try MedicationCatalog.bundled()
        XCTAssertEqual(catalog.search("Lantus").first { $0.name == "Lantus" }?.logUnit, .units)
        XCTAssertEqual(catalog.search("Metformin immediate").first?.logUnit, .tablets)
        XCTAssertEqual(catalog.search("Afrezza").first?.logUnit, .inhaledUnits)
    }
}
