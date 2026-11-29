import XCTest
@testable import DiaPilot

/// Reminder planning: deterministic identifiers, one-shot clock-time reminders, snooze,
/// check-ins, expiration notices, budgeting, and privacy of notification copy.
final class MedicationNotificationPlannerTests: XCTestCase {
    private let ownerA = Fixture.ownerA
    private let ownerB = Fixture.ownerB
    private let utc = Fixture.calendar()
    private let english = Locale(identifier: "en_US_POSIX")

    private func reminderPlan(
        _ overviews: [MedicationOverview],
        actions: [OccurrenceAction] = [],
        now: Date,
        calendar: Calendar? = nil,
        horizonDays: Int = 3,
        reservedSlots: Int = 0
    ) -> ReminderPlan {
        MedicationNotificationPlanner.plan(
            ownerID: ownerA,
            medications: overviews,
            actions: actions,
            now: now,
            calendar: calendar ?? utc,
            horizonDays: horizonDays,
            reservedSlots: reservedSlots,
            locale: english
        )
    }

    func testDailyPlanSchedulesOneShotPerFutureOccurrence() {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60, 20 * 60))
        let plan = reminderPlan([Fixture.overview(medication)], now: Fixture.date(2026, 5, 1, 10))
        let doses = plan.notifications.filter { $0.kind == .dose }

        // 1 May 20:00, then 08:00 and 20:00 on 2 and 3 May. 1 May 08:00 is already past.
        XCTAssertEqual(doses.count, 5)
        XCTAssertEqual(doses.first?.fireDate, Fixture.date(2026, 5, 1, 20))
        for dose in doses {
            guard case let .calendar(components) = dose.trigger else { return XCTFail("Dose must use a calendar trigger") }
            XCTAssertNil(components.timeZone, "Floating components keep local clock-time semantics")
            XCTAssertEqual(utc.date(from: components), dose.fireDate)
        }
        XCTAssertEqual(plan.scheduledThrough, Fixture.date(2026, 5, 3, 20))
    }

    func testPlanIsDeterministicForIdenticalInput() {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60))
        let overview = Fixture.overview(medication)
        let now = Fixture.date(2026, 5, 1, 6)

        let first = reminderPlan([overview], now: now)
        let second = reminderPlan([overview], now: now)

        XCTAssertEqual(first.notifications.map(\.identifier), second.notifications.map(\.identifier))
        XCTAssertEqual(first.notifications.map(\.fingerprint), second.notifications.map(\.fingerprint))
        XCTAssertEqual(Set(first.notifications.map(\.identifier)).count, first.notifications.count, "Identifiers must be unique")
    }

    func testLoggedAndSkippedOccurrencesGetNoDoseReminder() throws {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60, 20 * 60))
        let now = Fixture.date(2026, 5, 1, 7)
        let tomorrowMorning = try XCTUnwrap(DoseOccurrencePlanner.occurrences(
            for: medication,
            in: DateInterval(start: Fixture.date(2026, 5, 2), end: Fixture.date(2026, 5, 3)),
            calendar: utc
        ).first)
        let earlyLog = Fixture.log(medication, at: Fixture.date(2026, 5, 1, 6, 55))
        let skip = Fixture.action(.skipped, for: tomorrowMorning, at: now)

        let plan = reminderPlan([Fixture.overview(medication, logs: [earlyLog])], actions: [skip], now: now)
        let doseKeys = plan.notifications.filter { $0.kind == .dose }.compactMap { $0.occurrence?.key }

        XCTAssertFalse(doseKeys.contains(tomorrowMorning.key))
        XCTAssertFalse(doseKeys.contains { $0.contains("2026-05-01|0480") }, "A dose logged early resolves that occurrence")
        XCTAssertTrue(plan.resolvedOccurrenceKeys.contains(tomorrowMorning.key))
    }

    func testSnoozeReplacesDoseReminderWithSingleIntervalFollowUp() throws {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60))
        let now = Fixture.date(2026, 5, 1, 8, 2)
        let occurrence = try XCTUnwrap(DoseOccurrencePlanner.occurrences(
            for: medication,
            in: DateInterval(start: Fixture.date(2026, 5, 1), end: Fixture.date(2026, 5, 2)),
            calendar: utc
        ).first)
        let snooze = Fixture.action(.snoozed, for: occurrence, snoozedUntil: now.addingTimeInterval(600), at: now)

        let plan = reminderPlan([Fixture.overview(medication)], actions: [snooze], now: now)
        let snoozes = plan.notifications.filter { $0.kind == .snooze }

        XCTAssertEqual(snoozes.count, 1)
        XCTAssertEqual(snoozes.first?.trigger, .interval(600))
        XCTAssertEqual(snoozes.first?.identifier, MedicationNotificationPlanner.identifier(ownerID: ownerA, suffix: "snooze.\(occurrence.key)"))

        // Re-planning a minute later keeps the same identifier and fingerprint (absolute deadline).
        let later = reminderPlan([Fixture.overview(medication)], actions: [snooze], now: now.addingTimeInterval(60))
        let laterSnooze = try XCTUnwrap(later.notifications.first { $0.kind == .snooze })
        XCTAssertEqual(laterSnooze.identifier, snoozes.first?.identifier)
        XCTAssertEqual(laterSnooze.fingerprint, snoozes.first?.fingerprint)
        XCTAssertEqual(laterSnooze.trigger, .interval(540))
    }

    func testCheckInFollowsLastUnrecordedOccurrenceAndIsCappedBeforeMidnight() {
        let morning = Fixture.medication(name: "Morning", schedule: Fixture.daily(8 * 60))
        let late = Fixture.medication(name: "Late", schedule: Fixture.daily(22 * 60))
        let lastMinute = Fixture.medication(name: "Last minute", schedule: Fixture.daily(23 * 60 + 45))
        let now = Fixture.date(2026, 5, 1, 6)

        let morningPlan = reminderPlan([Fixture.overview(morning)], now: now, horizonDays: 1)
        XCTAssertEqual(morningPlan.notifications.first { $0.kind == .checkIn }?.fireDate, Fixture.date(2026, 5, 1, 10))

        let latePlan = reminderPlan([Fixture.overview(morning), Fixture.overview(late)], now: now, horizonDays: 1)
        let lateCheckIns = latePlan.notifications.filter { $0.kind == .checkIn }
        XCTAssertEqual(lateCheckIns.count, 1, "One check-in per day, not one per medication")
        XCTAssertEqual(lateCheckIns.first?.fireDate, Fixture.date(2026, 5, 1, 23, 30))

        let lastMinutePlan = reminderPlan([Fixture.overview(lastMinute)], now: now, horizonDays: 1)
        XCTAssertNil(
            lastMinutePlan.notifications.first { $0.kind == .checkIn },
            "A check-in must never fire before the dose it asks about"
        )
    }

    func testFullyRecordedDayHasNoCheckIn() {
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60))
        let log = Fixture.log(medication, at: Fixture.date(2026, 5, 1, 8, 5))

        let plan = reminderPlan([Fixture.overview(medication, logs: [log])], now: Fixture.date(2026, 5, 1, 9), horizonDays: 1)

        XCTAssertTrue(plan.notifications.filter { $0.kind == .checkIn }.isEmpty)
    }

    func testWeeklyPlanOnlyRemindsOnItsWeekday() {
        // 7 May 2026 is a Thursday.
        let medication = Fixture.medication(schedule: Fixture.weekly(weekday: 5, 18 * 60))
        let plan = reminderPlan([Fixture.overview(medication)], now: Fixture.date(2026, 5, 1, 9), horizonDays: 14)
        let doses = plan.notifications.filter { $0.kind == .dose }

        XCTAssertEqual(doses.map(\.fireDate), [Fixture.date(2026, 5, 7, 18), Fixture.date(2026, 5, 14, 18)])
    }

    func testRemindersOffAsNeededFinishedAndOtherOwnersAreNotPlanned() {
        let off = Fixture.medication(name: "Off", schedule: Fixture.daily(8 * 60), reminderEnabled: false)
        let asNeeded = Fixture.medication(name: "PRN", schedule: nil)
        let finished = Fixture.medication(
            name: "Done",
            schedule: Fixture.daily(8 * 60),
            lifecycleState: .finished,
            endedAt: Fixture.date(2026, 4, 1)
        )
        let otherOwner = Fixture.medication(ownerID: ownerB, name: "Private B", schedule: Fixture.daily(8 * 60))

        let plan = reminderPlan(
            [off, asNeeded, finished, otherOwner].map { Fixture.overview($0) },
            now: Fixture.date(2026, 5, 1, 6)
        )

        XCTAssertTrue(plan.notifications.isEmpty)
    }

    func testIdentifiersCarryOwnerAndCopyNeverNamesMedication() {
        let privateName = "Private medication name"
        let medication = Fixture.medication(name: privateName, schedule: Fixture.daily(8 * 60))

        let plan = reminderPlan([Fixture.overview(medication)], now: Fixture.date(2026, 5, 1, 6))

        XCTAssertFalse(plan.notifications.isEmpty)
        XCTAssertTrue(plan.notifications.allSatisfy { $0.identifier.hasPrefix(MedicationNotificationPlanner.ownerPrefix(self.ownerA)) })
        XCTAssertTrue(plan.notifications.allSatisfy { !$0.title.contains(privateName) && !$0.body.contains(privateName) })
    }

    func testDoseReminderKeepsEightAMAcrossDaylightSavingChange() {
        let newYork = Fixture.calendar("America/New_York")
        let medication = Fixture.medication(
            schedule: Fixture.daily(8 * 60),
            createdAt: Fixture.date(2026, 1, 1, calendar: newYork)
        )

        let plan = reminderPlan(
            [Fixture.overview(medication)],
            now: Fixture.date(2026, 3, 7, 9, calendar: newYork),
            calendar: newYork,
            horizonDays: 3
        )
        let hours = plan.notifications.filter { $0.kind == .dose }.compactMap { notification -> Int? in
            guard case let .calendar(components) = notification.trigger else { return nil }
            return components.hour
        }

        XCTAssertEqual(hours, [8, 8])
    }

    func testTimeZoneChangeReplansSameLocalTimeWithNewInstant() throws {
        let newYork = Fixture.calendar("America/New_York")
        let tokyo = Fixture.calendar("Asia/Tokyo")
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60))
        let now = Fixture.date(2026, 6, 1, 0, calendar: tokyo)

        let east = reminderPlan([Fixture.overview(medication)], now: now, calendar: newYork, horizonDays: 2)
        let tokyoPlan = reminderPlan([Fixture.overview(medication)], now: now, calendar: tokyo, horizonDays: 2)
        let tokyoFirst = try XCTUnwrap(tokyoPlan.notifications.first { $0.kind == .dose })

        guard case let .calendar(components) = tokyoFirst.trigger else { return XCTFail("Expected calendar trigger") }
        XCTAssertEqual(components.hour, 8)
        XCTAssertEqual(tokyo.component(.hour, from: tokyoFirst.fireDate), 8)
        XCTAssertNotEqual(
            east.notifications.first { $0.kind == .dose }?.fireDate,
            tokyoFirst.fireDate,
            "The same clock time is a different instant in another time zone"
        )
    }

    func testBudgetKeepsSoonestDosesAndAddsHorizonNotice() {
        let medications = (0..<6).map {
            Fixture.medication(name: "Medication \($0)", schedule: Fixture.daily(6 * 60, 12 * 60, 18 * 60))
        }

        let plan = reminderPlan(
            medications.map { Fixture.overview($0) },
            now: Fixture.date(2026, 5, 1, 5),
            horizonDays: 7,
            reservedSlots: 4
        )

        XCTAssertEqual(plan.notifications.count, MedicationNotificationPlanner.systemPendingLimit - 4)
        XCTAssertGreaterThan(plan.truncatedCount, 0)
        let horizon = plan.notifications.filter { $0.kind == .horizonEnd }
        XCTAssertEqual(horizon.count, 1)
        let doses = plan.notifications.filter { $0.kind == .dose }
        let latestDose = doses.map(\.fireDate).max()
        XCTAssertEqual(plan.scheduledThrough, latestDose)
        XCTAssertGreaterThan(horizon[0].fireDate, latestDose ?? .distantPast)
        // Soonest first: no kept dose may be later than a dropped one, so the earliest are kept.
        XCTAssertEqual(doses.first?.fireDate, Fixture.date(2026, 5, 1, 6))
    }

    func testExpirationNoticeOnlyForFutureNineAM() {
        let medication = Fixture.medication(schedule: nil)
        let pen = Fixture.pen(for: medication, openedAt: Fixture.date(2026, 4, 3), lifetimeDays: 28)
        // Effective expiration: 1 May. Notice: 30 April at 09:00.
        let before = reminderPlan([Fixture.overview(medication, instance: pen)], now: Fixture.date(2026, 4, 29, 12))
        let after = reminderPlan([Fixture.overview(medication, instance: pen)], now: Fixture.date(2026, 4, 30, 10))

        XCTAssertEqual(before.notifications.first { $0.kind == .expiration }?.fireDate, Fixture.date(2026, 4, 30, 9))
        XCTAssertNil(
            after.notifications.first { $0.kind == .expiration },
            "Re-planning after 09:00 must not re-fire a notice the user may already have seen"
        )
    }

    func testMedicationAlarmPlannerSupportsDailyAndWeeklySchedules() throws {
        let dailyAlarm = MedicationAlarm(
            isEnabled: true,
            schedule: MedicationSchedule(frequency: .daily, minutesOfDay: [22 * 60], weekday: nil)
        )
        let weeklyAlarm = MedicationAlarm(
            isEnabled: true,
            schedule: MedicationSchedule(frequency: .weekly, minutesOfDay: [20 * 60], weekday: 5)
        )
        let requests = MedicationAlarmPlanner.requests(
            ownerID: ownerA,
            medications: [
                makeOverview(ownerID: ownerA, schedule: nil, name: "Tresiba", alarm: dailyAlarm),
                makeOverview(ownerID: ownerA, schedule: nil, name: "Ozempic", alarm: weeklyAlarm)
            ]
        )

        let tresiba = try XCTUnwrap(requests.first { $0.medicationName == "Tresiba" })
        XCTAssertEqual(tresiba.schedule.frequency, .daily)
        XCTAssertEqual(tresiba.schedule.minutesOfDay, [22 * 60])
        XCTAssertNil(tresiba.schedule.weekday)

        let ozempic = try XCTUnwrap(requests.first { $0.medicationName == "Ozempic" })
        XCTAssertEqual(ozempic.schedule.frequency, .weekly)
        XCTAssertEqual(ozempic.schedule.minutesOfDay, [20 * 60])
        XCTAssertEqual(ozempic.schedule.weekday, 5)
    }

    func testDisabledFinishedAndOtherOwnerAlarmsAreNotScheduled() {
        let enabled = MedicationAlarm(
            isEnabled: true,
            schedule: MedicationSchedule(frequency: .daily, minutesOfDay: [8 * 60], weekday: nil)
        )
        let disabled = MedicationAlarm(isEnabled: false, schedule: enabled.schedule)
        let requests = MedicationAlarmPlanner.requests(
            ownerID: ownerA,
            medications: [
                makeOverview(ownerID: ownerA, schedule: nil, alarm: disabled),
                makeOverview(ownerID: ownerA, schedule: nil, lifecycleState: .finished, alarm: enabled),
                makeOverview(ownerID: ownerB, schedule: nil, alarm: enabled)
            ]
        )

        XCTAssertTrue(requests.isEmpty)
    }

    func testAlarmFingerprintChangesWhenEditedButNotWhenDoseIsLogged() throws {
        let medicationID = UUID()
        let alarm = MedicationAlarm(
            isEnabled: true,
            schedule: MedicationSchedule(frequency: .weekly, minutesOfDay: [20 * 60], weekday: 5)
        )
        let original = makeOverview(id: medicationID, ownerID: ownerA, schedule: nil, alarm: alarm)
        let logged = makeOverview(
            id: medicationID,
            ownerID: ownerA,
            schedule: nil,
            logs: [makeLog(ownerID: ownerA, medicationID: medicationID, timestamp: date(2026, 9, 1, 20))],
            alarm: alarm
        )
        var editedAlarm = alarm
        editedAlarm.schedule.minutesOfDay = [21 * 60]

        let originalRequest = try XCTUnwrap(
            MedicationAlarmPlanner.requests(ownerID: ownerA, medications: [original]).first
        )
        let loggedRequest = try XCTUnwrap(
            MedicationAlarmPlanner.requests(ownerID: ownerA, medications: [logged]).first
        )
        let editedRequest = try XCTUnwrap(
            MedicationAlarmPlanner.requests(
                ownerID: ownerA,
                medications: [makeOverview(
                    id: medicationID,
                    ownerID: ownerA,
                    schedule: nil,
                    alarm: editedAlarm
                )]
            ).first
        )

        XCTAssertEqual(originalRequest.fingerprint, loggedRequest.fingerprint)
        XCTAssertNotEqual(originalRequest.fingerprint, editedRequest.fingerprint)
    }


    @MainActor
    func testMedicationSessionDeactivationCancelsReminderSession() throws {
        let reminder = ReminderServiceSpy()
        let alarm = AlarmServiceSpy()
        let container = try AppContainer(
            inMemory: true,
            reminderService: reminder,
            alarmService: alarm
        )

        container.medicationStore.deactivate()

        XCTAssertEqual(reminder.deactivateCount, 1)
        XCTAssertEqual(alarm.deactivateCount, 1)
    }

    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }

    private func date(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        _ hour: Int = 0,
        _ minute: Int = 0
    ) -> Date {
        localDate(year, month, day, hour, minute, calendar: calendar)
    }

    private func localDate(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        _ hour: Int = 0,
        _ minute: Int = 0,
        calendar: Calendar
    ) -> Date {
        calendar.date(from: DateComponents(
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        ))!
    }

    private func makeOverview(
        id: UUID = UUID(),
        ownerID: UUID,
        schedule: MedicationSchedule?,
        reminderEnabled: Bool = true,
        name: String = "Tresiba",
        lifecycleState: MedicationLifecycleState = .active,
        instanceState: PenLifecycleState = .active,
        logs: [DoseLog] = [],
        openedAt: Date? = nil,
        printedExpiration: Date? = nil,
        afterOpeningDays: Int? = nil,
        alarm: MedicationAlarm? = nil,
        usageType: MedicationUsageType = .scheduled
    ) -> MedicationOverview {
        let start = openedAt ?? date(2026, 8, 1)
        let medication = Medication(
            id: id,
            ownerID: ownerID,
            name: name,
            usageType: usageType,
            deliveryMethod: printedExpiration == nil && afterOpeningDays == nil ? .oral : .pen,
            defaultDose: 1,
            doseUnit: .units,
            schedule: schedule,
            reminderEnabled: reminderEnabled,
            alarm: alarm,
            startedAt: start,
            createdAt: start,
            updatedAt: start,
            lifecycleState: lifecycleState
        )
        let instance: Pen? = medication.deliveryMethod == .pen ? Pen(
            id: UUID(),
            ownerID: ownerID,
            medicationID: id,
            medicationName: name,
            openedAt: start,
            printedExpirationDate: printedExpiration,
            afterOpeningLifetimeDays: afterOpeningDays,
            defaultDose: 1,
            doseUnit: .units,
            schedule: schedule,
            usageType: medication.usageType,
            lifecycleState: instanceState,
            endedAt: instanceState == .finished ? start : nil,
            archivedAt: instanceState == .archived ? start : nil,
            createdAt: start,
            updatedAt: start
        ) : nil
        return MedicationOverview(
            medication: medication,
            currentInstance: instance,
            expirationPresentation: instance.map {
                ExpirationPolicy.presentation(for: $0, on: start, calendar: calendar)
            } ?? .noKnownExpiration,
            effectiveExpirationDate: instance.flatMap {
                ExpirationPolicy.effectiveExpiration(for: $0, calendar: calendar)
            },
            expirationProgress: nil,
            completion: schedule == nil ? .notConfigured : .progress(completed: 0, expected: 1),
            logs: logs
        )
    }

    private func makeLog(ownerID: UUID, medicationID: UUID, timestamp: Date) -> DoseLog {
        DoseLog(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medicationID,
            medicationName: "Tresiba",
            penID: nil,
            timestamp: timestamp,
            amount: 1,
            unit: .units,
            notes: nil,
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }
}


@MainActor
private final class AlarmServiceSpy: MedicationAlarmServicing {
    private(set) var deactivateCount = 0

    func requestAuthorization() async -> MedicationAlarmAuthorizationResult {
        MedicationAlarmAuthorizationResult(isAuthorized: true, delivery: .current)
    }

    func reconcile(
        ownerID: UUID,
        medications: [MedicationOverview]
    ) async -> MedicationAlarmReconcileResult {
        .success(delivery: .current)
    }

    func deactivate() { deactivateCount += 1 }
}
