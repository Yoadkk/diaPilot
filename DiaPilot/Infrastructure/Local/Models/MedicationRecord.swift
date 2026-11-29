import Foundation
import SwiftData

@Model
final class MedicationRecord {
    @Attribute(.unique) var id: UUID
    var ownerID: UUID
    var name: String
    var usageTypeRaw: String
    var deliveryMethodRaw: String
    var defaultDose: Double
    var doseUnitRaw: String
    var scheduleFrequencyRaw: String?
    var scheduledMinutesOfDayRaw: String
    var scheduleWeekday: Int?
    var reminderEnabled: Bool = false
    var alarmEnabled: Bool = false
    var alarmFrequencyRaw: String?
    var alarmMinuteOfDay: Int?
    var alarmWeekday: Int?
    /// Optional so foundation-era SwiftData stores migrate without losing data.
    var startedAt: Date?
    var createdAt: Date
    var updatedAt: Date
    var serverUpdatedAt: Date?
    var deletedAt: Date?
    var syncStatusRaw: String
    var catalogID: String?
    var presentationID: String?
    var presentationName: String?
    var strength: String?
    var notes: String?
    /// Optional for lightweight migration of stores created by the foundation build.
    var lifecycleStateRaw: String?
    var endedAt: Date?

    init(medication: Medication, syncStatus: LocalSyncStatus = .pendingUpload) {
        id = medication.id
        ownerID = medication.ownerID
        name = medication.name
        usageTypeRaw = medication.usageType.rawValue
        deliveryMethodRaw = medication.deliveryMethod.rawValue
        defaultDose = medication.defaultDose
        doseUnitRaw = medication.doseUnit.rawValue
        scheduleFrequencyRaw = medication.schedule?.frequency.rawValue
        scheduledMinutesOfDayRaw = medication.schedule?.minutesOfDay
            .map(String.init)
            .joined(separator: ",") ?? ""
        scheduleWeekday = medication.schedule?.weekday
        reminderEnabled = medication.reminderEnabled
        alarmEnabled = medication.alarm?.isEnabled ?? false
        alarmFrequencyRaw = medication.alarm?.schedule.frequency.rawValue
        alarmMinuteOfDay = medication.alarm?.schedule.minutesOfDay.first
        alarmWeekday = medication.alarm?.schedule.weekday
        startedAt = medication.startedAt
        createdAt = medication.createdAt
        updatedAt = medication.updatedAt
        syncStatusRaw = syncStatus.rawValue
        catalogID = medication.catalogID
        presentationID = medication.presentationID
        presentationName = medication.presentationName
        strength = medication.strength
        notes = medication.notes
        lifecycleStateRaw = medication.lifecycleState.rawValue
        endedAt = medication.endedAt
    }

    func apply(_ medication: Medication, syncStatus: LocalSyncStatus = .pendingUpload) {
        name = medication.name
        usageTypeRaw = medication.usageType.rawValue
        deliveryMethodRaw = medication.deliveryMethod.rawValue
        defaultDose = medication.defaultDose
        doseUnitRaw = medication.doseUnit.rawValue
        scheduleFrequencyRaw = medication.schedule?.frequency.rawValue
        scheduledMinutesOfDayRaw = medication.schedule?.minutesOfDay.map(String.init).joined(separator: ",") ?? ""
        scheduleWeekday = medication.schedule?.weekday
        reminderEnabled = medication.reminderEnabled
        alarmEnabled = medication.alarm?.isEnabled ?? false
        alarmFrequencyRaw = medication.alarm?.schedule.frequency.rawValue
        alarmMinuteOfDay = medication.alarm?.schedule.minutesOfDay.first
        alarmWeekday = medication.alarm?.schedule.weekday
        startedAt = medication.startedAt
        catalogID = medication.catalogID
        presentationID = medication.presentationID
        presentationName = medication.presentationName
        strength = medication.strength
        notes = medication.notes
        lifecycleStateRaw = medication.lifecycleState.rawValue
        endedAt = medication.endedAt
        updatedAt = medication.updatedAt
        syncStatusRaw = syncStatus.rawValue
    }
}
