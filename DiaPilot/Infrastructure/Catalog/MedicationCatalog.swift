import Foundation

enum MedicationCatalogError: Error, Equatable {
    case resourceMissing
    case unreadableData
    case duplicateProductID(String)
    case manifestCatalogMismatch
    case presentationCoverageMismatch
}

struct MedicationCatalog: Sendable {
    let products: [MedicationCatalogProduct]
    let allPresentations: [CatalogMedicationPresentation]
    let visualResolver: MedicationVisualResolver

    init(products: [MedicationCatalogProduct], manifest: DeviceAssetManifest) throws {
        let productIDs = products.map(\.id)
        guard Set(productIDs).count == productIDs.count else {
            let duplicate = Dictionary(grouping: productIDs, by: { $0 })
                .first(where: { $0.value.count > 1 })?.key ?? "unknown"
            throw MedicationCatalogError.duplicateProductID(duplicate)
        }

        let manifestCatalogIDs = manifest.catalogRecords.map(\.catalogID)
        guard
            Set(manifestCatalogIDs).count == manifestCatalogIDs.count,
            Set(productIDs) == Set(manifestCatalogIDs)
        else {
            throw MedicationCatalogError.manifestCatalogMismatch
        }

        let resolver = try MedicationVisualResolver(manifest: manifest)
        let mappingsByCatalogID = Dictionary(grouping: manifest.presentationAssets, by: \.catalogID)
        let oralCatalogIDs = Set(
            manifest.catalogRecords
                .filter { $0.status == MedicationVisualMappingStatus.deferredOral.rawValue }
                .map(\.catalogID)
        )

        var presentations: [CatalogMedicationPresentation] = []
        for product in products {
            if let mappings = mappingsByCatalogID[product.id], !mappings.isEmpty {
                presentations.append(contentsOf: mappings.map { mapping in
                    CatalogMedicationPresentation(
                        id: mapping.presentationID,
                        catalogID: product.id,
                        presentationID: mapping.presentationID,
                        name: product.brandName,
                        ingredient: product.activeIngredients,
                        presentation: mapping.displayName,
                        strength: product.strength,
                        availableDeliveryMethods: Self.deliveryMethods(
                            category: mapping.visualCategory,
                            product: product
                        ),
                        logUnit: product.inferredLogUnit,
                        visualStatus: mapping.mappingStatus ?? .unmapped,
                        visualCategory: mapping.visualCategory
                    )
                })
            } else if oralCatalogIDs.contains(product.id) {
                let presentationID = MedicationVisualResolver.deferredOralPresentationID(catalogID: product.id)
                presentations.append(
                    CatalogMedicationPresentation(
                        id: presentationID,
                        catalogID: product.id,
                        presentationID: presentationID,
                        name: product.brandName,
                        ingredient: product.activeIngredients,
                        presentation: product.form,
                        strength: product.strength,
                        availableDeliveryMethods: [.oral],
                        logUnit: product.inferredLogUnit,
                        visualStatus: .deferredOral,
                        visualCategory: .oral
                    )
                )
            } else {
                throw MedicationCatalogError.presentationCoverageMismatch
            }
        }

        guard Set(presentations.map(\.presentationID)) == resolver.presentationIDs else {
            throw MedicationCatalogError.presentationCoverageMismatch
        }

        self.products = products
        allPresentations = presentations.sorted(by: Self.sortPresentations)
        visualResolver = resolver
    }

    static func bundled(bundle: Bundle = .main) throws -> MedicationCatalog {
        guard let url = bundle.url(forResource: "medication_catalog", withExtension: "json") else {
            throw MedicationCatalogError.resourceMissing
        }
        do {
            let data = try Data(contentsOf: url)
            let products = try JSONDecoder().decode([MedicationCatalogProduct].self, from: data)
            let manifest = try DeviceAssetManifest.bundled(bundle: bundle)
            return try MedicationCatalog(products: products, manifest: manifest)
        } catch let error as MedicationCatalogError {
            throw error
        } catch let error as DeviceAssetManifestError {
            throw error
        } catch {
            throw MedicationCatalogError.unreadableData
        }
    }

    func search(_ query: String) -> [CatalogMedicationPresentation] {
        let terms = Self.normalize(query).split(separator: " ").map(String.init)
        guard !terms.isEmpty else { return allPresentations }

        return allPresentations.filter { presentation in
            let searchable = Self.normalize(
                [
                    presentation.name,
                    presentation.ingredient,
                    presentation.presentation,
                    presentation.strength
                ].joined(separator: " ")
            )
            return terms.allSatisfy(searchable.contains)
        }
    }

    private static func deliveryMethods(
        category: MedicationVisualCategory,
        product: MedicationCatalogProduct
    ) -> [DeliveryMethod] {
        switch category {
        case .pen: [.pen]
        case .injectable, .infusion: [.injection]
        case .inhaled: [.inhaled]
        case .pump: [.pump]
        case .oral: [.oral]
        case .medication: product.inferredDeliveryMethods
        }
    }

    private static func sortPresentations(
        lhs: CatalogMedicationPresentation,
        rhs: CatalogMedicationPresentation
    ) -> Bool {
        let nameOrder = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
        if nameOrder != .orderedSame { return nameOrder == .orderedAscending }
        return lhs.presentation.localizedCaseInsensitiveCompare(rhs.presentation) == .orderedAscending
    }

    private static func normalize(_ value: String) -> String {
        value
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
