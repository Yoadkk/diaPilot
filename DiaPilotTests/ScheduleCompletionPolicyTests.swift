import Foundation
import XCTest
@testable import DiaPilot

final class ScheduleCompletionPolicyTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    func testNoScheduleDoesNotInferMissingAction() throws {
        XCTAssertEqual(
            ScheduleCompletionPolicy.completion(
                schedule: nil,
                logs: [],
                on: try date(2026, 8, 30),
                calendar: calendar
            ),
            .notConfigured
        )
    }

    func testDailyScheduleReportsFactualProgressFromTodaysLogs() throws {
        let medicationID = UUID()
        let ownerID = UUID()
        let today = try date(2026, 8, 30, hour: 12)
        let logs = [
            makeLog(ownerID: ownerID, medicationID: medicationID, at: try date(2026, 8, 30, hour: 8)),
            makeLog(ownerID: ownerID, medicationID: medicationID, at: try date(2026, 8, 29, hour: 20))
        ]
        let schedule = MedicationSchedule(frequency: .daily, minutesOfDay: [480, 1200], weekday: nil)

        XCTAssertEqual(
            ScheduleCompletionPolicy.completion(schedule: schedule, logs: logs, on: today, calendar: calendar),
            .progress(completed: 1, expected: 2)
        )
    }

    func testWeeklyScheduleSeparatesNotExpectedTodayFromCompletion() throws {
        let sunday = try date(2026, 8, 30)
        let monday = try date(2026, 8, 31)
        let schedule = MedicationSchedule(frequency: .weekly, minutesOfDay: [480], weekday: 2)

        XCTAssertEqual(
            ScheduleCompletionPolicy.completion(schedule: schedule, logs: [], on: sunday, calendar: calendar),
            .notExpectedToday
        )
        XCTAssertEqual(
            ScheduleCompletionPolicy.completion(schedule: schedule, logs: [], on: monday, calendar: calendar),
            .progress(completed: 0, expected: 1)
        )
    }

    private func makeLog(ownerID: UUID, medicationID: UUID, at date: Date) -> DoseLog {
        DoseLog(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medicationID,
            medicationName: "Test",
            penID: nil,
            timestamp: date,
            amount: 1,
            unit: .tablets,
            notes: nil,
            createdAt: date,
            updatedAt: date
        )
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)))
    }
}
