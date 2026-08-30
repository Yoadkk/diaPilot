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
            )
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
            pen: firstPen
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
            startedAt: startedAt,
            createdAt: timestamp,
            updatedAt: timestamp
        )

        try await repository.createMedication(medication)

        let medicationRecords = try container.mainContext.fetch(FetchDescriptor<MedicationRecord>())
        XCTAssertEqual(medicationRecords.count, 1)
        XCTAssertTrue(try container.mainContext.fetch(FetchDescriptor<PenRecord>()).isEmpty)
        XCTAssertEqual(try LocalModelMapper.medication(from: XCTUnwrap(medicationRecords.first)), medication)
        XCTAssertEqual(medicationRecords.first?.startedAt, startedAt)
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

        try await repository.createMedicationWithFirstPen(medication: medication, pen: pen)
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
            try await repository.createMedication(medication)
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

        try await repository.createMedication(medication)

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
            pen: pen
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
        try await repository.createDoseLog(log)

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
        try await repository.createMedication(medication)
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
            try await repository.createDoseLog(invalidLog)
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
            pen: pen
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
                try await repository.createDoseLog(invalidLog)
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
            )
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
        try await repository.createDoseLog(log)

        try await repository.finishMedication(id: medicationID, ownerID: ownerID, at: finishDate)

        let loaded = try await repository.medicationOverviews(ownerID: ownerID, asOf: finishDate)
        let overview = try XCTUnwrap(loaded.first)
        XCTAssertEqual(overview.medication.lifecycleState, .finished)
        XCTAssertEqual(overview.medication.endedAt, finishDate)
        XCTAssertEqual(overview.currentInstance?.lifecycleState, .finished)
        XCTAssertEqual(overview.logs, [log])
    }

    private func makeStore() throws -> (ModelContainer, SwiftDataMedicationRepository) {
        let schema = Schema([MedicationRecord.self, PenRecord.self, DoseLogRecord.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        return (container, SwiftDataMedicationRepository(modelContainer: container))
    }

    private func makeMedication(id: UUID, ownerID: UUID, date: Date) -> Medication {
        Medication(
            id: id,
            ownerID: ownerID,
            name: "Test Medication",
            usageType: .scheduled,
            deliveryMethod: .pen,
            defaultDose: 10,
            doseUnit: .units,
            schedule: nil,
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
        Pen(
            id: id,
            ownerID: ownerID,
            medicationID: medicationID,
            medicationName: "Test Medication",
            openedAt: openedAt,
            printedExpirationDate: nil,
            afterOpeningLifetimeDays: nil,
            defaultDose: defaultDose,
            doseUnit: .units,
            schedule: nil,
            usageType: .scheduled,
            lifecycleState: .active,
            endedAt: nil,
            archivedAt: nil,
            createdAt: openedAt,
            updatedAt: openedAt
        )
    }
}
