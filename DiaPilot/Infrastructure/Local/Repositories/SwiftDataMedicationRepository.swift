import Foundation
import SwiftData

enum RepositoryError: Error, Equatable {
    case medicationNotFound
    case penNotFound
    case doseLogNotFound
    case ownerMismatch
    case medicationMismatch
    case historicalSnapshotMismatch
    case invalidSchedule
    case invalidAmount
    case incorrectDoseUnit
    case medicationNotActive
    case penNotActive
    case penNotArchived
    case insufficientRemainingQuantity
    case identityMutation
    case doseLogIdentityMutation
}

@ModelActor
actor SwiftDataMedicationRepository: MedicationRepository {
    func medicationOverviews(ownerID: UUID, asOf date: Date) throws -> [MedicationOverview] {
        try migrateLegacyTrackingModes(ownerID: ownerID)
        let medicationDescriptor = FetchDescriptor<MedicationRecord>(
            predicate: #Predicate { $0.ownerID == ownerID && $0.deletedAt == nil }
        )
        let penDescriptor = FetchDescriptor<PenRecord>(
            predicate: #Predicate { $0.ownerID == ownerID && $0.deletedAt == nil }
        )
        let logDescriptor = FetchDescriptor<DoseLogRecord>(
            predicate: #Predicate { $0.ownerID == ownerID && $0.deletedAt == nil }
        )

        let medications = try modelContext.fetch(medicationDescriptor).map(LocalModelMapper.medication(from:))
        let pens = try modelContext.fetch(penDescriptor).map(LocalModelMapper.pen(from:))
        let logs = try modelContext.fetch(logDescriptor).map(LocalModelMapper.doseLog(from:))
        let pensByMedication = Dictionary(grouping: pens, by: \.medicationID)
        let logsByMedication = Dictionary(grouping: logs, by: \.medicationID)

        return medications
            .filter { $0.lifecycleState != .archived }
            .map { medication in
                let medicationPens = pensByMedication[medication.id, default: []]
                let sortedInstances = medicationPens.sorted { $0.openedAt > $1.openedAt }
                let instance = medication.lifecycleState == .active
                    ? sortedInstances.first(where: { $0.lifecycleState == .active })
                        ?? sortedInstances.first(where: { $0.lifecycleState == .finished })
                    : sortedInstances.first(where: { $0.lifecycleState != .archived })
                        ?? sortedInstances.first
                let medicationLogs = logsByMedication[medication.id, default: []]
                    .sorted { $0.timestamp > $1.timestamp }
                return MedicationOverview(
                    medication: medication,
                    currentInstance: instance,
                    expirationPresentation: instance.map {
                        ExpirationPolicy.presentation(for: $0, on: date)
                    } ?? .noKnownExpiration,
                    effectiveExpirationDate: instance.flatMap {
                        ExpirationPolicy.effectiveExpiration(for: $0)
                    },
                    expirationProgress: instance.flatMap {
                        ExpirationPolicy.progress(for: $0, on: date)
                    },
                    completion: ScheduleCompletionPolicy.completion(
                        schedule: medication.schedule,
                        logs: medicationLogs,
                        on: date
                    ),
                    logs: medicationLogs
                )
            }
            .sorted {
                if $0.medication.lifecycleState != $1.medication.lifecycleState {
                    return $0.medication.lifecycleState == .active
                }
                return $0.medication.name.localizedCaseInsensitiveCompare($1.medication.name) == .orderedAscending
            }
    }

    func medicationInstanceOverviews(
        ownerID: UUID,
        asOf date: Date
    ) throws -> [MedicationInstanceOverview] {
        try migrateLegacyTrackingModes(ownerID: ownerID)
        let medicationDescriptor = FetchDescriptor<MedicationRecord>(
            predicate: #Predicate { $0.ownerID == ownerID && $0.deletedAt == nil }
        )
        let penDescriptor = FetchDescriptor<PenRecord>(
            predicate: #Predicate { $0.ownerID == ownerID && $0.deletedAt == nil }
        )
        let logDescriptor = FetchDescriptor<DoseLogRecord>(
            predicate: #Predicate { $0.ownerID == ownerID && $0.deletedAt == nil }
        )

        let medications = try modelContext.fetch(medicationDescriptor)
            .map(LocalModelMapper.medication(from:))
        let medicationByID = Dictionary(uniqueKeysWithValues: medications.map { ($0.id, $0) })
        let logs = try modelContext.fetch(logDescriptor).map(LocalModelMapper.doseLog(from:))
        let logsByInstance = Dictionary(grouping: logs.compactMap { log in
            log.penID.map { ($0, log) }
        }, by: { $0.0 })

        return try modelContext.fetch(penDescriptor)
            .map(LocalModelMapper.pen(from:))
            .compactMap { instance in
                guard let medication = medicationByID[instance.medicationID] else { return nil }
                let instanceLogs = logsByInstance[instance.id, default: []]
                    .map { $0.1 }
                    .sorted { $0.timestamp > $1.timestamp }
                return MedicationInstanceOverview(
                    medication: medication,
                    instance: instance,
                    expirationPresentation: ExpirationPolicy.presentation(for: instance, on: date),
                    effectiveExpirationDate: ExpirationPolicy.effectiveExpiration(for: instance),
                    logs: instanceLogs
                )
            }
            .sorted { $0.instance.openedAt > $1.instance.openedAt }
    }

    func homePens(ownerID: UUID, asOf date: Date) throws -> [HomePen] {
        try migrateLegacyTrackingModes(ownerID: ownerID)
        let medicationDescriptor = FetchDescriptor<MedicationRecord>(
            predicate: #Predicate { $0.ownerID == ownerID && $0.deletedAt == nil }
        )
        let penDescriptor = FetchDescriptor<PenRecord>(
            predicate: #Predicate { $0.ownerID == ownerID && $0.deletedAt == nil }
        )

        let medications = try modelContext.fetch(medicationDescriptor)
        let medicationByID = Dictionary(uniqueKeysWithValues: medications.map { ($0.id, $0) })
        let records = try modelContext.fetch(penDescriptor)

        var results: [HomePen] = []
        for record in records {
            let pen = try LocalModelMapper.pen(from: record)
            let presentationState = pen.homePresentationState(on: date)

            guard
                presentationState != .archived,
                let medicationRecord = medicationByID[pen.medicationID]
            else { continue }

            results.append(
                HomePen(
                    medicationName: medicationRecord.name,
                    doseUnit: DoseUnit(rawValue: medicationRecord.doseUnitRaw),
                    pen: pen,
                    expirationPresentation: ExpirationPolicy.presentation(for: pen, on: date),
                    presentationState: presentationState
                )
            )
        }

        return results.sorted { $0.medicationName.localizedCaseInsensitiveCompare($1.medicationName) == .orderedAscending }
    }

    func createMedication(_ medication: Medication, ownerID: UUID) throws {
        guard medication.ownerID == ownerID else {
            throw RepositoryError.ownerMismatch
        }
        try validateSchedule(medication.schedule, usageType: medication.usageType)
        modelContext.insert(MedicationRecord(medication: medication))
        try modelContext.save()
    }

    func createMedicationWithFirstPen(
        medication: Medication,
        pen: Pen,
        ownerID: UUID
    ) throws {
        try validateSchedule(medication.schedule, usageType: medication.usageType)
        try validateSchedule(pen.schedule, usageType: pen.usageType)
        guard medication.ownerID == ownerID, pen.ownerID == ownerID else {
            throw RepositoryError.ownerMismatch
        }
        guard medication.id == pen.medicationID else {
            throw RepositoryError.medicationMismatch
        }
        guard medication.name == pen.medicationName, medication.doseUnit == pen.doseUnit else {
            throw RepositoryError.historicalSnapshotMismatch
        }
        guard pen.lifecycleState == .active else {
            throw PenLifecycleError.replacementIsNotActive
        }

        modelContext.insert(MedicationRecord(medication: medication))
        modelContext.insert(PenRecord(pen: pen))
        try modelContext.save()
    }

    func markPenFinished(id: UUID, ownerID: UUID, at date: Date) throws {
        let descriptor = FetchDescriptor<PenRecord>(
            predicate: #Predicate { $0.id == id && $0.ownerID == ownerID && $0.deletedAt == nil }
        )
        guard let record = try modelContext.fetch(descriptor).first else {
            throw RepositoryError.penNotFound
        }

        let finished = try PenLifecyclePolicy.markingFinished(
            LocalModelMapper.pen(from: record),
            at: date
        )
        record.apply(finished)
        try modelContext.save()
    }

    func deleteArchivedPen(id: UUID, ownerID: UUID, at date: Date) throws {
        let descriptor = FetchDescriptor<PenRecord>(
            predicate: #Predicate { $0.id == id && $0.ownerID == ownerID && $0.deletedAt == nil }
        )
        guard let record = try modelContext.fetch(descriptor).first else {
            throw RepositoryError.penNotFound
        }
        guard record.lifecycleStateRaw == PenLifecycleState.archived.rawValue else {
            throw RepositoryError.penNotArchived
        }

        let logDescriptor = FetchDescriptor<DoseLogRecord>(
            predicate: #Predicate {
                $0.penID == id && $0.ownerID == ownerID && $0.deletedAt == nil
            }
        )
        for logRecord in try modelContext.fetch(logDescriptor) {
            logRecord.penID = nil
            logRecord.updatedAt = date
            logRecord.syncStatusRaw = LocalSyncStatus.pendingUpload.rawValue
        }
        record.deletedAt = date
        record.updatedAt = date
        record.syncStatusRaw = LocalSyncStatus.pendingDeletion.rawValue
        try modelContext.save()
    }

    func startReplacement(_ pen: Pen, ownerID: UUID, at date: Date) throws {
        try validateSchedule(pen.schedule, usageType: pen.usageType)
        guard pen.ownerID == ownerID else {
            throw RepositoryError.ownerMismatch
        }

        let medicationID = pen.medicationID
        let medicationDescriptor = FetchDescriptor<MedicationRecord>(
            predicate: #Predicate {
                $0.id == medicationID &&
                $0.ownerID == ownerID &&
                $0.deletedAt == nil
            }
        )
        guard let medicationRecord = try modelContext.fetch(medicationDescriptor).first else {
            throw RepositoryError.medicationNotFound
        }
        guard
            medicationRecord.name == pen.medicationName,
            medicationRecord.doseUnitRaw == pen.doseUnit.rawValue
        else {
            throw RepositoryError.historicalSnapshotMismatch
        }

        let descriptor = FetchDescriptor<PenRecord>(
            predicate: #Predicate {
                $0.ownerID == ownerID &&
                $0.medicationID == medicationID &&
                $0.deletedAt == nil
            }
        )
        let records = try modelContext.fetch(descriptor)
        let existing = try records.map(LocalModelMapper.pen(from:))
        let transitioned = try PenLifecyclePolicy.startingReplacement(
            pen,
            among: existing,
            at: date
        )

        let replacementID = pen.id
        let updatedByID = Dictionary(uniqueKeysWithValues: transitioned.map { ($0.id, $0) })
        for record in records {
            if let updated = updatedByID[record.id] {
                record.apply(updated)
            }
        }
        guard updatedByID[replacementID] != nil else {
            throw RepositoryError.penNotFound
        }
        modelContext.insert(PenRecord(pen: pen))
        try modelContext.save()
    }

    func createDoseLog(_ log: DoseLog, ownerID: UUID) throws {
        guard log.ownerID == ownerID else {
            throw RepositoryError.ownerMismatch
        }
        guard log.amount.isFinite, log.amount > 0 else {
            throw RepositoryError.invalidAmount
        }

        let medicationID = log.medicationID
        let medicationDescriptor = FetchDescriptor<MedicationRecord>(
            predicate: #Predicate {
                $0.id == medicationID && $0.ownerID == ownerID && $0.deletedAt == nil
            }
        )
        guard let medicationRecord = try modelContext.fetch(medicationDescriptor).first else {
            throw RepositoryError.medicationNotFound
        }
        let medication = try LocalModelMapper.medication(from: medicationRecord)
        guard medication.lifecycleState == .active else {
            throw RepositoryError.medicationNotActive
        }
        guard medication.doseUnit == log.unit else {
            throw RepositoryError.incorrectDoseUnit
        }
        guard medication.name == log.medicationName else {
            throw RepositoryError.historicalSnapshotMismatch
        }

        if let penID = log.penID {
            let penDescriptor = FetchDescriptor<PenRecord>(
                predicate: #Predicate {
                    $0.id == penID && $0.ownerID == ownerID && $0.deletedAt == nil
                }
            )
            guard let penRecord = try modelContext.fetch(penDescriptor).first else {
                throw RepositoryError.penNotFound
            }
            let pen = try LocalModelMapper.pen(from: penRecord)
            guard pen.medicationID == medicationID else {
                throw RepositoryError.medicationMismatch
            }
            guard pen.lifecycleState == .active else {
                throw RepositoryError.penNotActive
            }
            guard pen.doseUnit == log.unit else {
                throw RepositoryError.incorrectDoseUnit
            }
            if let remaining = pen.remainingQuantity {
                guard log.amount <= remaining else {
                    throw RepositoryError.insufficientRemainingQuantity
                }
                var updated = pen
                updated.remainingQuantity = remaining - log.amount
                updated.updatedAt = log.updatedAt
                penRecord.apply(updated)
            }
        }

        modelContext.insert(DoseLogRecord(log: log))
        try modelContext.save()
    }

    func updateDoseLog(_ log: DoseLog, ownerID: UUID) throws {
        guard log.ownerID == ownerID else {
            throw RepositoryError.ownerMismatch
        }
        let logID = log.id
        let descriptor = FetchDescriptor<DoseLogRecord>(
            predicate: #Predicate {
                $0.id == logID && $0.ownerID == ownerID && $0.deletedAt == nil
            }
        )
        guard let record = try modelContext.fetch(descriptor).first else {
            throw RepositoryError.doseLogNotFound
        }
        guard
            record.medicationID == log.medicationID,
            record.medicationName == log.medicationName,
            record.penID == log.penID,
            record.amount == log.amount,
            record.unitRaw == log.unit.rawValue,
            record.createdAt == log.createdAt
        else {
            throw RepositoryError.doseLogIdentityMutation
        }

        record.timestamp = log.timestamp
        record.notes = log.notes
        record.updatedAt = log.updatedAt
        record.syncStatusRaw = LocalSyncStatus.pendingUpload.rawValue
        try modelContext.save()
    }

    func deleteDoseLog(id: UUID, ownerID: UUID, at date: Date) throws {
        let descriptor = FetchDescriptor<DoseLogRecord>(
            predicate: #Predicate { $0.id == id && $0.ownerID == ownerID && $0.deletedAt == nil }
        )
        guard let record = try modelContext.fetch(descriptor).first else {
            throw RepositoryError.doseLogNotFound
        }
        if let penID = record.penID {
            let penDescriptor = FetchDescriptor<PenRecord>(
                predicate: #Predicate { $0.id == penID && $0.ownerID == ownerID && $0.deletedAt == nil }
            )
            if let penRecord = try modelContext.fetch(penDescriptor).first {
                var pen = try LocalModelMapper.pen(from: penRecord)
                if let remaining = pen.remainingQuantity {
                    let restored = remaining + record.amount
                    pen.remainingQuantity = pen.initialQuantity.map { min($0, restored) } ?? restored
                    pen.updatedAt = date
                    penRecord.apply(pen)
                }
            }
        }
        record.deletedAt = date
        record.updatedAt = date
        record.syncStatusRaw = LocalSyncStatus.pendingDeletion.rawValue
        try modelContext.save()
    }

    func occurrenceActions(ownerID: UUID, since date: Date) throws -> [OccurrenceAction] {
        let descriptor = FetchDescriptor<OccurrenceActionRecord>(
            predicate: #Predicate {
                $0.ownerID == ownerID && $0.deletedAt == nil && $0.scheduledAt >= date
            },
            sortBy: [SortDescriptor(\.scheduledAt)]
        )
        return try modelContext.fetch(descriptor).compactMap(\.action)
    }

    func saveOccurrenceAction(_ action: OccurrenceAction, ownerID: UUID) throws {
        guard action.ownerID == ownerID else { throw RepositoryError.ownerMismatch }
        let medicationID = action.medicationID
        let medicationDescriptor = FetchDescriptor<MedicationRecord>(
            predicate: #Predicate { $0.id == medicationID && $0.ownerID == ownerID && $0.deletedAt == nil }
        )
        guard try modelContext.fetch(medicationDescriptor).first != nil else {
            throw RepositoryError.medicationNotFound
        }
        let key = action.occurrenceKey
        let descriptor = FetchDescriptor<OccurrenceActionRecord>(
            predicate: #Predicate { $0.ownerID == ownerID && $0.occurrenceKey == key }
        )
        let existing = try modelContext.fetch(descriptor)
        if let record = existing.first {
            record.apply(action)
            // Collapse any duplicate rows for the same occurrence into the first one.
            for duplicate in existing.dropFirst() where duplicate.deletedAt == nil {
                duplicate.deletedAt = action.updatedAt
                duplicate.syncStatusRaw = LocalSyncStatus.pendingDeletion.rawValue
            }
        } else {
            modelContext.insert(OccurrenceActionRecord(action: action))
        }
        try modelContext.save()
    }

    func removeOccurrenceAction(occurrenceKey: String, ownerID: UUID, at date: Date) throws {
        let descriptor = FetchDescriptor<OccurrenceActionRecord>(
            predicate: #Predicate {
                $0.ownerID == ownerID && $0.occurrenceKey == occurrenceKey && $0.deletedAt == nil
            }
        )
        let records = try modelContext.fetch(descriptor)
        guard !records.isEmpty else { return }
        for record in records {
            record.deletedAt = date
            record.updatedAt = date
            record.syncStatusRaw = LocalSyncStatus.pendingDeletion.rawValue
        }
        try modelContext.save()
    }

    func updateMedicationConfiguration(
        medication: Medication,
        currentInstance: Pen?,
        ownerID: UUID
    ) throws {
        guard medication.ownerID == ownerID else {
            throw RepositoryError.ownerMismatch
        }
        try validateSchedule(medication.schedule, usageType: medication.usageType)
        let medicationID = medication.id
        let descriptor = FetchDescriptor<MedicationRecord>(
            predicate: #Predicate {
                $0.id == medicationID && $0.ownerID == ownerID && $0.deletedAt == nil
            }
        )
        guard let record = try modelContext.fetch(descriptor).first else {
            throw RepositoryError.medicationNotFound
        }
        guard
            record.catalogID == medication.catalogID,
            record.presentationID == medication.presentationID,
            record.name == medication.name,
            record.doseUnitRaw == medication.doseUnit.rawValue
        else {
            throw RepositoryError.identityMutation
        }
        record.apply(medication)

        if let currentInstance {
            try validateSchedule(currentInstance.schedule, usageType: currentInstance.usageType)
            guard
                currentInstance.ownerID == ownerID,
                currentInstance.medicationID == medicationID
            else {
                throw RepositoryError.medicationMismatch
            }
            let instanceID = currentInstance.id
            let instanceDescriptor = FetchDescriptor<PenRecord>(
                predicate: #Predicate {
                    $0.id == instanceID && $0.ownerID == ownerID && $0.deletedAt == nil
                }
            )
            guard let instanceRecord = try modelContext.fetch(instanceDescriptor).first else {
                throw RepositoryError.penNotFound
            }
            guard
                instanceRecord.catalogID == currentInstance.catalogID,
                instanceRecord.presentationID == currentInstance.presentationID,
                instanceRecord.medicationName == currentInstance.medicationName,
                instanceRecord.doseUnitRaw == currentInstance.doseUnit.rawValue
            else {
                throw RepositoryError.identityMutation
            }
            instanceRecord.apply(currentInstance)
        }
        try modelContext.save()
    }

    func finishMedication(id: UUID, ownerID: UUID, at date: Date) throws {
        let medicationDescriptor = FetchDescriptor<MedicationRecord>(
            predicate: #Predicate { $0.id == id && $0.ownerID == ownerID && $0.deletedAt == nil }
        )
        guard let medicationRecord = try modelContext.fetch(medicationDescriptor).first else {
            throw RepositoryError.medicationNotFound
        }
        let finishedMedication = try MedicationLifecyclePolicy.markingFinished(
            LocalModelMapper.medication(from: medicationRecord),
            at: date
        )
        medicationRecord.apply(finishedMedication)

        let penDescriptor = FetchDescriptor<PenRecord>(
            predicate: #Predicate {
                $0.medicationID == id && $0.ownerID == ownerID && $0.deletedAt == nil
            }
        )
        for record in try modelContext.fetch(penDescriptor) {
            let pen = try LocalModelMapper.pen(from: record)
            guard pen.lifecycleState == .active else { continue }
            record.apply(try PenLifecyclePolicy.markingFinished(pen, at: date))
        }
        try modelContext.save()
    }

    func deleteAllData(ownerID: UUID) throws {
        let logDescriptor = FetchDescriptor<DoseLogRecord>(
            predicate: #Predicate { $0.ownerID == ownerID }
        )
        let penDescriptor = FetchDescriptor<PenRecord>(
            predicate: #Predicate { $0.ownerID == ownerID }
        )
        let medicationDescriptor = FetchDescriptor<MedicationRecord>(
            predicate: #Predicate { $0.ownerID == ownerID }
        )

        let actionDescriptor = FetchDescriptor<OccurrenceActionRecord>(
            predicate: #Predicate { $0.ownerID == ownerID }
        )
        for record in try modelContext.fetch(actionDescriptor) {
            modelContext.delete(record)
        }
        for record in try modelContext.fetch(logDescriptor) {
            modelContext.delete(record)
        }
        for record in try modelContext.fetch(penDescriptor) {
            modelContext.delete(record)
        }
        for record in try modelContext.fetch(medicationDescriptor) {
            modelContext.delete(record)
        }
        try modelContext.save()
    }

    private func validateSchedule(
        _ schedule: MedicationSchedule?,
        usageType: MedicationUsageType
    ) throws {
        guard
            schedule?.isValid != false,
            usageType != .scheduled || schedule != nil,
            usageType != .asNeeded || schedule == nil
        else {
            throw RepositoryError.invalidSchedule
        }
    }

    /// V1 previously exposed a third "other/flexible" mode. Existing rows are
    /// retained and mapped deterministically: rows with a routine become Planned;
    /// rows without one become As Needed and routine notifications are disabled.
    private func migrateLegacyTrackingModes(ownerID: UUID) throws {
        let medicationDescriptor = FetchDescriptor<MedicationRecord>(
            predicate: #Predicate { $0.ownerID == ownerID && $0.deletedAt == nil }
        )
        let penDescriptor = FetchDescriptor<PenRecord>(
            predicate: #Predicate { $0.ownerID == ownerID && $0.deletedAt == nil }
        )
        var didChange = false

        for record in try modelContext.fetch(medicationDescriptor) {
            var recordChanged = false
            if record.usageTypeRaw == MedicationUsageType.other.rawValue {
                record.usageTypeRaw = record.scheduleFrequencyRaw == nil
                    ? MedicationUsageType.asNeeded.rawValue
                    : MedicationUsageType.scheduled.rawValue
                recordChanged = true
            }
            if record.usageTypeRaw == MedicationUsageType.asNeeded.rawValue,
               record.scheduleFrequencyRaw != nil
                || !record.scheduledMinutesOfDayRaw.isEmpty
                || record.scheduleWeekday != nil
                || record.reminderEnabled
                || record.alarmEnabled
                || record.alarmFrequencyRaw != nil
                || record.alarmMinuteOfDay != nil
                || record.alarmWeekday != nil {
                record.scheduleFrequencyRaw = nil
                record.scheduledMinutesOfDayRaw = ""
                record.scheduleWeekday = nil
                record.reminderEnabled = false
                record.alarmEnabled = false
                record.alarmFrequencyRaw = nil
                record.alarmMinuteOfDay = nil
                record.alarmWeekday = nil
                recordChanged = true
            }
            if recordChanged {
                record.syncStatusRaw = LocalSyncStatus.pendingUpload.rawValue
                didChange = true
            }
        }

        for record in try modelContext.fetch(penDescriptor) {
            var recordChanged = false
            if record.usageTypeRaw == MedicationUsageType.other.rawValue {
                record.usageTypeRaw = record.scheduleFrequencyRaw == nil
                    ? MedicationUsageType.asNeeded.rawValue
                    : MedicationUsageType.scheduled.rawValue
                recordChanged = true
            }
            if record.usageTypeRaw == MedicationUsageType.asNeeded.rawValue,
               record.scheduleFrequencyRaw != nil
                || !record.scheduledMinutesOfDayRaw.isEmpty
                || record.scheduleWeekday != nil {
                record.scheduleFrequencyRaw = nil
                record.scheduledMinutesOfDayRaw = ""
                record.scheduleWeekday = nil
                recordChanged = true
            }
            if recordChanged {
                record.syncStatusRaw = LocalSyncStatus.pendingUpload.rawValue
                didChange = true
            }
        }

        if didChange { try modelContext.save() }
    }
}
