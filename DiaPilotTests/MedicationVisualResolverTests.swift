import XCTest
import UIKit
@testable import DiaPilot

final class MedicationVisualResolverTests: XCTestCase {
    func testManifestAndBundledAssetIntegrity() throws {
        let manifest = try DeviceAssetManifest.bundled()
        let resolver = try MedicationVisualResolver(manifest: manifest)

        XCTAssertEqual(manifest.schemaVersion, "1.0")
        XCTAssertEqual(manifest.phase1RecordCount, 119)
        XCTAssertEqual(manifest.deviceRecordCount, 52)
        XCTAssertEqual(manifest.oralRecordCount, 67)
        XCTAssertEqual(manifest.presentationAssets.count, 128)
        XCTAssertEqual(manifest.presentationAssets.filter { $0.status == "GENERATED" }.count, 100)
        XCTAssertEqual(manifest.presentationAssets.filter { $0.status == "REUSED" }.count, 13)
        XCTAssertEqual(manifest.presentationAssets.filter { $0.status == "HELD" }.count, 15)
        XCTAssertEqual(resolver.approvedAssetNames.count, 102)

        for assetName in resolver.approvedAssetNames {
            XCTAssertNotNil(UIImage(named: assetName), "Missing compiled asset: \(assetName)")
        }
    }

    func testEveryGeneratedMappingResolvesToItsApprovedAsset() throws {
        let manifest = try DeviceAssetManifest.bundled()
        let resolver = try MedicationVisualResolver(manifest: manifest)

        for mapping in manifest.presentationAssets where mapping.status == "GENERATED" {
            let visual = resolver.resolve(presentationID: mapping.presentationID)
            XCTAssertEqual(visual.status, .generated)
            XCTAssertEqual(visual.assetName, mapping.assetName)
            XCTAssertNil(visual.fallbackReason)
            XCTAssertTrue(visual.usesApprovedAsset)
        }
    }

    func testEveryReusedMappingResolvesToItsCanonicalAsset() throws {
        let manifest = try DeviceAssetManifest.bundled()
        let resolver = try MedicationVisualResolver(manifest: manifest)

        for mapping in manifest.presentationAssets where mapping.status == "REUSED" {
            let visual = resolver.resolve(presentationID: mapping.presentationID)
            XCTAssertEqual(mapping.assetFilename, mapping.canonicalAsset)
            XCTAssertEqual(visual.status, .reused)
            XCTAssertEqual(visual.assetName, mapping.assetName)
            XCTAssertTrue(visual.usesApprovedAsset)
        }
    }

    func testEveryHeldMappingUsesSafeFallback() throws {
        let manifest = try DeviceAssetManifest.bundled()
        let resolver = try MedicationVisualResolver(manifest: manifest)

        for mapping in manifest.presentationAssets where mapping.status == "HELD" {
            let visual = resolver.resolve(presentationID: mapping.presentationID)
            XCTAssertEqual(visual.status, .held)
            XCTAssertNil(visual.assetName)
            XCTAssertEqual(visual.fallbackReason, .held)
            XCTAssertFalse(visual.usesApprovedAsset)
        }
    }

    func testEveryDeferredOralProductUsesOralFallback() throws {
        let manifest = try DeviceAssetManifest.bundled()
        let resolver = try MedicationVisualResolver(manifest: manifest)
        let oralRecords = manifest.catalogRecords.filter { $0.status == "DEFERRED_ORAL" }

        XCTAssertEqual(oralRecords.count, 67)
        for record in oralRecords {
            let visual = resolver.resolve(
                presentationID: MedicationVisualResolver.deferredOralPresentationID(catalogID: record.catalogID)
            )
            XCTAssertEqual(visual.status, .deferredOral)
            XCTAssertEqual(visual.category, .oral)
            XCTAssertNil(visual.assetName)
            XCTAssertEqual(visual.fallbackReason, .deferredOral)
        }
    }

    func testUnknownMedicationUsesCategoryFallbackWithoutCrashing() throws {
        let resolver = try MedicationVisualResolver(manifest: DeviceAssetManifest.bundled())
        let visual = resolver.resolve(
            presentationID: "MED-UNKNOWN::not-real",
            fallbackCategory: .inhaled
        )

        XCTAssertEqual(visual.status, .unmapped)
        XCTAssertEqual(visual.category, .inhaled)
        XCTAssertNil(visual.assetName)
        XCTAssertEqual(visual.fallbackReason, .unmapped)
    }

    func testResolutionUsesPresentationIdentityNotDisplayName() throws {
        let resolver = try MedicationVisualResolver(manifest: DeviceAssetManifest.bundled())
        let presentationID = "MED-0095::novorapid_flexpen"
        let first = makeMedication(name: "NovoRapid", presentationID: presentationID)
        let localized = makeMedication(name: "Any localized or edited name", presentationID: presentationID)

        XCTAssertEqual(resolver.visual(for: first), resolver.visual(for: localized))
        XCTAssertEqual(resolver.visual(for: first).assetName, "novorapid_flexpen")
    }

    func testPresentationIdentifiersAreUniqueAndCatalogCoverageIsComplete() throws {
        let manifest = try DeviceAssetManifest.bundled()
        let catalog = try MedicationCatalog.bundled()
        let ids = catalog.allPresentations.map(\.presentationID)

        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertEqual(catalog.products.count, 119)
        XCTAssertEqual(catalog.allPresentations.count, 195)
        XCTAssertEqual(catalog.allPresentations.filter { $0.visualStatus == .deferredOral }.count, 67)
        XCTAssertEqual(catalog.allPresentations.filter { $0.visualStatus != .deferredOral }.count, 128)
        XCTAssertEqual(Set(catalog.products.map(\.id)), Set(manifest.catalogRecords.map(\.catalogID)))
        XCTAssertEqual(Set(catalog.allPresentations.map(\.catalogID)), Set(catalog.products.map(\.id)))
    }

    func testPresentationDisplayTextIsHumanReadableButNotPartOfIdentity() throws {
        let catalog = try MedicationCatalog.bundled()
        let mounjaro = try XCTUnwrap(
            catalog.allPresentations.first {
                $0.presentationID == "MED-0035::mounjaro_autoinjector_7_5mg"
            }
        )

        XCTAssertEqual(mounjaro.presentation, "Autoinjector 7.5 mg")
        XCTAssertEqual(mounjaro.presentationID, "MED-0035::mounjaro_autoinjector_7_5mg")
    }

    func testPresentationIdentitySurvivesLocalPersistenceMapping() throws {
        let medication = makeMedication(
            name: "NovoRapid",
            presentationID: "MED-0095::novorapid_flexpen"
        )
        let record = MedicationRecord(medication: medication)
        let restored = try LocalModelMapper.medication(from: record)

        XCTAssertEqual(restored.catalogID, "MED-0095")
        XCTAssertEqual(restored.presentationID, medication.presentationID)
        XCTAssertEqual(restored.presentationName, medication.presentationName)
    }

    private func makeMedication(name: String, presentationID: String) -> Medication {
        Medication(
            id: UUID(),
            ownerID: UUID(),
            name: name,
            usageType: .other,
            deliveryMethod: .pen,
            defaultDose: 1,
            doseUnit: .units,
            schedule: nil,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            catalogID: "MED-0095",
            presentationID: presentationID,
            presentationName: "FlexPen",
            strength: "U-100"
        )
    }
}
