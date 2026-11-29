import Foundation

struct MedicationOverview: Identifiable, Equatable, Sendable {
    var id: UUID { medication.id }
    let medication: Medication
    let currentInstance: Pen?
    let expirationPresentation: ExpirationPresentation
    let effectiveExpirationDate: Date?
    let expirationProgress: Double?
    let completion: ScheduleCompletion
    let logs: [DoseLog]

    var mostRecentLog: DoseLog? { logs.first }
}

enum ScheduleCompletion: Equatable, Sendable {
    case notConfigured
    case notExpectedToday
    case progress(completed: Int, expected: Int)

    var isComplete: Bool {
        guard case let .progress(completed, expected) = self else { return false }
        return completed >= expected
    }
}
