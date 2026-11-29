import Foundation
import SwiftData
import XCTest
@testable import DiaPilot

@MainActor
final class SwiftDataMedicationRepositoryTests: XCTestCase {
    func testFinishedPenIsRetainedUntilReplacementAndHistoryIsPreserved() async throws {
        let (container, repository) = try makeStore()
        let ownerID = UUID()
        let medicationID = UUID()
        let firstPenID = UUID()
        let logID = UUID()
        let openedAt = Date(timeIntervalSince1970: 1_775_000_000)
        let replacementDate = openedAt.addingTimeInterval(86_400)

        try await repository.createMedicationWithFirstPen(
            medication: makeMedication(id: medicationID, ownerID: ownerID, date: openedAt),
            pen: makePen(
                id: firstPenID,
                ownerID: ownerID,
                medicationID: medicationID,
                openedAt: openedAt,
                defaultDose: 10
            ),
            ownerID: ownerID
        )
        container.mainContext.insert(
            DoseLogRecord(
                log: DoseLog(
                    id: logID,
                    ownerID: ownerID,
                    medicationID: medicationID,
                    medicationName: "Test Medication",
                    penID: firstPenID,
                    timestamp: openedAt,
                    amount: 12,
                    unit: .units,
                    notes: nil,
                    createdAt: openedAt,
                    updatedAt: openedAt
                )
            )
        )
        try container.mainContext.save()

        try await repository.markPenFinished(id: firstPenID, ownerID: ownerID, at: replacementDate)
        let beforeReplacement = try await repository.homePens(ownerID: ownerID, asOf: replacementDate)
        XCTAssertEqual(beforeReplacement.map(\.id), [firstPenID])
        XCTAssertEqual(beforeReplacement.first?.presentationState, .finished)

        let replacement = makePen(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medicationID,
            openedAt: replacementDate,
            defaultDose: 11
        )
        try await repository.startReplacement(replacement, ownerID: ownerID, at: replacementDate)

        let afterReplacement = try await repository.homePens(ownerID: ownerID, asOf: replacementDate)
        XCTAssertEqual(afterReplacement.map(\.id), [replacement.id])
        XCTAssertEqual(afterReplacement.first?.presentationState, .active)

        let penRecords = try container.mainContext.fetch(FetchDescriptor<PenRecord>())
        XCTAssertEqual(penRecords.count, 2)
        XCTAssertEqual(penRecords.first(where: { $0.id == firstPenID })?.lifecycleStateRaw, PenLifecycleState.archived.rawValue)
        XCTAssertEqual(penRecords.first(where: { $0.id == firstPenID })?.defaultDose, 10)
        XCTAssertEqual(penRecords.first(where: { $0.id == replacement.id })?.lifecycleStateRaw, PenLifecycleState.active.rawValue)
        XCTAssertEqual(penRecords.first(where: { $0.id == replacement.id })?.defaultDose, 11)

        let logRecords = try container.mainContext.fetch(FetchDescriptor<DoseLogRecord>())
        XCTAssertEqual(logRecords.count, 1)
        XCTAssertEqual(logRecords.first?.id, logID)
        XCTAssertEqual(logRecords.first?.penID, firstPenID)
        XCTAssertEqual(logRecords.first?.amount, 12)
    }

    func testRepositoryDerivesExpiredOnReturnWithoutPersistingItThenArchivesOnReplacement() async throws {
        let (container, repository) = try makeStore()
        let ownerID = UUID()
        let medicationID = UUID()
        let firstPenID = UUID()
        let openedAt = Date(timeIntervalSince1970: 1_775_203_200) // 2026-04-03 12:00 UTC
        let printedExpiration = openedAt.addingTimeInterval(10 * 86_400)
        let evaluationDate = openedAt.addingTimeInterval(28 * 86_400)
        var firstPen = makePen(
            id: firstPenID,
            ownerID: ownerID,
            medicationID: medicationID,
            openedAt: openedAt,
            defaultDose: 10
        )
        firstPen.printedExpirationDate = printedExpiration

        try await repository.createMedicationWithFirstPen(
            medication: makeMedication(id: medicationID, ownerID: ownerID, date: openedAt),
            pen: firstPen,
            ownerID: ownerID
        )

        let homePens = try await repository.homePens(ownerID: ownerID, asOf: evaluationDate)
        XCTAssertEqual(homePens.map(\.id), [firstPenID])
        XCTAssertEqual(homePens.first?.presentationState, .expired)
        XCTAssertEqual(homePens.first?.expirationPresentation, .expired)
        XCTAssertEqual(homePens.first?.pen.lifecycleState, .active)

        let recordAfterRead = try XCTUnwrap(
            container.mainContext.fetch(FetchDescriptor<PenRecord>()).first(where: { $0.id == firstPenID })
        )
        XCTAssertEqual(recordAfterRead.lifecycleStateRaw, PenLifecycleState.active.rawValue)
        XCTAssertEqual(recordAfterRead.updatedAt, openedAt)

        let replacement = makePen(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medicationID,
            openedAt: evaluationDate,
            defaultDose: 10
        )
        try await repository.startReplacement(replacement, ownerID: ownerID, at: evaluationDate)

        let recordsAfterReplacement = try container.mainContext.fetch(FetchDescriptor<PenRecord>())
        XCTAssertEqual(recordsAfterReplacement.count, 2)
        XCTAssertEqual(
            recordsAfterReplacement.first(where: { $0.id == firstPenID })?.lifecycleStateRaw,
            PenLifecycleState.archived.rawValue
        )
        XCTAssertEqual(
            recordsAfterReplacement.first(where: { $0.id == replacement.id })?.lifecycleStateRaw,
            PenLifecycleState.active.rawValue
        )
    }

