import Foundation

protocol MedicationRepository: Sendable {
    func medicationOverviews(ownerID: UUID, asOf date: Date) async throws -> [MedicationOverview]
    func medicationInstanceOverviews(ownerID: UUID, asOf date: Date) async throws -> [MedicationInstanceOverview]
    func homePens(ownerID: UUID, asOf date: Date) async throws -> [HomePen]
    func createMedication(_ medication: Medication, ownerID: UUID) async throws
    func createMedicationWithFirstPen(
        medication: Medication,
        pen: Pen,
        ownerID: UUID
    ) async throws
    func markPenFinished(id: UUID, ownerID: UUID, at date: Date) async throws
    func deleteArchivedPen(id: UUID, ownerID: UUID, at date: Date) async throws
    func startReplacement(_ pen: Pen, ownerID: UUID, at date: Date) async throws
    func createDoseLog(_ log: DoseLog, ownerID: UUID) async throws
    func updateDoseLog(_ log: DoseLog, ownerID: UUID) async throws
    /// Soft-deletes a record and returns its amount to the physical item's tracked quantity.
    func deleteDoseLog(id: UUID, ownerID: UUID, at date: Date) async throws
    func occurrenceActions(ownerID: UUID, since date: Date) async throws -> [OccurrenceAction]
    /// Inserts or replaces the single action for `action.occurrenceKey`.
    func saveOccurrenceAction(_ action: OccurrenceAction, ownerID: UUID) async throws
    func removeOccurrenceAction(occurrenceKey: String, ownerID: UUID, at date: Date) async throws
    func updateMedicationConfiguration(
        medication: Medication,
        currentInstance: Pen?,
        ownerID: UUID
    ) async throws
    func finishMedication(id: UUID, ownerID: UUID, at date: Date) async throws
    func deleteAllData(ownerID: UUID) async throws
}
