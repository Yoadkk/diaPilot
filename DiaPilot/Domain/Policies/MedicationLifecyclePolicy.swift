import Foundation

enum MedicationLifecycleError: Error, Equatable {
    case invalidTransition(from: MedicationLifecycleState, to: MedicationLifecycleState)
}

enum MedicationLifecyclePolicy {
    static func markingFinished(_ medication: Medication, at date: Date) throws -> Medication {
        guard medication.lifecycleState == .active else {
            throw MedicationLifecycleError.invalidTransition(
                from: medication.lifecycleState,
                to: .finished
            )
        }
        var updated = medication
        updated.lifecycleState = .finished
        updated.endedAt = date
        updated.updatedAt = date
        return updated
    }
}
