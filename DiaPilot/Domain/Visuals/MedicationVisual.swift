import Foundation

enum MedicationVisualMappingStatus: String, Codable, CaseIterable, Sendable {
    case generated = "GENERATED"
    case reused = "REUSED"
    case held = "HELD"
    case deferredOral = "DEFERRED_ORAL"
    case unmapped = "UNMAPPED"
}

enum MedicationVisualCategory: String, Codable, CaseIterable, Sendable {
    case pen
    case injectable
    case inhaled
    case infusion
    case pump
    case oral
    case medication

    init(deliveryMethod: DeliveryMethod) {
        self = switch deliveryMethod {
        case .pen: .pen
        case .injection: .injectable
        case .inhaled: .inhaled
        case .pump: .pump
        case .oral: .oral
        case .other: .medication
        }
    }
}

enum MedicationVisualFallbackReason: Equatable, Sendable {
    case held
    case deferredOral
    case unmapped
    case missingBundledAsset
}

struct MedicationVisual: Equatable, Sendable {
    let presentationID: String?
    let status: MedicationVisualMappingStatus
    let assetName: String?
    let category: MedicationVisualCategory
    let fallbackReason: MedicationVisualFallbackReason?

    var usesApprovedAsset: Bool {
        assetName != nil && (status == .generated || status == .reused)
    }

    func replacingMissingAssetWithFallback() -> MedicationVisual {
        MedicationVisual(
            presentationID: presentationID,
            status: status,
            assetName: nil,
            category: category,
            fallbackReason: .missingBundledAsset
        )
    }
}
