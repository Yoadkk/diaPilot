import Foundation
import SwiftData

@Model
final class DoseLogRecord {
    @Attribute(.unique) var id: UUID
    var ownerID: UUID
    var medicationID: UUID
    var medicationName: String
    var penID: UUID?
    var timestamp: Date
    var amount: Double
    var unitRaw: String
    var notes: String?
    var createdAt: Date
    var updatedAt: Date
    var serverUpdatedAt: Date?
    var deletedAt: Date?
    var syncStatusRaw: String

    init(log: DoseLog, syncStatus: LocalSyncStatus = .pendingUpload) {
        id = log.id
        ownerID = log.ownerID
        medicationID = log.medicationID
        medicationName = log.medicationName
        penID = log.penID
        timestamp = log.timestamp
        amount = log.amount
        unitRaw = log.unit.rawValue
        notes = log.notes
        createdAt = log.createdAt
        updatedAt = log.updatedAt
        syncStatusRaw = syncStatus.rawValue
    }
}
