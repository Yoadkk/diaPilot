import Foundation

/// A physical medication instance. The legacy type name is retained for source and
/// SwiftData compatibility; V1 uses it for pens, injectable packages, and inhaled devices.
struct Pen: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let ownerID: UUID
    let medicationID: UUID
    let medicationName: String
    var openedAt: Date
    var printedExpirationDate: Date?
    var afterOpeningLifetimeDays: Int?
    var defaultDose: Double
    var doseUnit: DoseUnit
    var schedule: MedicationSchedule?
    var usageType: MedicationUsageType
    var lifecycleState: PenLifecycleState
    var endedAt: Date?
    var archivedAt: Date?
    let createdAt: Date
    var updatedAt: Date
    /// Optional user-entered quantity. Nil means this product is not quantity-tracked.
    var initialQuantity: Double? = nil
    var remainingQuantity: Double? = nil
    /// Immutable catalog/presentation snapshots keep historical instances readable.
    var catalogID: String? = nil
    var presentationID: String? = nil
    var presentationName: String? = nil
    var strength: String? = nil
    var deliveryMethod: DeliveryMethod = .pen
}

enum PenLifecycleState: String, Codable, CaseIterable, Sendable {
    case active
    case finished
    case archived
}

enum HomePenPresentationState: Equatable, Sendable {
    case active
    case finished
    /// Derived from an active pen's expiration inputs and the evaluation date.
    case expired
    case archived
}

extension Pen {
    func homePresentationState(
        on date: Date,
        calendar: Calendar = .current
    ) -> HomePenPresentationState {
        switch lifecycleState {
        case .archived:
            .archived
        case .finished:
            .finished
        case .active where ExpirationPolicy.isExpired(for: self, on: date, calendar: calendar):
            .expired
        case .active:
            .active
        }
    }

    func isVisibleOnHome(
        on date: Date,
        calendar: Calendar = .current
    ) -> Bool {
        homePresentationState(on: date, calendar: calendar) != .archived
    }
}
