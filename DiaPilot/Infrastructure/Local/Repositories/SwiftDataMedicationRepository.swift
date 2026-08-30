import Foundation
import SwiftData

enum RepositoryError: Error, Equatable {
    case medicationNotFound
    case penNotFound
    case ownerMismatch
    case medicationMismatch
    case historicalSnapshotMismatch
    case invalidSchedule
    case invalidAmount
    case incorrectDoseUnit
    case medicationNotActive
    case penNotActive
    case insufficientRemainingQuantity
}

@ModelActor
actor SwiftDataMedicationRepository: MedicationRepository {
    func medicationOverviews(ownerID: UUID, asOf date: Date) throws -> [MedicationOverview] {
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
                let instance = medicationPens
                    .sorted { $0.openedAt > $1.openedAt }
                    .first { medication.lifecycleState == .active ? $0.lifecycleState == .active : true }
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

    func homePens(ownerID: UUID, asOf date: Date) throws -> [HomePen] {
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

    func createMedication(_ medication: Medication) throws {
        try validateSchedule(medication.schedule, usageType: medication.usageType)
        modelContext.insert(MedicationRecord(medication: medication))
        try modelContext.save()
    }

    func createMedicationWithFirstPen(medication: Medication, pen: Pen) throws {
        try validateSchedule(medication.schedule, usageType: medication.usageType)
        try validateSchedule(pen.schedule, usageType: pen.usageType)
        guard medication.ownerID == pen.ownerID else {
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

    func createDoseLog(_ log: DoseLog) throws {
        guard log.amount.isFinite, log.amount > 0 else {
            throw RepositoryError.invalidAmount
        }

        let medicationID = log.medicationID
        let ownerID = log.ownerID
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

    private func validateSchedule(
        _ schedule: MedicationSchedule?,
        usageType: MedicationUsageType
    ) throws {
        guard
            schedule?.isValid != false,
            usageType != .asNeeded || schedule == nil
        else {
            throw RepositoryError.invalidSchedule
        }
    }
}
