import Foundation

/// Canonical catalog data. Most fields are infrastructure and are intentionally not shown in V1 UI.
struct MedicationCatalogProduct: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let brandName: String
    let activeIngredients: String
    let drugClass: String
    let route: String
    let form: String
    let strength: String
    let usualCadence: String
    let timingPattern: String
    let availability: String
    let market: String
    let diabetesUse: String
    let sourceAuthority: String
    let sourceURL: String

    var presentation: CatalogMedicationPresentation {
        CatalogMedicationPresentation(
            id: id,
            catalogID: id,
            presentationID: id,
            name: brandName,
            ingredient: activeIngredients,
            presentation: form,
            strength: strength,
            availableDeliveryMethods: inferredDeliveryMethods,
            logUnit: inferredLogUnit,
            visualStatus: .unmapped,
            visualCategory: MedicationVisualCategory(deliveryMethod: inferredDeliveryMethods.first ?? .other)
        )
    }

    var searchableText: String {
        [brandName, activeIngredients, form, strength]
            .joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }

    var inferredDeliveryMethods: [DeliveryMethod] {
        let text = "\(route) \(form)".lowercased()
        var methods: [DeliveryMethod] = []
        if text.contains("pen") { methods.append(.pen) }
        if text.contains("oral") || text.contains("tablet") { methods.append(.oral) }
        if text.contains("inhal") { methods.append(.inhaled) }
        if text.contains("pump") { methods.append(.pump) }
        if text.contains("subcutaneous") || text.contains("inject") || text.contains("vial") {
            methods.append(.injection)
        }
        if methods.isEmpty { methods.append(.other) }
        return methods.reduce(into: []) { result, method in
            if !result.contains(method) { result.append(method) }
        }
    }

    var inferredLogUnit: DoseUnit {
        let allText = "\(brandName) \(activeIngredients) \(route) \(form) \(strength)".lowercased()
        if allText.contains("afrezza") || allText.contains("inhalation") { return .inhaledUnits }
        if allText.contains("insulin") {
            if allText.contains("lixisenatide") || allText.contains("liraglutide") {
                return .doseSteps
            }
            return .units
        }
        if allText.contains("oral solution") { return .milliliters }
        if allText.contains("tablet") { return .tablets }
        if allText.contains("mcg") || allText.contains("microgram") { return .micrograms }
        if allText.contains("mg") { return .milligrams }
        if allText.contains("ml") { return .milliliters }
        return .milligrams
    }
}

/// Small presentation model used by medication selection and setup UI.
struct CatalogMedicationPresentation: Identifiable, Equatable, Sendable {
    let id: String
    let catalogID: String
    let presentationID: String
    let name: String
    let ingredient: String
    let presentation: String
    let strength: String
    let availableDeliveryMethods: [DeliveryMethod]
    let logUnit: DoseUnit
    let visualStatus: MedicationVisualMappingStatus
    let visualCategory: MedicationVisualCategory
}
