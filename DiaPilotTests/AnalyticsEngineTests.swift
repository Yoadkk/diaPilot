import XCTest
@testable import DiaPilot

final class AnalyticsEngineTests: XCTestCase {
    private let utc = Fixture.calendar()

    private func report(
        logs: [DoseLog],
        medications: [Medication],
        actions: [OccurrenceAction] = [],
        period: AnalyticsPeriod,
        now: Date
    ) -> AnalyticsReport {
        AnalyticsEngine.report(
            logs: logs,
            medications: medications,
            actions: actions,
            period: period,
            now: now,
            calendar: utc
        )
    }

    func testTrailingPeriodsCoverWholeLocalDaysAndPrecedingPeriodHasSameLength() {
        let now = Fixture.date(2026, 5, 10, 15)
        let week = AnalyticsPeriod.trailing(days: 7, endingOn: now, calendar: utc)
        let previous = week.preceding(calendar: utc)

        XCTAssertEqual(week.days.count, 7)
        XCTAssertEqual(week.start, Fixture.date(2026, 5, 4))
        XCTAssertEqual(week.end, Fixture.date(2026, 5, 11))
        XCTAssertEqual(previous.days.count, 7)
        XCTAssertEqual(previous.end, week.start)
    }

    func testCustomPeriodIsInclusiveAndOrderIndependent() {
        let period = AnalyticsPeriod.between(Fixture.date(2026, 5, 9, 18), Fixture.date(2026, 5, 3, 7), calendar: utc)

        XCTAssertEqual(period.days.first, Fixture.date(2026, 5, 3))
        XCTAssertEqual(period.days.last, Fixture.date(2026, 5, 9))
        XCTAssertEqual(period.days.count, 7)
    }

    func testDaylightSavingDayIsStillOneDay() {
        let newYork = Fixture.calendar("America/New_York")
        let period = AnalyticsPeriod.between(
            Fixture.date(2026, 3, 7, calendar: newYork),
            Fixture.date(2026, 3, 9, calendar: newYork),
            calendar: newYork
        )

        XCTAssertEqual(period.days.count, 3)
        XCTAssertEqual(period.end.timeIntervalSince(period.start), (24 + 23 + 24) * 60 * 60)
    }

    func testDailyTotalsAreZeroFilledAndNeverCombineMedicationsOrUnits() throws {
        let basal = Fixture.medication(name: "Basal", unit: .units)
        let oral = Fixture.medication(name: "Oral", unit: .milligrams)
        let logs = [
            Fixture.log(basal, at: Fixture.date(2026, 5, 2, 8), amount: 10),
            Fixture.log(basal, at: Fixture.date(2026, 5, 2, 20), amount: 12),
            Fixture.log(basal, at: Fixture.date(2026, 5, 4, 8), amount: 10),
            // A record whose unit snapshot differs stays in its own series.
            Fixture.log(basal, at: Fixture.date(2026, 5, 4, 9), amount: 1, unit: .milliliters),
            Fixture.log(oral, at: Fixture.date(2026, 5, 3, 9), amount: 500)
        ]
        let period = AnalyticsPeriod.between(Fixture.date(2026, 5, 1), Fixture.date(2026, 5, 5), calendar: utc)

        let result = report(logs: logs, medications: [basal, oral], period: period, now: Fixture.date(2026, 5, 5, 23))

        XCTAssertEqual(result.series.count, 3)
        let basalUnits = try XCTUnwrap(result.series.first { $0.key == DoseSeriesKey(medicationID: basal.id, unit: .units) })
        XCTAssertEqual(basalUnits.daily.map(\.total), [0, 22, 0, 10, 0])
        XCTAssertEqual(basalUnits.daily.map(\.count), [0, 2, 0, 1, 0])
        XCTAssertEqual(basalUnits.totalAmount, 32)
        XCTAssertEqual(basalUnits.daysWithLogs, 2)
        XCTAssertEqual(basalUnits.averagePerLoggedDay, 16)
        let oralSeries = try XCTUnwrap(result.series.first { $0.key.medicationID == oral.id })
        XCTAssertEqual(oralSeries.totalAmount, 500)
        XCTAssertEqual(oralSeries.key.unit, .milligrams)
        XCTAssertEqual(result.logCount, 5)
        XCTAssertEqual(result.daysWithAnyLog, 3)
    }

    func testComparisonUsesPrecedingEquivalentPeriod() throws {
        let medication = Fixture.medication()
        let logs = [
            Fixture.log(medication, at: Fixture.date(2026, 4, 28, 8), amount: 5),
            Fixture.log(medication, at: Fixture.date(2026, 5, 2, 8), amount: 7),
            Fixture.log(medication, at: Fixture.date(2026, 5, 6, 8), amount: 9)
        ]
        let period = AnalyticsPeriod.between(Fixture.date(2026, 5, 4), Fixture.date(2026, 5, 10), calendar: utc)

        let result = report(logs: logs, medications: [medication], period: period, now: Fixture.date(2026, 5, 10, 23))
        let series = try XCTUnwrap(result.series.first)

        XCTAssertEqual(result.previousPeriod.start, Fixture.date(2026, 4, 27))
        XCTAssertEqual(series.totalAmount, 9)
        XCTAssertEqual(series.previousTotalAmount, 12)
        XCTAssertEqual(result.previousLogCount, 2)
    }

