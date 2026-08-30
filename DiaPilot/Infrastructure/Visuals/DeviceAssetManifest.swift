import Foundation

enum DeviceAssetManifestError: Error, Equatable {
    case resourceMissing
    case unreadableData
    case unsupportedSchemaVersion(String)
    case unsupportedStatus(String)
    case duplicatePresentationID(String)
    case duplicateRequestedFilename(String)
    case invalidAssetReference(String)
}

struct DeviceAssetManifest: Decodable, Sendable {
    let schemaVersion: String
    let generatedAt: String
    let phase1RecordCount: Int
    let deviceRecordCount: Int
    let oralRecordCount: Int
    let catalogRecords: [CatalogRecord]
    let presentationAssets: [PresentationAsset]

    struct CatalogRecord: Decodable, Sendable {
        let catalogID: String
        let medication: String
        let status: String

        enum CodingKeys: String, CodingKey {
            case catalogID = "catalog_id"
            case medication
            case status
        }
    }

    struct PresentationAsset: Decodable, Sendable {
        let catalogID: String
        let medication: String
        let presentation: String
        let manufacturer: String?
        let assetFilename: String?
        let requestedFilename: String
        let status: String
        let canonicalAsset: String?
        let deviceArchetype: String?

        var requestedAssetStem: String {
            URL(fileURLWithPath: requestedFilename).deletingPathExtension().lastPathComponent
        }

        var presentationID: String {
            Self.presentationID(catalogID: catalogID, requestedAssetStem: requestedAssetStem)
        }

        var assetName: String? {
            assetFilename.map { URL(fileURLWithPath: $0).deletingPathExtension().lastPathComponent }
        }

        var mappingStatus: MedicationVisualMappingStatus? {
            MedicationVisualMappingStatus(rawValue: status)
        }

        var visualCategory: MedicationVisualCategory {
            let descriptor = "\(requestedAssetStem) \(deviceArchetype ?? "")".lowercased()
            if descriptor.contains("afrezza") || descriptor.contains("inhaler") {
                return .inhaled
            }
            if descriptor.contains("pumpcart") || descriptor.contains("pump") {
                return .pump
            }
            if descriptor.contains("infusion") || descriptor.contains("bag") {
                return .infusion
            }
            if descriptor.contains("vial") || descriptor.contains("cartridge") {
                return .injectable
            }
            if descriptor.contains("pen") || descriptor.contains("injector") || descriptor.contains("flextouch") {
                return .pen
            }
            return .medication
        }

        var displayName: String {
            var stem = requestedAssetStem
            let medicationStem = medication
                .lowercased()
                .replacingOccurrences(of: "[^a-z0-9]+", with: "_", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
            if stem.hasPrefix("\(medicationStem)_") {
                stem.removeFirst(medicationStem.count + 1)
            }

            stem = stem
                .replacingOccurrences(
                    of: "_([0-9]+)_([0-9]+)(mg|mcg)(?=_|$)",
                    with: "_$1.$2_$3",
                    options: .regularExpression
                )
                .replacingOccurrences(
                    of: "_([0-9]+)(mg|mcg)(?=_|$)",
                    with: "_$1_$2",
                    options: .regularExpression
                )

            let productTerms: [String: String] = [
                "flexpen": "FlexPen",
                "flextouch": "FlexTouch",
                "innolet": "InnoLet",
                "kwikpen": "KwikPen",
                "penfill": "PenFill",
                "pumpcart": "PumpCart",
                "solostar": "SoloStar"
            ]

            return stem
                .replacingOccurrences(of: "_", with: " ")
                .split(separator: " ")
                .map { token in
                    let value = String(token)
                    if let productTerm = productTerms[value] { return productTerm }
                    if value.hasPrefix("u"), value.dropFirst().allSatisfy(\.isNumber) {
                        return "U-\(value.dropFirst())"
                    }
                    if value == "mg" || value == "mcg" { return value }
                    return value.prefix(1).uppercased() + value.dropFirst()
                }
                .joined(separator: " ")
        }

        static func presentationID(catalogID: String, requestedAssetStem: String) -> String {
            "\(catalogID)::\(requestedAssetStem)"
        }

        enum CodingKeys: String, CodingKey {
            case catalogID = "catalog_id"
            case medication
            case presentation
            case manufacturer
            case assetFilename = "asset_filename"
            case requestedFilename = "requested_filename"
            case status
            case canonicalAsset = "canonical_asset"
            case deviceArchetype = "device_archetype"
        }
    }

    static func bundled(bundle: Bundle = .main) throws -> DeviceAssetManifest {
        guard let url = bundle.url(forResource: "device_asset_manifest", withExtension: "json") else {
            throw DeviceAssetManifestError.resourceMissing
        }
        do {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(DeviceAssetManifest.self, from: data)
        } catch {
            throw DeviceAssetManifestError.unreadableData
        }
    }

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case generatedAt = "generated_at"
        case phase1RecordCount = "phase1_record_count"
        case deviceRecordCount = "device_record_count"
        case oralRecordCount = "oral_record_count"
        case catalogRecords = "catalog_records"
        case presentationAssets = "presentation_assets"
    }
}