    func testMedicationWithoutPenPersistsOralDeliveryAndMultipleDailyTimes() async throws {
        let (container, repository) = try makeStore()
        let timestamp = Date(timeIntervalSince1970: 1_778_000_000)
        let startedAt = timestamp.addingTimeInterval(-86_400)
        let medication = Medication(
            id: UUID(),
            ownerID: UUID(),
            name: "Metformin",
            usageType: .scheduled,
            deliveryMethod: .oral,
            defaultDose: 500,
            doseUnit: .milligrams,
            schedule: MedicationSchedule(
                frequency: .daily,
                minutesOfDay: [8 * 60, 20 * 60],
                weekday: nil
            ),
            reminderEnabled: true,
            startedAt: startedAt,
            createdAt: timestamp,
            updatedAt: timestamp
        )

        try await repository.createMedication(medication, ownerID: medication.ownerID)

        let medicationRecords = try container.mainContext.fetch(FetchDescriptor<MedicationRecord>())
        XCTAssertEqual(medicationRecords.count, 1)
        XCTAssertTrue(try container.mainContext.fetch(FetchDescriptor<PenRecord>()).isEmpty)
        XCTAssertEqual(try LocalModelMapper.medication(from: XCTUnwrap(medicationRecords.first)), medication)
        XCTAssertEqual(medicationRecords.first?.startedAt, startedAt)
    }

    func testMedicationAlarmPersistsEditsAndDeletionIndependentlyFromNotifications() async throws {
        let (container, repository) = try makeStore()
        let ownerID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_778_100_000)
        var medication = Medication(
            id: UUID(),
            ownerID: ownerID,
            name: "Tresiba",
            usageType: .scheduled,
            deliveryMethod: .oral,
            defaultDose: 10,
            doseUnit: .units,
            schedule: MedicationSchedule(
                frequency: .daily,
                minutesOfDay: [22 * 60],
                weekday: nil
            ),
            reminderEnabled: true,
            alarm: MedicationAlarm(
                isEnabled: true,
                schedule: MedicationSchedule(
                    frequency: .daily,
                    minutesOfDay: [22 * 60],
                    weekday: nil
                )
            ),
            createdAt: timestamp,
            updatedAt: timestamp
        )

        try await repository.createMedication(medication, ownerID: ownerID)
        var overviews = try await repository.medicationOverviews(ownerID: ownerID, asOf: timestamp)
        var loaded = try XCTUnwrap(overviews.first).medication
        XCTAssertTrue(loaded.reminderEnabled)
        XCTAssertEqual(loaded.alarm, medication.alarm)

        medication.alarm = MedicationAlarm(
            isEnabled: false,
            schedule: MedicationSchedule(
                frequency: .weekly,
                minutesOfDay: [20 * 60],
                weekday: 5
            )
        )
        medication.updatedAt = timestamp.addingTimeInterval(60)
        try await repository.updateMedicationConfiguration(
            medication: medication,
            currentInstance: nil,
            ownerID: ownerID
        )
        overviews = try await repository.medicationOverviews(ownerID: ownerID, asOf: timestamp)
        loaded = try XCTUnwrap(overviews.first).medication
        XCTAssertEqual(loaded.alarm, medication.alarm)
        XCTAssertTrue(loaded.reminderEnabled)

        medication.alarm = nil
        medication.updatedAt = timestamp.addingTimeInterval(120)
        try await repository.updateMedicationConfiguration(
            medication: medication,
            currentInstance: nil,
            ownerID: ownerID
        )
        overviews = try await repository.medicationOverviews(ownerID: ownerID, asOf: timestamp)
        loaded = try XCTUnwrap(overviews.first).medication
        XCTAssertNil(loaded.alarm)
        XCTAssertTrue(loaded.reminderEnabled)

