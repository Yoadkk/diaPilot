import Foundation

struct MedicationVisualResolver: Sendable {
    private let visualsByPresentationID: [String: MedicationVisual]
    let approvedAssetNames: Set<String>
    let presentationIDs: Set<String>

    init(manifest: DeviceAssetManifest) throws {
        guard manifest.schemaVersion == "1.0" else {
            throw DeviceAssetManifestError.unsupportedSchemaVersion(manifest.schemaVersion)
        }

        var visuals: [String: MedicationVisual] = [:]
        var requestedFilenames: Set<String> = []
        var assetNames: Set<String> = []

        for mapping in manifest.presentationAssets {
            guard requestedFilenames.insert(mapping.requestedFilename).inserted else {
                throw DeviceAssetManifestError.duplicateRequestedFilename(mapping.requestedFilename)
            }
            guard visuals[mapping.presentationID] == nil else {
                throw DeviceAssetManifestError.duplicatePresentationID(mapping.presentationID)
            }
            guard let status = mapping.mappingStatus, status != .deferredOral, status != .unmapped else {
                throw DeviceAssetManifestError.unsupportedStatus(mapping.status)
            }

            let assetName: String?
            let fallbackReason: MedicationVisualFallbackReason?
            switch status {
            case .generated:
                guard let mappedName = mapping.assetName else {
                    throw DeviceAssetManifestError.invalidAssetReference(mapping.presentationID)
                }
                assetName = mappedName
                fallbackReason = nil
                assetNames.insert(mappedName)
            case .reused:
                guard
                    let mappedName = mapping.assetName,
                    mapping.canonicalAsset == mapping.assetFilename
                else {
                    throw DeviceAssetManifestError.invalidAssetReference(mapping.presentationID)
                }
                assetName = mappedName
                fallbackReason = nil
                assetNames.insert(mappedName)
            case .held:
                guard mapping.assetFilename == nil else {
                    throw DeviceAssetManifestError.invalidAssetReference(mapping.presentationID)
                }
                assetName = nil
                fallbackReason = .held
            case .deferredOral, .unmapped:
                throw DeviceAssetManifestError.unsupportedStatus(mapping.status)
            }

            visuals[mapping.presentationID] = MedicationVisual(
                presentationID: mapping.presentationID,
                status: status,
                assetName: assetName,
                category: mapping.visualCategory,
                fallbackReason: fallbackReason
            )
        }

        for record in manifest.catalogRecords where record.status == MedicationVisualMappingStatus.deferredOral.rawValue {
            let presentationID = Self.deferredOralPresentationID(catalogID: record.catalogID)
            guard visuals[presentationID] == nil else {
                throw DeviceAssetManifestError.duplicatePresentationID(presentationID)
            }
            visuals[presentationID] = MedicationVisual(
                presentationID: presentationID,
                status: .deferredOral,
                assetName: nil,
                category: .oral,
                fallbackReason: .deferredOral
            )
        }

        visualsByPresentationID = visuals
        approvedAssetNames = assetNames
        presentationIDs = Set(visuals.keys)
    }

    func visual(for presentation: CatalogMedicationPresentation) -> MedicationVisual {
        resolve(presentationID: presentation.presentationID, fallbackCategory: presentation.visualCategory)
    }

    func visual(for medication: Medication) -> MedicationVisual {
        resolve(
            presentationID: medication.presentationID,
            fallbackCategory: MedicationVisualCategory(deliveryMethod: medication.deliveryMethod)
        )
    }

    func resolve(
        presentationID: String?,
        fallbackCategory: MedicationVisualCategory = .medication
    ) -> MedicationVisual {
        guard let presentationID, let visual = visualsByPresentationID[presentationID] else {
            return MedicationVisual(
                presentationID: presentationID,
                status: .unmapped,
                assetName: nil,
                category: fallbackCategory,
                fallbackReason: .unmapped
            )
        }
        return visual
    }

    static func deferredOralPresentationID(catalogID: String) -> String {
        "\(catalogID)::deferred-oral"
    }
}
