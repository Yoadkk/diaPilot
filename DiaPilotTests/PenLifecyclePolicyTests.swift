import Foundation
import XCTest
@testable import DiaPilot

final class PenLifecyclePolicyTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    func testExplicitlyFinishedPenRemainsHomeVisible() throws {
        let evaluationDate = try date(2026, 8, 29)
        let finished = try PenLifecyclePolicy.markingFinished(
            makePen(openedAt: try date(2026, 8, 1)),
            at: evaluationDate
        )

        XCTAssertEqual(finished.lifecycleState, .finished)
        XCTAssertEqual(finished.homePresentationState(on: evaluationDate, calendar: calendar), .finished)
        XCTAssertTrue(finished.isVisibleOnHome(on: evaluationDate, calendar: calendar))
        XCTAssertEqual(finished.endedAt, evaluationDate)
    }

    func testDerivedExpiredPenRemainsActiveAndHomeVisible() throws {
        var pen = makePen(openedAt: try date(2026, 8, 1))
        pen.printedExpirationDate = try date(2026, 8, 20)
        let evaluationDate = try date(2026, 8, 29)

        XCTAssertEqual(pen.lifecycleState, .active)
        XCTAssertEqual(pen.homePresentationState(on: evaluationDate, calendar: calendar), .expired)
        XCTAssertTrue(pen.isVisibleOnHome(on: evaluationDate, calendar: calendar))
        XCTAssertEqual(pen.lifecycleState, .active)
    }

    func testArchivedPenIsNotHomeVisible() throws {
        let evaluationDate = try date(2026, 8, 29)
        let pen = makePen(
            state: .archived,
            openedAt: try date(2026, 8, 1),
            archivedAt: try date(2026, 8, 20)
        )

        XCTAssertEqual(pen.homePresentationState(on: evaluationDate, calendar: calendar), .archived)
        XCTAssertFalse(pen.isVisibleOnHome(on: evaluationDate, calendar: calendar))
    }

    func testReplacementArchivesFinishedPenAndPreservesHistory() throws {
        let ownerID = UUID()
        let medicationID = UUID()
        let evaluationDate = try date(2026, 8, 29)
        var finished = makePen(
            ownerID: ownerID,
            medicationID: medicationID,
            state: .finished,
            openedAt: try date(2026, 7, 1)
        )
        finished.endedAt = try date(2026, 8, 28)
        let unrelated = makePen(
            ownerID: ownerID,
            medicationID: UUID(),
            state: .finished,
            openedAt: try date(2026, 7, 1)
        )
        let replacement = makePen(
            ownerID: ownerID,
            medicationID: medicationID,
            openedAt: evaluationDate
        )

        let result = try PenLifecyclePolicy.startingReplacement(
            replacement,
            among: [finished, unrelated],
            at: evaluationDate,
            calendar: calendar
        )

        XCTAssertEqual(result.count, 3)
        XCTAssertEqual(result.first(where: { $0.id == finished.id })?.lifecycleState, .archived)
        XCTAssertEqual(result.first(where: { $0.id == finished.id })?.endedAt, finished.endedAt)
        XCTAssertEqual(result.first(where: { $0.id == unrelated.id })?.lifecycleState, .finished)
        XCTAssertEqual(result.first(where: { $0.id == replacement.id })?.lifecycleState, .active)
    }

    func testReplacementArchivesActiveDerivedExpiredPenWithoutPersistingExpiredLifecycle() throws {
        let ownerID = UUID()
        let medicationID = UUID()
        let evaluationDate = try date(2026, 8, 29)
        var previous = makePen(
            ownerID: ownerID,
            medicationID: medicationID,
            openedAt: try date(2026, 8, 1)
        )
        previous.printedExpirationDate = try date(2026, 8, 20)
        let replacement = makePen(
            ownerID: ownerID,
            medicationID: medicationID,
            openedAt: evaluationDate
        )

        XCTAssertEqual(previous.lifecycleState, .active)
        XCTAssertEqual(previous.homePresentationState(on: evaluationDate, calendar: calendar), .expired)

        let result = try PenLifecyclePolicy.startingReplacement(
            replacement,
            among: [previous],
            at: evaluationDate,
            calendar: calendar
        )

        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result.first(where: { $0.id == previous.id })?.lifecycleState, .archived)
        XCTAssertNil(result.first(where: { $0.id == previous.id })?.endedAt)
        XCTAssertEqual(result.first(where: { $0.id == replacement.id })?.lifecycleState, .active)
    }

    func testReplacementRejectsSecondUsableActivePen() throws {
        let ownerID = UUID()
        let medicationID = UUID()
        let evaluationDate = try date(2026, 8, 29)

        XCTAssertThrowsError(
            try PenLifecyclePolicy.startingReplacement(
                makePen(ownerID: ownerID, medicationID: medicationID, openedAt: evaluationDate),
                among: [makePen(ownerID: ownerID, medicationID: medicationID, openedAt: evaluationDate)],
                at: evaluationDate,
                calendar: calendar
            )
        ) { error in
            XCTAssertEqual(error as? PenLifecycleError, .activePenAlreadyExists)
        }
    }

    func testAsNeededExpirationDoesNotChangeUsageTypeOrPersistedLifecycle() throws {
        var pen = makePen(openedAt: try date(2026, 8, 1), usageType: .asNeeded)
        pen.afterOpeningLifetimeDays = 10

        XCTAssertTrue(ExpirationPolicy.isExpired(for: pen, on: try date(2026, 8, 29), calendar: calendar))
        XCTAssertEqual(pen.homePresentationState(on: try date(2026, 8, 29), calendar: calendar), .expired)
        XCTAssertEqual(pen.usageType, .asNeeded)
        XCTAssertEqual(pen.lifecycleState, .active)
    }

    private func makePen(
        ownerID: UUID = UUID(),
        medicationID: UUID = UUID(),
        state: PenLifecycleState = .active,
        openedAt: Date,
        archivedAt: Date? = nil,
        usageType: MedicationUsageType = .scheduled
    ) -> Pen {
        Pen(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medicationID,
            medicationName: "Test Medication",
            openedAt: openedAt,
            printedExpirationDate: nil,
            afterOpeningLifetimeDays: nil,
            defaultDose: 1,
            doseUnit: .units,
            schedule: nil,
            usageType: usageType,
            lifecycleState: state,
            endedAt: nil,
            archivedAt: archivedAt,
            createdAt: openedAt,
            updatedAt: openedAt
        )
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day)))
    }
}
