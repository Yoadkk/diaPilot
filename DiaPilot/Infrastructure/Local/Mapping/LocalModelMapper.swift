import Foundation

enum LocalMappingError: Error {
    case invalidUsageType(String)
    case invalidDeliveryMethod(String)
    case invalidScheduleFrequency(String)
    case invalidSchedule
    case invalidLifecycleState(String)
}

enum LocalModelMapper {
    static func medication(from record: MedicationRecord) throws -> Medication {
        guard let storedUsageType = MedicationUsageType(rawValue: record.usageTypeRaw) else {
            throw LocalMappingError.invalidUsageType(record.usageTypeRaw)
        }
        let usageType = storedUsageType.migratedTrackingMode(
            hasSchedule: record.scheduleFrequencyRaw != nil
        )
        guard let deliveryMethod = DeliveryMethod(rawValue: record.deliveryMethodRaw) else {
            throw LocalMappingError.invalidDeliveryMethod(record.deliveryMethodRaw)
        }

        let schedule: MedicationSchedule?
        if usageType != .asNeeded, let rawFrequency = record.scheduleFrequencyRaw {
            guard let frequency = ScheduleFrequency(rawValue: rawFrequency) else {
                throw LocalMappingError.invalidScheduleFrequency(rawFrequency)
            }
            let minutesOfDay = try scheduleMinutes(from: record.scheduledMinutesOfDayRaw)
            let mappedSchedule = MedicationSchedule(
                frequency: frequency,
                minutesOfDay: minutesOfDay,
                weekday: record.scheduleWeekday
            )
            guard mappedSchedule.isValid else {
                throw LocalMappingError.invalidSchedule
            }
            schedule = mappedSchedule
        } else {
            schedule = nil
        }

        let alarm: MedicationAlarm?
        if usageType == .scheduled,
           let rawFrequency = record.alarmFrequencyRaw,
           let minute = record.alarmMinuteOfDay {
            guard let frequency = ScheduleFrequency(rawValue: rawFrequency) else {
                throw LocalMappingError.invalidScheduleFrequency(rawFrequency)
            }
            let alarmSchedule = MedicationSchedule(
                frequency: frequency,
                minutesOfDay: [minute],
                weekday: record.alarmWeekday
            )
            let mappedAlarm = MedicationAlarm(isEnabled: record.alarmEnabled, schedule: alarmSchedule)
            guard mappedAlarm.isValid else { throw LocalMappingError.invalidSchedule }
            alarm = mappedAlarm
        } else {
            alarm = nil
        }

        return Medication(
            id: record.id,
            ownerID: record.ownerID,
            name: record.name,
            usageType: usageType,
            deliveryMethod: deliveryMethod,
            defaultDose: record.defaultDose,
            doseUnit: DoseUnit(rawValue: record.doseUnitRaw),
            schedule: schedule,
            reminderEnabled: usageType == .scheduled && record.reminderEnabled,
            alarm: alarm,
            startedAt: record.startedAt,
            createdAt: record.createdAt,
            updatedAt: record.updatedAt,
            catalogID: record.catalogID,
            presentationID: record.presentationID,
            presentationName: record.presentationName,
            strength: record.strength,
            notes: record.notes,
            lifecycleState: MedicationLifecycleState(rawValue: record.lifecycleStateRaw ?? "") ?? .active,
            endedAt: record.endedAt
        )
    }

    static func pen(from record: PenRecord) throws -> Pen {
        guard let storedUsageType = MedicationUsageType(rawValue: record.usageTypeRaw) else {
            throw LocalMappingError.invalidUsageType(record.usageTypeRaw)
        }
        let usageType = storedUsageType.migratedTrackingMode(
            hasSchedule: record.scheduleFrequencyRaw != nil
        )
        guard let state = PenLifecycleState(rawValue: record.lifecycleStateRaw) else {
            throw LocalMappingError.invalidLifecycleState(record.lifecycleStateRaw)
        }

        let schedule: MedicationSchedule?
        if usageType != .asNeeded, let rawFrequency = record.scheduleFrequencyRaw {
            guard let frequency = ScheduleFrequency(rawValue: rawFrequency) else {
                throw LocalMappingError.invalidScheduleFrequency(rawFrequency)
            }
            let minutesOfDay = try scheduleMinutes(from: record.scheduledMinutesOfDayRaw)
            let mappedSchedule = MedicationSchedule(
                frequency: frequency,
                minutesOfDay: minutesOfDay,
                weekday: record.scheduleWeekday
            )
            guard mappedSchedule.isValid else {
                throw LocalMappingError.invalidSchedule
            }
            schedule = mappedSchedule
        } else {
            schedule = nil
        }

        return Pen(
            id: record.id,
            ownerID: record.ownerID,
            medicationID: record.medicationID,
            medicationName: record.medicationName,
            openedAt: record.openedAt,
            printedExpirationDate: record.printedExpirationDate,
            afterOpeningLifetimeDays: record.afterOpeningLifetimeDays,
            defaultDose: record.defaultDose,
            doseUnit: DoseUnit(rawValue: record.doseUnitRaw),
            schedule: schedule,
            usageType: usageType,
            lifecycleState: state,
            endedAt: record.endedAt,
            archivedAt: record.archivedAt,
            createdAt: record.createdAt,
            updatedAt: record.updatedAt,
            initialQuantity: record.initialQuantity,
            remainingQuantity: record.remainingQuantity,
            catalogID: record.catalogID,
            presentationID: record.presentationID,
            presentationName: record.presentationName,
            strength: record.strength,
            deliveryMethod: record.deliveryMethodRaw.flatMap(DeliveryMethod.init(rawValue:)) ?? .pen
        )
    }

    static func doseLog(from record: DoseLogRecord) -> DoseLog {
        DoseLog(
            id: record.id,
            ownerID: record.ownerID,
            medicationID: record.medicationID,
            medicationName: record.medicationName,
            penID: record.penID,
            timestamp: record.timestamp,
            amount: record.amount,
            unit: DoseUnit(rawValue: record.unitRaw),
            notes: record.notes,
            createdAt: record.createdAt,
            updatedAt: record.updatedAt
        )
    }

    private static func scheduleMinutes(from rawValue: String) throws -> [Int] {
        guard !rawValue.isEmpty else { return [] }
        let parts = rawValue.split(separator: ",", omittingEmptySubsequences: false)
        let values = parts.compactMap { Int($0) }
        guard values.count == parts.count else {
            throw LocalMappingError.invalidSchedule
        }
        return values
    }
}
