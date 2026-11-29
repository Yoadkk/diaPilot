import Foundation
import SwiftData

/// Persisted skip/snooze decision for one scheduled occurrence.
///
/// Added as a new entity, which SwiftData migrates automatically and additively: existing
/// medication, pen, and log records are untouched. Rows are owner-scoped like every
/// other local record and are soft-deleted so a later sync can propagate removals.
@Model
final class OccurrenceActionRecord {
    @Attribute(.unique) var id: UUID
    var ownerID: UUID
    var medicationID: UUID
    var occurrenceKey: String
    var scheduledAt: Date
    var kindRaw: String
    var snoozedUntil: Date?
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    var syncStatusRaw: String

    init(action: OccurrenceAction, syncStatus: LocalSyncStatus = .pendingUpload) {
        id = action.id
        ownerID = action.ownerID
        medicationID = action.medicationID
        occurrenceKey = action.occurrenceKey
        scheduledAt = action.scheduledAt
        kindRaw = action.kind.rawValue
        snoozedUntil = action.snoozedUntil
        createdAt = action.createdAt
        updatedAt = action.updatedAt
        deletedAt = nil
        syncStatusRaw = syncStatus.rawValue
    }

    func apply(_ action: OccurrenceAction) {
        kindRaw = action.kind.rawValue
        snoozedUntil = action.snoozedUntil
        updatedAt = action.updatedAt
        deletedAt = nil
        syncStatusRaw = LocalSyncStatus.pendingUpload.rawValue
    }

    var action: OccurrenceAction? {
        guard let kind = OccurrenceActionKind(rawValue: kindRaw) else { return nil }
        return OccurrenceAction(
            id: id,
            ownerID: ownerID,
            medicationID: medicationID,
            occurrenceKey: occurrenceKey,
            scheduledAt: scheduledAt,
            kind: kind,
            snoozedUntil: snoozedUntil,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
    }
}