        let record = try XCTUnwrap(container.mainContext.fetch(FetchDescriptor<MedicationRecord>()).first)
        XCTAssertFalse(record.alarmEnabled)
        XCTAssertNil(record.alarmFrequencyRaw)
        XCTAssertNil(record.alarmMinuteOfDay)
        XCTAssertNil(record.alarmWeekday)
    }

    func testPenAndDoseLogKeepHistoricalMedicationSnapshotsAfterMedicationEdit() async throws {
        let (container, repository) = try makeStore()
        let ownerID = UUID()
        let medicationID = UUID()
        let penID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_779_000_000)
        let schedule = MedicationSchedule(
            frequency: .daily,
            minutesOfDay: [8 * 60, 18 * 60],
            weekday: nil
        )
        let medication = Medication(
            id: medicationID,
            ownerID: ownerID,
            name: "Byetta",
            usageType: .scheduled,
            deliveryMethod: .pen,
            defaultDose: 5,
            doseUnit: .micrograms,
            schedule: schedule,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        let pen = Pen(
            id: penID,
            ownerID: ownerID,
            medicationID: medicationID,
            medicationName: medication.name,
            openedAt: timestamp,
            printedExpirationDate: nil,
            afterOpeningLifetimeDays: 30,
            defaultDose: medication.defaultDose,
            doseUnit: medication.doseUnit,
            schedule: schedule,
            usageType: medication.usageType,
            lifecycleState: .active,
            endedAt: nil,
            archivedAt: nil,
            createdAt: timestamp,
            updatedAt: timestamp
        )

        try await repository.createMedicationWithFirstPen(
            medication: medication,
            pen: pen,
            ownerID: ownerID
        )
        container.mainContext.insert(
            DoseLogRecord(
                log: DoseLog(
                    id: UUID(),
                    ownerID: ownerID,
                    medicationID: medicationID,
                    medicationName: medication.name,
                    penID: penID,
                    timestamp: timestamp,
                    amount: 5,
                    unit: .micrograms,
                    notes: nil,
                    createdAt: timestamp,
                    updatedAt: timestamp
                )
            )
        )

        let medicationRecord = try XCTUnwrap(
            container.mainContext.fetch(FetchDescriptor<MedicationRecord>()).first
        )
        medicationRecord.name = "Edited display name"
        medicationRecord.doseUnitRaw = DoseUnit.milligrams.rawValue
        medicationRecord.scheduledMinutesOfDayRaw = String(9 * 60)
        try container.mainContext.save()

        let storedPen = try LocalModelMapper.pen(
            from: XCTUnwrap(container.mainContext.fetch(FetchDescriptor<PenRecord>()).first)
        )
        let storedLog = LocalModelMapper.doseLog(
            from: try XCTUnwrap(container.mainContext.fetch(FetchDescriptor<DoseLogRecord>()).first)
        )

        XCTAssertEqual(storedPen.medicationName, "Byetta")
        XCTAssertEqual(storedPen.doseUnit, .micrograms)
        XCTAssertEqual(storedPen.schedule, schedule)
        XCTAssertEqual(storedLog.medicationName, "Byetta")
        XCTAssertEqual(storedLog.unit, .micrograms)
    }

    func testAsNeededMedicationRejectsAnExpectedSchedule() async throws {
        let (_, repository) = try makeStore()
        let timestamp = Date(timeIntervalSince1970: 1_780_000_000)
        let medication = Medication(
            id: UUID(),
            ownerID: UUID(),
            name: "Rapid insulin",
            usageType: .asNeeded,
            deliveryMethod: .pen,
            defaultDose: 1,
            doseUnit: .units,
            schedule: MedicationSchedule(
                frequency: .daily,
                minutesOfDay: [8 * 60],
                weekday: nil
            ),
            createdAt: timestamp,
            updatedAt: timestamp
        )

        do {
            try await repository.createMedication(medication, ownerID: medication.ownerID)
            XCTFail("Expected the repository to reject an expected schedule for as-needed use")
        } catch {
            XCTAssertEqual(error as? RepositoryError, .invalidSchedule)
        }
    }

    func testCreatingMedicationReturnsActiveOverview() async throws {
        let (_, repository) = try makeStore()
        let ownerID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_800_000_000)
        let medication = makeMedication(id: UUID(), ownerID: ownerID, date: timestamp)

        try await repository.createMedication(medication, ownerID: medication.ownerID)

        let overviews = try await repository.medicationOverviews(ownerID: ownerID, asOf: timestamp)
        XCTAssertEqual(overviews.count, 1)
        XCTAssertEqual(overviews.first?.medication, medication)
        XCTAssertEqual(overviews.first?.medication.lifecycleState, .active)
        XCTAssertNil(overviews.first?.currentInstance)
    }

    func testLoggingPersistsCorrectUnitAndDecrementsTrackedQuantity() async throws {
        let (_, repository) = try makeStore()
        let ownerID = UUID()
        let medicationID = UUID()
        let penID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_801_000_000)
        var pen = makePen(
            id: penID,
            ownerID: ownerID,
            medicationID: medicationID,
            openedAt: timestamp,
            defaultDose: 4
        )
        pen.initialQuantity = 20
        pen.remainingQuantity = 20
        try await repository.createMedicationWithFirstPen(
            medication: makeMedication(id: medicationID, ownerID: ownerID, date: timestamp),
            pen: pen,
            ownerID: ownerID
        )

        let log = DoseLog(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medicationID,
            medicationName: "Test Medication",
            penID: penID,
            timestamp: timestamp,
            amount: 4,
            unit: .units,
            notes: nil,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        try await repository.createDoseLog(log, ownerID: ownerID)

        let loaded = try await repository.medicationOverviews(ownerID: ownerID, asOf: timestamp)
        let overview = try XCTUnwrap(loaded.first)
        XCTAssertEqual(overview.logs, [log])
        XCTAssertEqual(overview.logs.first?.unit, .units)
        XCTAssertEqual(overview.currentInstance?.remainingQuantity, 16)
    }

    func testLoggingRejectsIncorrectUnitWithoutWritingLog() async throws {
        let (container, repository) = try makeStore()
        let ownerID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_802_000_000)
        let medication = Medication(
            id: UUID(),
            ownerID: ownerID,
            name: "Metformin",
            usageType: .other,
            deliveryMethod: .oral,
            defaultDose: 1,
            doseUnit: .tablets,
            schedule: nil,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        try await repository.createMedication(medication, ownerID: medication.ownerID)
        let invalidLog = DoseLog(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medication.id,
            medicationName: medication.name,
            penID: nil,
            timestamp: timestamp,
            amount: 500,
            unit: .milligrams,
            notes: nil,
            createdAt: timestamp,
            updatedAt: timestamp
        )

        do {
            try await repository.createDoseLog(invalidLog, ownerID: ownerID)
            XCTFail("Expected unit validation")
        } catch {
            XCTAssertEqual(error as? RepositoryError, .incorrectDoseUnit)
        }
        XCTAssertTrue(try container.mainContext.fetch(FetchDescriptor<DoseLogRecord>()).isEmpty)
    }

    func testInvalidAndExcessiveQuantitiesCannotCorruptState() async throws {
        let (container, repository) = try makeStore()
        let ownerID = UUID()
        let medicationID = UUID()
        let penID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_803_000_000)
        var pen = makePen(
            id: penID,
            ownerID: ownerID,
            medicationID: medicationID,
            openedAt: timestamp,
            defaultDose: 2
        )
        pen.initialQuantity = 5
        pen.remainingQuantity = 5
        try await repository.createMedicationWithFirstPen(
            medication: makeMedication(id: medicationID, ownerID: ownerID, date: timestamp),
            pen: pen,
            ownerID: ownerID
        )

        for (amount, expectedError) in [(-1.0, RepositoryError.invalidAmount), (6.0, .insufficientRemainingQuantity)] {
            let invalidLog = DoseLog(
                id: UUID(),
                ownerID: ownerID,
                medicationID: medicationID,
                medicationName: "Test Medication",
                penID: penID,
                timestamp: timestamp,
                amount: amount,
                unit: .units,
                notes: nil,
                createdAt: timestamp,
                updatedAt: timestamp
            )
            do {
                try await repository.createDoseLog(invalidLog, ownerID: ownerID)
                XCTFail("Expected quantity validation")
            } catch {
                XCTAssertEqual(error as? RepositoryError, expectedError)
            }
        }

        XCTAssertTrue(try container.mainContext.fetch(FetchDescriptor<DoseLogRecord>()).isEmpty)
        let storedPen = try XCTUnwrap(container.mainContext.fetch(FetchDescriptor<PenRecord>()).first)
        XCTAssertEqual(storedPen.remainingQuantity, 5)
    }

    func testFinishingMedicationMovesItToHistoryAndPreservesLogs() async throws {
        let (_, repository) = try makeStore()
        let ownerID = UUID()
        let medicationID = UUID()
        let penID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_804_000_000)
        let finishDate = timestamp.addingTimeInterval(3_600)
        try await repository.createMedicationWithFirstPen(
            medication: makeMedication(id: medicationID, ownerID: ownerID, date: timestamp),
            pen: makePen(
                id: penID,
                ownerID: ownerID,
                medicationID: medicationID,
                openedAt: timestamp,
                defaultDose: 2
            ),
            ownerID: ownerID
        )
        let log = DoseLog(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medicationID,
            medicationName: "Test Medication",
            penID: penID,
            timestamp: timestamp,
            amount: 2,
            unit: .units,
            notes: "Recorded",
            createdAt: timestamp,
            updatedAt: timestamp
        )
        try await repository.createDoseLog(log, ownerID: ownerID)

        try await repository.finishMedication(id: medicationID, ownerID: ownerID, at: finishDate)

        let loaded = try await repository.medicationOverviews(ownerID: ownerID, asOf: finishDate)
        let overview = try XCTUnwrap(loaded.first)
        XCTAssertEqual(overview.medication.lifecycleState, .finished)
        XCTAssertEqual(overview.medication.endedAt, finishDate)
        XCTAssertEqual(overview.currentInstance?.lifecycleState, .finished)
        XCTAssertEqual(overview.logs, [log])
    }

    func testVariableDoseLogKeepsConfiguredDefaultAndExactInstanceIdentity() async throws {
        let (_, repository) = try makeStore()
        let ownerID = UUID()
        let medicationID = UUID()
        let instanceID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_805_000_000)
        var medication = makeMedication(id: medicationID, ownerID: ownerID, date: timestamp)
        medication.defaultDose = 12
        medication.catalogID = "MED-0017"
        medication.presentationID = "MED-0017::lantus_solostar"
        medication.presentationName = "SoloStar pen"
        var instance = makePen(
            id: instanceID,
            ownerID: ownerID,
            medicationID: medicationID,
            openedAt: timestamp,
            defaultDose: 12
        )
        instance.catalogID = medication.catalogID
        instance.presentationID = medication.presentationID
        instance.presentationName = medication.presentationName
        try await repository.createMedicationWithFirstPen(
            medication: medication,
            pen: instance,
            ownerID: ownerID
        )

        let oneOffLog = DoseLog(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medicationID,
            medicationName: medication.name,
            penID: instanceID,
            timestamp: timestamp,
            amount: 7,
            unit: .units,
            notes: "One-off amount",
            createdAt: timestamp,
            updatedAt: timestamp
        )
        try await repository.createDoseLog(oneOffLog, ownerID: ownerID)

        let loadedOverviews = try await repository.medicationOverviews(ownerID: ownerID, asOf: timestamp)
        let overview = try XCTUnwrap(loadedOverviews.first)
        XCTAssertEqual(overview.medication.defaultDose, 12)
        XCTAssertEqual(overview.currentInstance?.defaultDose, 12)
        XCTAssertEqual(overview.logs.first?.amount, 7)
        XCTAssertEqual(overview.logs.first?.penID, instanceID)
        XCTAssertEqual(overview.medication.presentationID, "MED-0017::lantus_solostar")
    }

    func testReplacementHistoryRetainsPresentationSnapshotAndInstanceLogs() async throws {
        let (_, repository) = try makeStore()
        let ownerID = UUID()
        let medicationID = UUID()
        let oldInstanceID = UUID()
        let openedAt = Date(timeIntervalSince1970: 1_806_000_000)
        let replacementDate = openedAt.addingTimeInterval(86_400)
        var medication = makeMedication(id: medicationID, ownerID: ownerID, date: openedAt)
        medication.catalogID = "MED-0017"
        medication.presentationID = "MED-0017::lantus_solostar"
        medication.presentationName = "SoloStar pen"
        medication.strength = "U-100"
        var oldInstance = makePen(
            id: oldInstanceID,
            ownerID: ownerID,
            medicationID: medicationID,
            openedAt: openedAt,
            defaultDose: 10
        )
        oldInstance.catalogID = medication.catalogID
        oldInstance.presentationID = medication.presentationID
        oldInstance.presentationName = medication.presentationName
        oldInstance.strength = medication.strength
        try await repository.createMedicationWithFirstPen(
            medication: medication,
            pen: oldInstance,
            ownerID: ownerID
        )
        let historicalLog = DoseLog(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medicationID,
            medicationName: medication.name,
            penID: oldInstanceID,
            timestamp: openedAt,
            amount: 9,
            unit: .units,
            notes: nil,
            createdAt: openedAt,
            updatedAt: openedAt
        )
        try await repository.createDoseLog(historicalLog, ownerID: ownerID)
        try await repository.markPenFinished(id: oldInstanceID, ownerID: ownerID, at: replacementDate)

        var replacement = makePen(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medicationID,
            openedAt: replacementDate,
            defaultDose: 10
        )
        replacement.catalogID = medication.catalogID
        replacement.presentationID = medication.presentationID
        replacement.presentationName = medication.presentationName
        replacement.strength = medication.strength
        try await repository.startReplacement(replacement, ownerID: ownerID, at: replacementDate)

        let instances = try await repository.medicationInstanceOverviews(
            ownerID: ownerID,
            asOf: replacementDate
        )
        XCTAssertEqual(instances.count, 2)
        let historical = try XCTUnwrap(instances.first { $0.id == oldInstanceID })
        XCTAssertEqual(historical.instance.lifecycleState, .archived)
        XCTAssertEqual(historical.instance.presentationID, "MED-0017::lantus_solostar")
        XCTAssertEqual(historical.logs, [historicalLog])
        let active = try XCTUnwrap(instances.first { $0.id == replacement.id })
        XCTAssertEqual(active.instance.lifecycleState, .active)
        XCTAssertTrue(active.logs.isEmpty)
        XCTAssertNotEqual(active.id, historical.id)
    }

    func testConfigurationEditUpdatesOnlyNonIdentityFields() async throws {
        let (_, repository) = try makeStore()
        let ownerID = UUID()
        let medicationID = UUID()
        let instanceID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_807_000_000)
        var medication = makeMedication(id: medicationID, ownerID: ownerID, date: timestamp)
        medication.catalogID = "MED-0017"
        medication.presentationID = "MED-0017::lantus_solostar"
        medication.presentationName = "SoloStar pen"
        var instance = makePen(
            id: instanceID,
            ownerID: ownerID,
            medicationID: medicationID,
            openedAt: timestamp,
            defaultDose: 10
        )
        instance.catalogID = medication.catalogID
        instance.presentationID = medication.presentationID
        instance.presentationName = medication.presentationName
        try await repository.createMedicationWithFirstPen(
            medication: medication,
            pen: instance,
            ownerID: ownerID
        )

        medication.defaultDose = 14
        medication.notes = "Keep refrigerated before opening"
        medication.updatedAt = timestamp.addingTimeInterval(60)
        instance.defaultDose = 14
        instance.printedExpirationDate = timestamp.addingTimeInterval(30 * 86_400)
        instance.updatedAt = medication.updatedAt
        try await repository.updateMedicationConfiguration(
            medication: medication,
            currentInstance: instance,
            ownerID: ownerID
        )

        let loadedOverviews = try await repository.medicationOverviews(ownerID: ownerID, asOf: timestamp)
        let loaded = try XCTUnwrap(loadedOverviews.first)
        XCTAssertEqual(loaded.medication.defaultDose, 14)
        XCTAssertEqual(loaded.medication.notes, "Keep refrigerated before opening")
        XCTAssertEqual(loaded.medication.presentationID, "MED-0017::lantus_solostar")
        XCTAssertEqual(loaded.currentInstance?.defaultDose, 14)
        XCTAssertEqual(loaded.currentInstance?.presentationID, "MED-0017::lantus_solostar")

        var invalidIdentity = medication
        invalidIdentity.presentationID = "MED-0017::lantus_vial"
        do {
            try await repository.updateMedicationConfiguration(
                medication: invalidIdentity,
                currentInstance: instance,
                ownerID: ownerID
            )
            XCTFail("Expected catalog identity mutation to be rejected")
        } catch {
            XCTAssertEqual(error as? RepositoryError, .identityMutation)
        }
    }

    func testDeletingArchivedPenRemovesPenAndPreservesUnlinkedDoseHistory() async throws {
        let (container, repository) = try makeStore()
        let ownerID = UUID()
        let medicationID = UUID()
        let archivedPenID = UUID()
        let openedAt = Date(timeIntervalSince1970: 1_808_000_000)
        let replacementDate = openedAt.addingTimeInterval(86_400)
        try await repository.createMedicationWithFirstPen(
            medication: makeMedication(id: medicationID, ownerID: ownerID, date: openedAt),
            pen: makePen(
                id: archivedPenID,
                ownerID: ownerID,
                medicationID: medicationID,
                openedAt: openedAt,
                defaultDose: 10
            ),
            ownerID: ownerID
        )
        let log = DoseLog(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medicationID,
            medicationName: "Test Medication",
            penID: archivedPenID,
            timestamp: openedAt,
            amount: 3,
            unit: .units,
            notes: nil,
            createdAt: openedAt,
            updatedAt: openedAt
        )
        try await repository.createDoseLog(log, ownerID: ownerID)
        try await repository.markPenFinished(id: archivedPenID, ownerID: ownerID, at: replacementDate)
        try await repository.startReplacement(
            makePen(
                id: UUID(),
                ownerID: ownerID,
                medicationID: medicationID,
                openedAt: replacementDate,
                defaultDose: 10
            ),
            ownerID: ownerID,
            at: replacementDate
        )

        try await repository.deleteArchivedPen(
            id: archivedPenID,
            ownerID: ownerID,
            at: replacementDate.addingTimeInterval(60)
        )

        let penRecord = try XCTUnwrap(
            container.mainContext.fetch(FetchDescriptor<PenRecord>()).first { $0.id == archivedPenID }
        )
        XCTAssertEqual(penRecord.deletedAt, replacementDate.addingTimeInterval(60))
        XCTAssertEqual(penRecord.syncStatusRaw, LocalSyncStatus.pendingDeletion.rawValue)
        let logRecord = try XCTUnwrap(
            container.mainContext.fetch(FetchDescriptor<DoseLogRecord>()).first { $0.id == log.id }
        )
        XCTAssertNil(logRecord.penID)
        let overviews = try await repository.medicationOverviews(
            ownerID: ownerID,
            asOf: replacementDate
        )
        let overview = try XCTUnwrap(overviews.first)
        XCTAssertEqual(overview.logs.map(\.id), [log.id])
        let instances = try await repository.medicationInstanceOverviews(
            ownerID: ownerID,
            asOf: replacementDate
        )
        XCTAssertFalse(
            instances.contains { $0.id == archivedPenID }
        )
    }

    func testDeletingNonArchivedPenIsRejectedWithoutChangingData() async throws {
        let (container, repository) = try makeStore()
        let ownerID = UUID()
        let medicationID = UUID()
        let activePenID = UUID()
        let openedAt = Date(timeIntervalSince1970: 1_809_000_000)
        try await repository.createMedicationWithFirstPen(
            medication: makeMedication(id: medicationID, ownerID: ownerID, date: openedAt),
            pen: makePen(
                id: activePenID,
                ownerID: ownerID,
                medicationID: medicationID,
                openedAt: openedAt,
                defaultDose: 10
            ),
            ownerID: ownerID
        )

        do {
            try await repository.deleteArchivedPen(id: activePenID, ownerID: ownerID, at: openedAt)
            XCTFail("Expected active pen deletion to be rejected")
        } catch {
            XCTAssertEqual(error as? RepositoryError, .penNotArchived)
        }

        XCTAssertEqual(try container.mainContext.fetch(FetchDescriptor<PenRecord>()).map(\.id), [activePenID])
    }

    func testCreateAPIsRejectRecordsClaimingAnotherOwner() async throws {
        let (container, repository) = try makeStore()
        let ownerA = UUID()
        let ownerB = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_810_000_000)
        let medication = makeMedication(id: UUID(), ownerID: ownerB, date: timestamp)

        do {
            try await repository.createMedication(medication, ownerID: ownerA)
            XCTFail("Expected owner spoofing to be rejected")
        } catch {
            XCTAssertEqual(error as? RepositoryError, .ownerMismatch)
        }

        XCTAssertTrue(try container.mainContext.fetch(FetchDescriptor<MedicationRecord>()).isEmpty)
    }

    func testLegacyOtherTrackingModesMigrateWithoutDeletingRecords() async throws {
        let (container, repository) = try makeStore()
        let ownerID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_811_000_000)
        let daily = MedicationSchedule(frequency: .daily, minutesOfDay: [8 * 60], weekday: nil)
        let priority = MedicationAlarm(isEnabled: true, schedule: daily)
        let plannedID = UUID()
        let asNeededID = UUID()
        let planned = Medication(
            id: plannedID,
            ownerID: ownerID,
            name: "Legacy planned",
            usageType: .other,
            deliveryMethod: .oral,
            defaultDose: 1,
            doseUnit: .tablets,
            schedule: daily,
            reminderEnabled: true,
            alarm: priority,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        let asNeeded = Medication(
            id: asNeededID,
            ownerID: ownerID,
            name: "Legacy flexible",
            usageType: .other,
            deliveryMethod: .oral,
            defaultDose: 1,
            doseUnit: .tablets,
            schedule: nil,
            reminderEnabled: true,
            alarm: priority,
            createdAt: timestamp,
            updatedAt: timestamp
        )
        container.mainContext.insert(MedicationRecord(medication: planned, syncStatus: .synced))
        container.mainContext.insert(MedicationRecord(medication: asNeeded, syncStatus: .synced))
        try container.mainContext.save()

        let loaded = try await repository.medicationOverviews(ownerID: ownerID, asOf: timestamp)

        XCTAssertEqual(loaded.count, 2)
        XCTAssertEqual(loaded.first { $0.id == plannedID }?.medication.usageType, .scheduled)
        XCTAssertEqual(loaded.first { $0.id == asNeededID }?.medication.usageType, .asNeeded)
        XCTAssertEqual(loaded.first { $0.id == asNeededID }?.medication.reminderEnabled, false)
        XCTAssertNil(loaded.first { $0.id == asNeededID }?.medication.alarm)
        let records = try container.mainContext.fetch(FetchDescriptor<MedicationRecord>())
        XCTAssertEqual(records.count, 2)
        XCTAssertTrue(records.allSatisfy { $0.syncStatusRaw == LocalSyncStatus.pendingUpload.rawValue })
    }

    func testEditingDoseLogPersistsMultilineNotesTimestampAndSyncState() async throws {
        let (container, repository) = try makeStore()
        let ownerID = UUID()
        let medicationID = UUID()
        let timestamp = Date(timeIntervalSince1970: 1_812_000_000)
        try await repository.createMedication(
            makeMedication(id: medicationID, ownerID: ownerID, date: timestamp),
            ownerID: ownerID
        )
        let log = DoseLog(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medicationID,
            medicationName: "Test Medication",
            penID: nil,
            timestamp: timestamp,
            amount: 4,
            unit: .units,
            notes: "Lunch correction",
            createdAt: timestamp,
            updatedAt: timestamp
        )
        try await repository.createDoseLog(log, ownerID: ownerID)
        var edited = log
        edited.timestamp = timestamp.addingTimeInterval(90)
        edited.notes = "Lunch correction\nAfter a long walk"
        edited.updatedAt = timestamp.addingTimeInterval(120)

        try await repository.updateDoseLog(edited, ownerID: ownerID)

        let loaded = try await repository.medicationOverviews(ownerID: ownerID, asOf: edited.updatedAt)
        XCTAssertEqual(loaded.first?.logs.first?.notes, "Lunch correction\nAfter a long walk")
        XCTAssertEqual(loaded.first?.logs.first?.timestamp, edited.timestamp)
        let record = try XCTUnwrap(
            container.mainContext.fetch(FetchDescriptor<DoseLogRecord>()).first { $0.id == log.id }
        )
        XCTAssertEqual(record.notes, edited.notes)
        XCTAssertEqual(record.syncStatusRaw, LocalSyncStatus.pendingUpload.rawValue)
    }

    func testDeleteAllDataRemovesOnlyTheRequestedOwner() async throws {
        let (container, repository) = try makeStore()
        let ownerA = UUID()
        let ownerB = UUID()
        let date = Date(timeIntervalSince1970: 1_820_000_000)
        let medicationA = makeMedication(id: UUID(), ownerID: ownerA, date: date)
        let medicationB = makeMedication(id: UUID(), ownerID: ownerB, date: date)
        try await repository.createMedication(medicationA, ownerID: ownerA)
        try await repository.createMedication(medicationB, ownerID: ownerB)
        try await repository.createDoseLog(
            DoseLog(
                id: UUID(),
                ownerID: ownerA,
                medicationID: medicationA.id,
                medicationName: medicationA.name,
                penID: nil,
                timestamp: date,
                amount: 1,
                unit: medicationA.doseUnit,
                notes: "Delete with account",
                createdAt: date,
                updatedAt: date
            ),
            ownerID: ownerA
        )

        try await repository.deleteAllData(ownerID: ownerA)

        let medications = try container.mainContext.fetch(FetchDescriptor<MedicationRecord>())
        let logs = try container.mainContext.fetch(FetchDescriptor<DoseLogRecord>())
        XCTAssertEqual(medications.map(\.ownerID), [ownerB])
        XCTAssertTrue(logs.isEmpty)
    }

    func testOccurrenceActionsUpsertPerOccurrenceAndStayOwnerScoped() async throws {
        let (_, repository) = try makeStore()
        let ownerA = UUID()
        let ownerB = UUID()
        let date = Date(timeIntervalSince1970: 1_780_000_000)
        let medication = makeMedication(id: UUID(), ownerID: ownerA, date: date)
        try await repository.createMedication(medication, ownerID: ownerA)
        let occurrence = DoseOccurrence(
            medicationID: medication.id,
            scheduledAt: date.addingTimeInterval(3600),
            dayKey: "2026-05-28",
            minuteOfDay: 480
        )
        func action(_ kind: OccurrenceActionKind, at time: Date) -> OccurrenceAction {
            OccurrenceAction(
                id: UUID(),
                ownerID: ownerA,
                medicationID: medication.id,
                occurrenceKey: occurrence.key,
                scheduledAt: occurrence.scheduledAt,
                kind: kind,
                snoozedUntil: kind == .snoozed ? time.addingTimeInterval(600) : nil,
                createdAt: time,
                updatedAt: time
            )
        }

        try await repository.saveOccurrenceAction(action(.snoozed, at: date), ownerID: ownerA)
        try await repository.saveOccurrenceAction(action(.snoozed, at: date.addingTimeInterval(60)), ownerID: ownerA)
        try await repository.saveOccurrenceAction(action(.skipped, at: date.addingTimeInterval(120)), ownerID: ownerA)

        let saved = try await repository.occurrenceActions(ownerID: ownerA, since: .distantPast)
        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(saved.first?.kind, .skipped)
        XCTAssertNil(saved.first?.snoozedUntil)
        let otherOwnerActions = try await repository.occurrenceActions(ownerID: ownerB, since: .distantPast)
        XCTAssertTrue(otherOwnerActions.isEmpty)

        do {
            var foreign = action(.skipped, at: date)
            foreign = OccurrenceAction(
                id: foreign.id,
                ownerID: ownerB,
                medicationID: foreign.medicationID,
                occurrenceKey: foreign.occurrenceKey,
                scheduledAt: foreign.scheduledAt,
                kind: foreign.kind,
                snoozedUntil: nil,
                createdAt: date,
                updatedAt: date
            )
            try await repository.saveOccurrenceAction(foreign, ownerID: ownerB)
            XCTFail("Another owner must not attach actions to this owner's medication")
        } catch {
            XCTAssertEqual(error as? RepositoryError, .medicationNotFound)
        }

        try await repository.removeOccurrenceAction(occurrenceKey: occurrence.key, ownerID: ownerA, at: date.addingTimeInterval(180))
        let afterRemoval = try await repository.occurrenceActions(ownerID: ownerA, since: .distantPast)
        XCTAssertTrue(afterRemoval.isEmpty)

        try await repository.saveOccurrenceAction(action(.skipped, at: date.addingTimeInterval(240)), ownerID: ownerA)
        let restored = try await repository.occurrenceActions(ownerID: ownerA, since: .distantPast)
        XCTAssertEqual(restored.count, 1, "A removed action can be recorded again without duplicates")

        try await repository.deleteAllData(ownerID: ownerA)
        let afterDeletion = try await repository.occurrenceActions(ownerID: ownerA, since: .distantPast)
        XCTAssertTrue(afterDeletion.isEmpty)
    }

    func testDeletingDoseLogSoftDeletesAndRestoresTrackedQuantity() async throws {
        let (container, repository) = try makeStore()
        let ownerID = UUID()
        let date = Date(timeIntervalSince1970: 1_780_000_000)
        let medication = makeMedication(id: UUID(), ownerID: ownerID, date: date)
        var pen = makePen(id: UUID(), ownerID: ownerID, medicationID: medication.id, openedAt: date, defaultDose: 10)
        pen.initialQuantity = 300
        pen.remainingQuantity = 300
        try await repository.createMedicationWithFirstPen(medication: medication, pen: pen, ownerID: ownerID)
        let log = DoseLog(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medication.id,
            medicationName: medication.name,
            penID: pen.id,
            timestamp: date.addingTimeInterval(60),
            amount: 12,
            unit: .units,
            notes: nil,
            createdAt: date.addingTimeInterval(60),
            updatedAt: date.addingTimeInterval(60)
        )
        try await repository.createDoseLog(log, ownerID: ownerID)

        do {
            try await repository.deleteDoseLog(id: log.id, ownerID: UUID(), at: date.addingTimeInterval(120))
            XCTFail("Another owner must not delete this record")
        } catch {
            XCTAssertEqual(error as? RepositoryError, .doseLogNotFound)
        }
        try await repository.deleteDoseLog(id: log.id, ownerID: ownerID, at: date.addingTimeInterval(120))

        let overviews = try await repository.medicationOverviews(ownerID: ownerID, asOf: date)
        let overview = try XCTUnwrap(overviews.first)
        XCTAssertTrue(overview.logs.isEmpty)
        XCTAssertEqual(overview.currentInstance?.remainingQuantity, 300)
        let record = try XCTUnwrap(
            container.mainContext.fetch(FetchDescriptor<DoseLogRecord>()).first { $0.id == log.id }
        )
        XCTAssertNotNil(record.deletedAt, "Records are soft-deleted so a later sync can propagate the removal")
        XCTAssertEqual(record.syncStatusRaw, LocalSyncStatus.pendingDeletion.rawValue)
    }

    private func makeStore() throws -> (ModelContainer, SwiftDataMedicationRepository) {
        let schema = Schema([MedicationRecord.self, PenRecord.self, DoseLogRecord.self, OccurrenceActionRecord.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        return (container, SwiftDataMedicationRepository(modelContainer: container))
    }

    private func makeMedication(id: UUID, ownerID: UUID, date: Date) -> Medication {
        let schedule = MedicationSchedule(frequency: .daily, minutesOfDay: [8 * 60], weekday: nil)
        return Medication(
            id: id,
            ownerID: ownerID,
            name: "Test Medication",
            usageType: .scheduled,
            deliveryMethod: .pen,
            defaultDose: 10,
            doseUnit: .units,
            schedule: schedule,
            createdAt: date,
            updatedAt: date
        )
    }

    private func makePen(
        id: UUID,
        ownerID: UUID,
        medicationID: UUID,
        openedAt: Date,
        defaultDose: Double
    ) -> Pen {
        let schedule = MedicationSchedule(frequency: .daily, minutesOfDay: [8 * 60], weekday: nil)
        return Pen(
            id: id,
            ownerID: ownerID,
            medicationID: medicationID,
            medicationName: "Test Medication",
            openedAt: openedAt,
            printedExpirationDate: nil,
            afterOpeningLifetimeDays: nil,
            defaultDose: defaultDose,
            doseUnit: .units,
            schedule: schedule,
            usageType: .scheduled,
            lifecycleState: .active,
            endedAt: nil,
            archivedAt: nil,
            createdAt: openedAt,
            updatedAt: openedAt
        )
    }
}
