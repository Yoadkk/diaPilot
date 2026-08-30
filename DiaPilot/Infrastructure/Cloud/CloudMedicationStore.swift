import Foundation

struct SyncCursor: Codable, Equatable, Sendable {
    let serverTimestamp: Date
}

struct CloudChangeBatch: Sendable {
    var medications: [Medication]
    var pens: [Pen]
    var doseLogs: [DoseLog]
    var cursor: SyncCursor
}

protocol CloudMedicationStore: Sendable {
    func pullChanges(ownerID: UUID, after cursor: SyncCursor?) async throws -> CloudChangeBatch
    func pushPendingChanges(ownerID: UUID) async throws
}
