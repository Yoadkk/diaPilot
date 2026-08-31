import Foundation

protocol MedicationRepository: Sendable {
    func medicationOverviews(ownerID: UUID, asOf date: Date) async throws -> [MedicationOverview]
    func medicationInstanceOverviews(ownerID: UUID, asOf date: Date) async throws -> [MedicationInstanceOverview]
    func homePens(ownerID: UUID, asOf date: Date) async throws -> [HomePen]
    func createMedication(_ medication: Medication) async throws
    func createMedicationWithFirstPen(
        medication: Medication,
        pen: Pen
    ) async throws
    func markPenFinished(id: UUID, ownerID: UUID, at date: Date) async throws
    func deleteArchivedPen(id: UUID, ownerID: UUID, at date: Date) async throws
    func startReplacement(_ pen: Pen, ownerID: UUID, at date: Date) async throws
    func createDoseLog(_ log: DoseLog) async throws
    func updateMedicationConfiguration(
        medication: Medication,
        currentInstance: Pen?
    ) async throws
    func finishMedication(id: UUID, ownerID: UUID, at date: Date) async throws
}
