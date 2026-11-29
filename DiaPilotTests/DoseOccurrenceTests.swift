import XCTest
@testable import DiaPilot

final class DoseOccurrenceTests: XCTestCase {
    private let utc = Fixture.calendar()

    func testDailyScheduleProducesEachLocalTimeEveryDay() {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60, 20 * 60))
        let interval = DateInterval(start: Fixture.date(2026, 5, 1), end: Fixture.date(2026, 5, 4))

        let occurrences = DoseOccurrencePlanner.occurrences(for: medication, in: interval, calendar: utc)

        XCTAssertEqual(occurrences.count, 6)
        XCTAssertEqual(occurrences.map(\.dayKey), ["2026-05-01", "2026-05-01", "2026-05-02", "2026-05-02", "2026-05-03", "2026-05-03"])
        XCTAssertEqual(occurrences.first?.scheduledAt, Fixture.date(2026, 5, 1, 8))
        XCTAssertEqual(occurrences.last?.scheduledAt, Fixture.date(2026, 5, 3, 20))
    }

    func testWeeklyScheduleOnlyProducesMatchingWeekday() {
        // 2026-05-07 is a Thursday (weekday 5).
        let medication = Fixture.medication(schedule: Fixture.weekly(weekday: 5, 9 * 60))
        let interval = DateInterval(start: Fixture.date(2026, 5, 1), end: Fixture.date(2026, 5, 22))

        let occurrences = DoseOccurrencePlanner.occurrences(for: medication, in: interval, calendar: utc)

        XCTAssertEqual(occurrences.map(\.dayKey), ["2026-05-07", "2026-05-14", "2026-05-21"])
        XCTAssertTrue(occurrences.allSatisfy { utc.component(.weekday, from: $0.scheduledAt) == 5 })
    }

    func testAsNeededAndInvalidSchedulesProduceNoOccurrences() {
        let interval = DateInterval(start: Fixture.date(2026, 5, 1), end: Fixture.date(2026, 5, 8))
        let asNeeded = Fixture.medication(schedule: nil)
        let invalid = Fixture.medication(schedule: MedicationSchedule(frequency: .weekly, minutesOfDay: [60], weekday: nil))

        XCTAssertTrue(DoseOccurrencePlanner.occurrences(for: asNeeded, in: interval, calendar: utc).isEmpty)
        XCTAssertTrue(DoseOccurrencePlanner.occurrences(for: invalid, in: interval, calendar: utc).isEmpty)
    }

    func testOccurrencesStartWhenMedicationWasAddedAndStopWhenFinished() {
        let medication = Fixture.medication(
            schedule: Fixture.daily(8 * 60),
            createdAt: Fixture.date(2026, 5, 3, 12),
            lifecycleState: .finished,
            endedAt: Fixture.date(2026, 5, 6, 7)
        )
        let interval = DateInterval(start: Fixture.date(2026, 5, 1), end: Fixture.date(2026, 5, 10))

        let occurrences = DoseOccurrencePlanner.occurrences(for: medication, in: interval, calendar: utc)

        // 3 May 08:00 is before the medication was added; 6 May 08:00 is after it was finished.
        XCTAssertEqual(occurrences.map(\.dayKey), ["2026-05-04", "2026-05-05"])
    }

    func testSpringForwardKeepsLocalClockTimeAndResolvesNonexistentTime() {
        let newYork = Fixture.calendar("America/New_York")
        // 8 March 2026: clocks jump from 02:00 to 03:00 in New York.
        let medication = Fixture.medication(
            schedule: Fixture.daily(8 * 60, 2 * 60 + 30),
            createdAt: Fixture.date(2026, 1, 1, calendar: newYork)
        )
        let interval = DateInterval(
            start: Fixture.date(2026, 3, 7, calendar: newYork),
            end: Fixture.date(2026, 3, 10, calendar: newYork)
        )

        let occurrences = DoseOccurrencePlanner.occurrences(for: medication, in: interval, calendar: newYork)
        let eightAM = occurrences.filter { $0.minuteOfDay == 8 * 60 }

        XCTAssertEqual(eightAM.map { newYork.component(.hour, from: $0.scheduledAt) }, [8, 8, 8])
        // The 07:00→08:00 gap across the change is 23 hours, not a fixed 24-hour interval.
        XCTAssertEqual(eightAM[1].scheduledAt.timeIntervalSince(eightAM[0].scheduledAt), 23 * 60 * 60)
        let gapDay = occurrences.first { $0.dayKey == "2026-03-08" && $0.minuteOfDay == 150 }
        XCTAssertNotNil(gapDay, "A time inside the skipped hour must still produce exactly one occurrence")
        XCTAssertEqual(occurrences.filter { $0.dayKey == "2026-03-08" }.count, 2)
    }

    func testFallBackProducesOneOccurrenceForRepeatedTime() {
        let newYork = Fixture.calendar("America/New_York")
        // 1 November 2026: 01:00–02:00 happens twice in New York.
        let medication = Fixture.medication(
            schedule: Fixture.daily(90),
            createdAt: Fixture.date(2026, 1, 1, calendar: newYork)
        )
        let interval = DateInterval(
            start: Fixture.date(2026, 11, 1, calendar: newYork),
            end: Fixture.date(2026, 11, 2, calendar: newYork)
        )

        let occurrences = DoseOccurrencePlanner.occurrences(for: medication, in: interval, calendar: newYork)

        XCTAssertEqual(occurrences.count, 1)
        XCTAssertEqual(newYork.component(.hour, from: occurrences[0].scheduledAt), 1)
        XCTAssertEqual(newYork.component(.minute, from: occurrences[0].scheduledAt), 30)
    }

    func testOccurrenceIdentityFollowsLocalClockTimeAcrossTimeZones() {
        let newYork = Fixture.calendar("America/New_York")
        let losAngeles = Fixture.calendar("America/Los_Angeles")
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60))

        let east = DoseOccurrencePlanner.occurrences(
            for: medication,
            in: DateInterval(start: Fixture.date(2026, 6, 1, calendar: newYork), end: Fixture.date(2026, 6, 2, calendar: newYork)),
            calendar: newYork
        )
        let west = DoseOccurrencePlanner.occurrences(
            for: medication,
            in: DateInterval(start: Fixture.date(2026, 6, 1, calendar: losAngeles), end: Fixture.date(2026, 6, 2, calendar: losAngeles)),
            calendar: losAngeles
        )

        XCTAssertEqual(east.map(\.key), west.map(\.key))
        XCTAssertEqual(west[0].scheduledAt.timeIntervalSince(east[0].scheduledAt), 3 * 60 * 60)
    }

    func testOneRecordNeverSatisfiesTwoOccurrences() {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60, 9 * 60))
        let occurrences = DoseOccurrencePlanner.occurrences(
            for: medication,
            in: DateInterval(start: Fixture.date(2026, 5, 1), end: Fixture.date(2026, 5, 2)),
            calendar: utc
        )
        let log = Fixture.log(medication, at: Fixture.date(2026, 5, 1, 8, 30))

        let resolved = DoseOccurrencePlanner.resolve(
            occurrences,
            logs: [log],
            actions: [],
            now: Fixture.date(2026, 5, 1, 22),
            calendar: utc
        )

        XCTAssertEqual(resolved.filter { $0.status == .logged }.count, 1)
        XCTAssertEqual(resolved.filter { $0.status == .overdue }.count, 1)
    }

    func testClosestRecordMatchesEachOccurrence() {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60, 20 * 60))
        let occurrences = DoseOccurrencePlanner.occurrences(
            for: medication,
            in: DateInterval(start: Fixture.date(2026, 5, 1), end: Fixture.date(2026, 5, 2)),
            calendar: utc
        )
        let evening = Fixture.log(medication, at: Fixture.date(2026, 5, 1, 19, 45))
        let morning = Fixture.log(medication, at: Fixture.date(2026, 5, 1, 7, 50))

        let matches = DoseOccurrencePlanner.match(occurrences, logs: [evening, morning], calendar: utc)

        XCTAssertEqual(matches[occurrences[0].key]?.id, morning.id)
        XCTAssertEqual(matches[occurrences[1].key]?.id, evening.id)
    }

    func testRecordOnAnotherDayOrMedicationDoesNotMatch() {
        let medication = Fixture.medication(schedule: Fixture.daily(23 * 60 + 30))
        let other = Fixture.medication(name: "Other", schedule: Fixture.daily(23 * 60 + 30))
        let occurrences = DoseOccurrencePlanner.occurrences(
            for: medication,
            in: DateInterval(start: Fixture.date(2026, 5, 1), end: Fixture.date(2026, 5, 2)),
            calendar: utc
        )
        let nextDay = Fixture.log(medication, at: Fixture.date(2026, 5, 2, 0, 10))
        let wrongMedication = Fixture.log(other, at: Fixture.date(2026, 5, 1, 23, 30))

        XCTAssertTrue(DoseOccurrencePlanner.match(occurrences, logs: [nextDay, wrongMedication], calendar: utc).isEmpty)
    }

    func testStatusesAcrossTheDay() throws {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60, 12 * 60, 18 * 60, 21 * 60))
        let occurrences = DoseOccurrencePlanner.occurrences(
            for: medication,
            in: DateInterval(start: Fixture.date(2026, 5, 1), end: Fixture.date(2026, 5, 2)),
            calendar: utc
        )
        let now = Fixture.date(2026, 5, 1, 18, 20)
        let actions = [
            Fixture.action(.skipped, for: occurrences[0], at: now),
            Fixture.action(.snoozed, for: occurrences[1], snoozedUntil: now.addingTimeInterval(600), at: now)
        ]

        let statuses = DoseOccurrencePlanner.resolve(occurrences, logs: [], actions: actions, now: now, calendar: utc)
            .map(\.status)

        XCTAssertEqual(statuses[0], .skipped)
        XCTAssertEqual(statuses[1], .snoozed(until: now.addingTimeInterval(600)))
        XCTAssertEqual(statuses[2], .due)
        XCTAssertEqual(statuses[3], .upcoming)
    }

    func testExpiredSnoozeFallsBackAndPastDaysAreNotLogged() {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60))
        let occurrences = DoseOccurrencePlanner.occurrences(
            for: medication,
            in: DateInterval(start: Fixture.date(2026, 5, 1), end: Fixture.date(2026, 5, 3)),
            calendar: utc
        )
        let now = Fixture.date(2026, 5, 2, 12)
        let expiredSnooze = Fixture.action(
            .snoozed,
            for: occurrences[1],
            snoozedUntil: Fixture.date(2026, 5, 2, 8, 10),
            at: Fixture.date(2026, 5, 2, 8)
        )

        let statuses = DoseOccurrencePlanner.resolve(occurrences, logs: [], actions: [expiredSnooze], now: now, calendar: utc)
            .map(\.status)

        XCTAssertEqual(statuses, [.notLogged, .overdue])
    }

    func testRecordWinsOverSkip() {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60))
        let occurrences = DoseOccurrencePlanner.occurrences(
            for: medication,
            in: DateInterval(start: Fixture.date(2026, 5, 1), end: Fixture.date(2026, 5, 2)),
            calendar: utc
        )
        let skip = Fixture.action(.skipped, for: occurrences[0], at: Fixture.date(2026, 5, 1, 8))
        let log = Fixture.log(medication, at: Fixture.date(2026, 5, 1, 9))

        let resolved = DoseOccurrencePlanner.resolve(
            occurrences,
            logs: [log],
            actions: [skip],
            now: Fixture.date(2026, 5, 1, 10),
            calendar: utc
        )

        XCTAssertEqual(resolved.first?.status, .logged)
        XCTAssertEqual(resolved.first?.matchedLog?.id, log.id)
    }
}
