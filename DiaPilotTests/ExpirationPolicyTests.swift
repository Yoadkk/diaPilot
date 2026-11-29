import Foundation
import XCTest
@testable import DiaPilot

final class ExpirationPolicyTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    func testEffectiveExpirationWithOnlyAfterOpeningLifetime() throws {
        let result = ExpirationPolicy.effectiveExpiration(
            openedAt: try date(2026, 1, 1),
            printedExpirationDate: nil,
            afterOpeningLifetimeDays: 7,
            calendar: calendar
        )

        XCTAssertEqual(result, try date(2026, 1, 8))
    }

    func testEffectiveExpirationWithOnlyPrintedExpiration() throws {
        let printed = try date(2026, 2, 1)

        let result = ExpirationPolicy.effectiveExpiration(
            openedAt: try date(2026, 1, 1),
            printedExpirationDate: printed,
            afterOpeningLifetimeDays: nil,
            calendar: calendar
        )

        XCTAssertEqual(result, printed)
    }

    func testEffectiveExpirationUsesAfterOpeningDateWhenBothExistAndItIsEarlier() throws {
        let result = ExpirationPolicy.effectiveExpiration(
            openedAt: try date(2026, 1, 1),
            printedExpirationDate: try date(2026, 3, 1),
            afterOpeningLifetimeDays: 28,
            calendar: calendar
        )

        XCTAssertEqual(result, try date(2026, 1, 29))
    }

    func testEffectiveExpirationUsesPrintedDateWhenBothExistAndItIsEarlier() throws {
        let result = ExpirationPolicy.effectiveExpiration(
            openedAt: try date(2026, 1, 1),
            printedExpirationDate: try date(2026, 1, 10),
            afterOpeningLifetimeDays: 28,
            calendar: calendar
        )

        XCTAssertEqual(result, try date(2026, 1, 10))
    }

    func testEffectiveExpirationIsUnknownWhenNeitherSourceExists() throws {
        let pen = makePen(openedAt: try date(2026, 1, 1))

        XCTAssertNil(ExpirationPolicy.effectiveExpiration(for: pen, calendar: calendar))
        XCTAssertEqual(
            ExpirationPolicy.presentation(for: pen, on: try date(2026, 2, 1), calendar: calendar),
            .noKnownExpiration
        )
        XCTAssertFalse(ExpirationPolicy.isExpired(for: pen, on: try date(2026, 2, 1), calendar: calendar))
    }

    func testCalendarBoundaryBeforeOnAndAfterExpirationDate() throws {
        var pen = makePen(openedAt: try date(2026, 8, 1))
        pen.printedExpirationDate = try date(2026, 8, 29)

        XCTAssertEqual(
            ExpirationPolicy.presentation(for: pen, on: try date(2026, 8, 28, hour: 23), calendar: calendar),
            .daysRemaining(1)
        )
        XCTAssertFalse(ExpirationPolicy.isExpired(for: pen, on: try date(2026, 8, 28, hour: 23), calendar: calendar))

        XCTAssertEqual(
            ExpirationPolicy.presentation(for: pen, on: try date(2026, 8, 29, hour: 23), calendar: calendar),
            .expiresToday
        )
        XCTAssertFalse(ExpirationPolicy.isExpired(for: pen, on: try date(2026, 8, 29, hour: 23), calendar: calendar))

        XCTAssertEqual(
            ExpirationPolicy.presentation(for: pen, on: try date(2026, 8, 30), calendar: calendar),
            .expired
        )
        XCTAssertTrue(ExpirationPolicy.isExpired(for: pen, on: try date(2026, 8, 30), calendar: calendar))
    }

    func testAppClosedScenarioDerivesExpirationWithoutLifecycleMutation() throws {
        var storedPen = makePen(openedAt: try date(2026, 8, 1))
        storedPen.printedExpirationDate = try date(2026, 8, 20)
        let storedUpdatedAt = storedPen.updatedAt

        XCTAssertEqual(storedPen.lifecycleState, .active)
        XCTAssertTrue(
            ExpirationPolicy.isExpired(
                for: storedPen,
                on: try date(2026, 8, 29),
                calendar: calendar
            )
        )
        XCTAssertEqual(
            storedPen.homePresentationState(on: try date(2026, 8, 29), calendar: calendar),
            .expired
        )
        XCTAssertEqual(storedPen.lifecycleState, .active)
        XCTAssertEqual(storedPen.updatedAt, storedUpdatedAt)
    }

    func testExpirationUsesEvaluatingLocalCalendarAcrossDSTBoundary() throws {
        var localCalendar = Calendar(identifier: .gregorian)
        localCalendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let opened = try XCTUnwrap(
            localCalendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 23, minute: 30))
        )
        var pen = makePen(openedAt: opened)
        pen.afterOpeningLifetimeDays = 1

        let expiration = try XCTUnwrap(ExpirationPolicy.effectiveExpiration(for: pen, calendar: localCalendar))
        XCTAssertTrue(localCalendar.isDate(expiration, inSameDayAs: try localDate(2026, 3, 8, calendar: localCalendar)))
        XCTAssertEqual(
            ExpirationPolicy.presentation(
                for: pen,
                on: try localDate(2026, 3, 8, hour: 23, calendar: localCalendar),
                calendar: localCalendar
            ),
            .expiresToday
        )
        XCTAssertEqual(
            ExpirationPolicy.presentation(
                for: pen,
                on: try localDate(2026, 3, 9, calendar: localCalendar),
                calendar: localCalendar
            ),
            .expired
        )
    }

    func testExpirationProgressUsesEffectiveCalendarWindowAndClampsAtBoundaries() throws {
        var pen = makePen(openedAt: try date(2026, 8, 1))
        pen.afterOpeningLifetimeDays = 28

        XCTAssertEqual(
            try XCTUnwrap(ExpirationPolicy.progress(for: pen, on: try date(2026, 8, 15), calendar: calendar)),
            0.5,
            accuracy: 0.0001
        )
        XCTAssertEqual(ExpirationPolicy.progress(for: pen, on: try date(2026, 7, 1), calendar: calendar), 0)
        XCTAssertEqual(ExpirationPolicy.progress(for: pen, on: try date(2026, 9, 1), calendar: calendar), 1)

        pen.afterOpeningLifetimeDays = nil
        XCTAssertNil(ExpirationPolicy.progress(for: pen, on: try date(2026, 8, 15), calendar: calendar))
    }

    private func makePen(openedAt: Date) -> Pen {
        Pen(
            id: UUID(),
            ownerID: UUID(),
            medicationID: UUID(),
            medicationName: "Test Medication",
            openedAt: openedAt,
            printedExpirationDate: nil,
            afterOpeningLifetimeDays: nil,
            defaultDose: 1,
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

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
    }

    private func localDate(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        hour: Int = 0,
        calendar: Calendar
    ) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
    }
}
