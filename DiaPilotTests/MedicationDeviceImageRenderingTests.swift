import SwiftUI
import XCTest
@testable import DiaPilot

@MainActor
final class MedicationDeviceImageRenderingTests: XCTestCase {
    func testRepresentativeVisualsRenderAtAllRequiredSizesInLightAndDarkAppearance() throws {
        let resolver = try MedicationVisualResolver(manifest: DeviceAssetManifest.bundled())
        let samples: [(String, MedicationVisualCategory)] = [
            ("MED-0095::novorapid_flexpen", .pen),
            ("MED-0007::garzulys_prefilled_pen", .pen),
            ("MED-0035::mounjaro_autoinjector_7_5mg", .pen),
            ("MED-0010::afrezza_inhaler", .inhaled),
            ("MED-0005::novolog_flexpen", .pen),
            ("MED-0035::mounjaro_kwikpen_10mg", .pen),
            ("MED-0044::deferred-oral", .oral)
        ]
        let sizes = [64, 96, 128, 192, 256]
        let appearances: [ColorScheme] = [.light, .dark]

        for (presentationID, category) in samples {
            let visual = resolver.resolve(
                presentationID: presentationID,
                fallbackCategory: category
            )
            for size in sizes {
                for appearance in appearances {
                    let renderer = ImageRenderer(
                        content: MedicationDeviceImage(visual: visual)
                            .frame(width: CGFloat(size), height: CGFloat(size))
                            .environment(\.colorScheme, appearance)
                    )
                    renderer.scale = 1
                    let image = try XCTUnwrap(
                        renderer.uiImage,
                        "Could not render \(presentationID) at \(size)px in \(appearance)"
                    )
                    XCTAssertEqual(image.size.width, CGFloat(size))
                    XCTAssertEqual(image.size.height, CGFloat(size))
                }
            }
        }
    }

    func testMissingCompiledImageUsesRenderableFallback() throws {
        let visual = MedicationVisual(
            presentationID: "MED-TEST::missing",
            status: .generated,
            assetName: "asset_that_does_not_exist",
            category: .injectable,
            fallbackReason: nil
        )
        let renderer = ImageRenderer(
            content: MedicationDeviceImage(visual: visual)
                .frame(width: 96, height: 96)
        )

        XCTAssertNotNil(renderer.uiImage)
    }

    func testHomeCardArtworkRendersProminentlyAcrossAspectTypesAndFallbacks() throws {
        let resolver = try MedicationVisualResolver(manifest: DeviceAssetManifest.bundled())
        let visuals = [
            resolver.resolve(presentationID: "MED-0017::lantus_solostar", fallbackCategory: .pen),
            resolver.resolve(presentationID: "MED-0035::mounjaro_autoinjector_7_5mg", fallbackCategory: .injectable),
            resolver.resolve(presentationID: "MED-0010::afrezza_inhaler", fallbackCategory: .inhaled),
            resolver.resolve(presentationID: "MED-0035::mounjaro_kwikpen_10mg", fallbackCategory: .pen),
            resolver.resolve(presentationID: "MED-0044::deferred-oral", fallbackCategory: .oral),
            resolver.resolve(presentationID: "legacy-record", fallbackCategory: .medication)
        ]

        for visual in visuals {
            for appearance in [ColorScheme.light, .dark] {
                let renderer = ImageRenderer(
                    content: MedicationDeviceImage(visual: visual, prominence: .homeCard)
                        .frame(width: 124, height: 94)
                        .environment(\.colorScheme, appearance)
                )
                renderer.scale = 1
                let image = try XCTUnwrap(renderer.uiImage)
                XCTAssertEqual(image.size, CGSize(width: 124, height: 94))
            }
        }
    }
}
