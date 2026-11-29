import Foundation
import SwiftData

@Model
final class PenRecord {
    @Attribute(.unique) var id: UUID
    var ownerID: UUID
    var medicationID: UUID
    var medicationName: String
    var openedAt: Date
    var printedExpirationDate: Date?
    var afterOpeningLifetimeDays: Int?
    var defaultDose: Double
    var doseUnitRaw: String
    var scheduleFrequencyRaw: String?
    var scheduledMinutesOfDayRaw: String
    var scheduleWeekday: Int?
    var usageTypeRaw: String
    var lifecycleStateRaw: String
    var endedAt: Date?
    var archivedAt: Date?
    var createdAt: Date
    var updatedAt: Date
    var serverUpdatedAt: Date?
    var deletedAt: Date?
    var syncStatusRaw: String
    var initialQuantity: Double?
    var remainingQuantity: Double?
    var catalogID: String?
    var presentationID: String?
    var presentationName: String?
    var strength: String?
    /// Optional for migration of Phase 4 stores where every record represented a pen.
    var deliveryMethodRaw: String?

    init(pen: Pen, syncStatus: LocalSyncStatus = .pendingUpload) {
        id = pen.id
        ownerID = pen.ownerID
        medicationID = pen.medicationID
        medicationName = pen.medicationName
        openedAt = pen.openedAt
        printedExpirationDate = pen.printedExpirationDate
        afterOpeningLifetimeDays = pen.afterOpeningLifetimeDays
        defaultDose = pen.defaultDose
        doseUnitRaw = pen.doseUnit.rawValue
        scheduleFrequencyRaw = pen.schedule?.frequency.rawValue
        scheduledMinutesOfDayRaw = pen.schedule?.minutesOfDay
            .map(String.init)
            .joined(separator: ",") ?? ""
        scheduleWeekday = pen.schedule?.weekday
        usageTypeRaw = pen.usageType.rawValue
        lifecycleStateRaw = pen.lifecycleState.rawValue
        endedAt = pen.endedAt
        archivedAt = pen.archivedAt
        createdAt = pen.createdAt
        updatedAt = pen.updatedAt
        syncStatusRaw = syncStatus.rawValue
        initialQuantity = pen.initialQuantity
        remainingQuantity = pen.remainingQuantity
        catalogID = pen.catalogID
        presentationID = pen.presentationID
        presentationName = pen.presentationName
        strength = pen.strength
        deliveryMethodRaw = pen.deliveryMethod.rawValue
    }

    func apply(_ pen: Pen, syncStatus: LocalSyncStatus = .pendingUpload) {
        openedAt = pen.openedAt
        printedExpirationDate = pen.printedExpirationDate
        afterOpeningLifetimeDays = pen.afterOpeningLifetimeDays
        defaultDose = pen.defaultDose
        doseUnitRaw = pen.doseUnit.rawValue
        scheduleFrequencyRaw = pen.schedule?.frequency.rawValue
        scheduledMinutesOfDayRaw = pen.schedule?.minutesOfDay
            .map(String.init)
            .joined(separator: ",") ?? ""
        scheduleWeekday = pen.schedule?.weekday
        usageTypeRaw = pen.usageType.rawValue
        lifecycleStateRaw = pen.lifecycleState.rawValue
        endedAt = pen.endedAt
        archivedAt = pen.archivedAt
        updatedAt = pen.updatedAt
        syncStatusRaw = syncStatus.rawValue
        initialQuantity = pen.initialQuantity
        remainingQuantity = pen.remainingQuantity
        catalogID = pen.catalogID
        presentationID = pen.presentationID
        presentationName = pen.presentationName
        strength = pen.strength
        deliveryMethodRaw = pen.deliveryMethod.rawValue
    }
}
