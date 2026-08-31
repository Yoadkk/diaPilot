import Foundation

struct MedicationInstanceOverview: Identifiable, Equatable, Sendable {
    var id: UUID { instance.id }
    let medication: Medication
    let instance: Pen
    let expirationPresentation: ExpirationPresentation
    let effectiveExpirationDate: Date?
    let logs: [DoseLog]
}