    func testTimingUsesLocalTimeAndMedian() throws {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60))
        let logs = [
            Fixture.log(medication, at: Fixture.date(2026, 5, 1, 7, 50)),
            Fixture.log(medication, at: Fixture.date(2026, 5, 2, 8, 10)),
            Fixture.log(medication, at: Fixture.date(2026, 5, 3, 9, 0))
        ]
        let period = AnalyticsPeriod.between(Fixture.date(2026, 5, 1), Fixture.date(2026, 5, 3), calendar: utc)

        let series = try XCTUnwrap(report(logs: logs, medications: [medication], period: period, now: Fixture.date(2026, 5, 4)).series.first)

        XCTAssertEqual(series.timing.map(\.minuteOfDay), [470, 490, 540])
        XCTAssertEqual(series.medianMinuteOfDay, 490)
        XCTAssertEqual(series.scheduledMinutes, [480])
    }

    func testCompletionMatchesEachRecordToOneOccurrenceAndExcludesSkips() throws {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60, 20 * 60))
        let period = AnalyticsPeriod.between(Fixture.date(2026, 5, 1), Fixture.date(2026, 5, 3), calendar: utc)
        let occurrences = DoseOccurrencePlanner.occurrences(for: medication, in: period.interval, calendar: utc)
        let logs = [
            // Two records near the same morning dose: only one occurrence can be satisfied by each.
            Fixture.log(medication, at: Fixture.date(2026, 5, 1, 8)),
            Fixture.log(medication, at: Fixture.date(2026, 5, 1, 8, 5)),
            Fixture.log(medication, at: Fixture.date(2026, 5, 2, 8))
        ]
        let skip = Fixture.action(.skipped, for: occurrences[5], at: Fixture.date(2026, 5, 3, 20))

        let result = report(
            logs: logs,
            medications: [medication],
            actions: [skip],
            period: period,
            now: Fixture.date(2026, 5, 4, 12)
        )
        let completion = try XCTUnwrap(result.completion.first)

        XCTAssertEqual(completion.scheduled, 6)
        // 1 May: both occurrences matched (the second record matches the evening dose on the same day).
        XCTAssertEqual(completion.logged, 3)
        XCTAssertEqual(completion.skipped, 1)
        XCTAssertEqual(completion.notLogged, 2)
        XCTAssertEqual(try XCTUnwrap(completion.counts.rate), 3.0 / 5.0, accuracy: 0.0001)
        XCTAssertEqual(completion.daily.map(\.logged), [2, 1, 0])
    }

    func testRecentAndFutureOccurrencesAreNotCountedYet() throws {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60, 20 * 60))
        let period = AnalyticsPeriod.between(Fixture.date(2026, 5, 1), Fixture.date(2026, 5, 1), calendar: utc)

        // 08:30: the 08:00 dose is still inside its one-hour due window; 20:00 is in the future.
        let early = report(logs: [], medications: [medication], period: period, now: Fixture.date(2026, 5, 1, 8, 30))
        let later = report(logs: [], medications: [medication], period: period, now: Fixture.date(2026, 5, 1, 9, 30))

        XCTAssertTrue(early.completion.isEmpty)
        XCTAssertEqual(try XCTUnwrap(later.completion.first).scheduled, 1)
    }

    func testAsNeededMedicationsHaveNoCompletion() {
        let asNeeded = Fixture.medication(schedule: nil)
        let period = AnalyticsPeriod.between(Fixture.date(2026, 5, 1), Fixture.date(2026, 5, 7), calendar: utc)

        let result = report(
            logs: [Fixture.log(asNeeded, at: Fixture.date(2026, 5, 2, 9))],
            medications: [asNeeded],
            period: period,
            now: Fixture.date(2026, 5, 8)
        )

        XCTAssertTrue(result.completion.isEmpty)
        XCTAssertNil(result.overallCompletion.rate)
        XCTAssertEqual(result.series.count, 1)
    }

    func testOccurrencesBeforeMedicationWasAddedAreExcluded() throws {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60), createdAt: Fixture.date(2026, 5, 5, 12))
        let period = AnalyticsPeriod.between(Fixture.date(2026, 5, 1), Fixture.date(2026, 5, 7), calendar: utc)

        let result = report(logs: [], medications: [medication], period: period, now: Fixture.date(2026, 5, 8))

        XCTAssertEqual(try XCTUnwrap(result.completion.first).scheduled, 2)
    }

    func testEmptyAndSparseStates() {
        let medication = Fixture.medication()
        let period = AnalyticsPeriod.between(Fixture.date(2026, 5, 1), Fixture.date(2026, 5, 7), calendar: utc)

        let empty = report(logs: [], medications: [medication], period: period, now: Fixture.date(2026, 5, 8))
        let sparse = report(
            logs: [Fixture.log(medication, at: Fixture.date(2026, 5, 2))],
            medications: [medication],
            period: period,
            now: Fixture.date(2026, 5, 8)
        )

        XCTAssertTrue(empty.isEmpty)
        XCTAssertFalse(sparse.isEmpty)
        XCTAssertTrue(sparse.isSparse)
    }

    func testDeletedLogsAreAbsentBecauseRepositoryExcludesThem() async throws {
        let repository = try await MainActor.run { try AppContainer(inMemory: true).medicationRepository }
        let medication = Fixture.medication(createdAt: Fixture.date(2026, 5, 1))
        try await repository.createMedication(medication, ownerID: Fixture.ownerA)
        let kept = Fixture.log(medication, at: Fixture.date(2026, 5, 2, 8))
        let removed = Fixture.log(medication, at: Fixture.date(2026, 5, 2, 9))
        try await repository.createDoseLog(kept, ownerID: Fixture.ownerA)
        try await repository.createDoseLog(removed, ownerID: Fixture.ownerA)

        try await repository.deleteDoseLog(id: removed.id, ownerID: Fixture.ownerA, at: Fixture.date(2026, 5, 3))
        let logs = try await repository.medicationOverviews(ownerID: Fixture.ownerA, asOf: Fixture.date(2026, 5, 3))
            .flatMap(\.logs)

        XCTAssertEqual(logs.map(\.id), [kept.id])
    }
}
