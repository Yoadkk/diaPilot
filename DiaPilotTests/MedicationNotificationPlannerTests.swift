import XCTest
@testable import DiaPilot

final class MedicationNotificationPlannerTests: XCTestCase {
    private let ownerA = UUID(uuidString: "A0000000-0000-0000-0000-000000000001")!
    private let ownerB = UUID(uuidString: "B0000000-0000-0000-0000-000000000002")!

    func testNoRoutineProducesNoRoutineOrMissedRequests() {
        let overview = makeOverview(ownerID: ownerA, schedule: nil, reminderEnabled: false)
        let requests = plan([overview], now: date(2026, 9, 1, 10))

        XCTAssertTrue(requests.filter { $0.kind == .routine || $0.kind == .missedRoutine }.isEmpty)
    }

    func testAsNeededMedicationNeverProducesRoutineOrMissedRequests() {
        let schedule = MedicationSchedule(frequency: .daily, minutesOfDay: [8 * 60], weekday: nil)
        let overview = makeOverview(
            ownerID: ownerA,
            schedule: schedule,
            usageType: .asNeeded
        )

        let requests = plan([overview], now: date(2026, 9, 1, 7), horizon: 2)

        XCTAssertTrue(requests.filter { $0.kind == .routine || $0.kind == .missedRoutine }.isEmpty)
    }

    func testDailyRoutineUsesCalendarTimeAndCreatesEachCalendarDaysFallback() throws {
        let schedule = MedicationSchedule(frequency: .daily, minutesOfDay: [12 * 60], weekday: nil)
        let requests = plan(
            [makeOverview(ownerID: ownerA, schedule: schedule)],
            now: date(2026, 9, 1, 10),
            horizon: 3
        )
        let routine = try XCTUnwrap(requests.first { $0.kind == .routine })
        let missed = requests.filter { $0.kind == .missedRoutine }

        XCTAssertEqual(routine.dateComponents.hour, 12)
        XCTAssertEqual(routine.dateComponents.minute, 0)
        XCTAssertNil(routine.dateComponents.weekday)
        XCTAssertTrue(routine.repeats)
        XCTAssertEqual(missed.count, 3)
        XCTAssertEqual(missed.map(\.dateComponents.day), [1, 2, 3])
        XCTAssertTrue(missed.allSatisfy { $0.dateComponents.hour == 23 && !$0.repeats })
    }

    func testWeeklyRoutineUsesWeekdayAndOnlyCreatesFallbackOnMatchingDay() throws {
        let thursday = 5
        let schedule = MedicationSchedule(frequency: .weekly, minutesOfDay: [20 * 60], weekday: thursday)
        let requests = plan(
            [makeOverview(ownerID: ownerA, schedule: schedule)],
            now: date(2026, 9, 1, 10),
            horizon: 7
        )
        let routine = try XCTUnwrap(requests.first { $0.kind == .routine })
        let missed = requests.filter { $0.kind == .missedRoutine }

        XCTAssertEqual(routine.dateComponents.weekday, thursday)
        XCTAssertEqual(routine.dateComponents.hour, 20)
        XCTAssertEqual(routine.dateComponents.minute, 0)
        XCTAssertEqual(missed.count, 1)
        XCTAssertEqual(missed.first?.dateComponents.day, 3)
    }

    func testLogAfterRoutineAndBefore2300CancelsThatDaysMissedFallback() {
        let medicationID = UUID()
        let today = date(2026, 9, 1, 20, 30)
        let schedule = MedicationSchedule(frequency: .daily, minutesOfDay: [20 * 60], weekday: nil)
        let log = makeLog(ownerID: ownerA, medicationID: medicationID, timestamp: today)
        let overview = makeOverview(
            id: medicationID,
            ownerID: ownerA,
            schedule: schedule,
            logs: [log]
        )
        let requests = plan([overview], now: date(2026, 9, 1, 21), horizon: 2)
        let missed = requests.filter { $0.kind == .missedRoutine }

        XCTAssertEqual(missed.count, 1)
        XCTAssertEqual(missed.first?.dateComponents.day, 2)
    }

    func testWeeklyWrongWeekdayAndFinishedOrArchivedMedicationDoNotCreateMissedFallbacks() {
        let thursdaySchedule = MedicationSchedule(
            frequency: .weekly,
            minutesOfDay: [20 * 60],
            weekday: 5
        )
        let fridayOnly = plan(
            [makeOverview(ownerID: ownerA, schedule: thursdaySchedule)],
            now: date(2026, 9, 4, 10),
            horizon: 1
        )
        let finished = makeOverview(
            ownerID: ownerA,
            schedule: thursdaySchedule,
            lifecycleState: .finished
        )
        let archived = makeOverview(
            ownerID: ownerA,
            schedule: thursdaySchedule,
            lifecycleState: .archived
        )

        XCTAssertTrue(fridayOnly.filter { $0.kind == .missedRoutine }.isEmpty)
        XCTAssertTrue(plan([finished, archived], now: date(2026, 9, 3, 10)).isEmpty)
    }

    func testExpirationTomorrowUsesExpirationPolicyAndHasDeterministicReplacementID() throws {
        let now = date(2026, 9, 1, 8)
        let first = makeOverview(
            ownerID: ownerA,
            schedule: nil,
            reminderEnabled: false,
            openedAt: date(2026, 8, 1),
            printedExpiration: date(2026, 9, 2),
            afterOpeningDays: 90
        )
        let changed = makeOverview(
            id: first.id,
            ownerID: ownerA,
            schedule: nil,
            reminderEnabled: false,
            openedAt: date(2026, 8, 1),
            printedExpiration: date(2026, 9, 3),
            afterOpeningDays: 90
        )
        let firstRequest = try XCTUnwrap(plan([first], now: now).first { $0.kind == .expirationTomorrow })
        let changedRequest = try XCTUnwrap(plan([changed], now: now).first { $0.kind == .expirationTomorrow })

        XCTAssertEqual(firstRequest.dateComponents.day, 1)
        XCTAssertEqual(firstRequest.dateComponents.hour, 9)
        XCTAssertEqual(firstRequest.identifier, changedRequest.identifier)
        XCTAssertNotEqual(firstRequest.dateComponents.day, changedRequest.dateComponents.day)
    }

    func testNoExpirationAndArchivedMedicationProduceNoExpirationRequest() {
        let noExpiration = makeOverview(ownerID: ownerA, schedule: nil, reminderEnabled: false)
        let archived = makeOverview(
            ownerID: ownerA,
            schedule: nil,
            reminderEnabled: false,
            lifecycleState: .archived,
            printedExpiration: date(2026, 9, 2)
        )

        XCTAssertTrue(plan([noExpiration, archived], now: date(2026, 9, 1, 8)).isEmpty)
    }

    func testPlannerFiltersOtherOwnersMedicationAndIdentifiersCarryCurrentOwner() {
        let schedule = MedicationSchedule(frequency: .daily, minutesOfDay: [8 * 60], weekday: nil)
        let requests = plan(
            [
                makeOverview(ownerID: ownerA, schedule: schedule),
                makeOverview(ownerID: ownerB, schedule: schedule, name: "Private B")
            ],
            now: date(2026, 9, 1, 7),
            horizon: 1
        )

        XCTAssertFalse(requests.isEmpty)
        XCTAssertTrue(requests.allSatisfy { $0.ownerID == ownerA })
        XCTAssertFalse(requests.contains { $0.title.contains("Private B") })
        XCTAssertTrue(requests.allSatisfy { $0.identifier.contains(ownerA.uuidString.lowercased()) })
    }

    func testNotificationCopyDoesNotExposeMedicationNames() {
        let privateName = "Private medication name"
        let schedule = MedicationSchedule(frequency: .daily, minutesOfDay: [8 * 60], weekday: nil)
        let requests = plan(
            [
                makeOverview(
                    ownerID: ownerA,
                    schedule: schedule,
                    name: privateName,
                    openedAt: date(2026, 8, 1),
                    printedExpiration: date(2026, 9, 2),
                    afterOpeningDays: 90
                )
            ],
            now: date(2026, 9, 1, 7),
            horizon: 1
        )

        XCTAssertFalse(requests.isEmpty)
        XCTAssertTrue(requests.allSatisfy { !$0.title.contains(privateName) })
        XCTAssertTrue(requests.allSatisfy { !$0.body.contains(privateName) })
    }

    func testDailyFallbackUsesCalendarDaysAcrossDSTInsteadOfFixed24HourIntervals() throws {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let schedule = MedicationSchedule(frequency: .daily, minutesOfDay: [8 * 60], weekday: nil)
        let now = localDate(2026, 3, 7, 10, calendar: newYork)
        let requests = MedicationNotificationPlanner.requests(
            ownerID: ownerA,
            medications: [makeOverview(ownerID: ownerA, schedule: schedule)],
            now: now,
            calendar: newYork,
            missedRoutineHorizonDays: 3
        ).filter { $0.kind == .missedRoutine }
        let dates = try requests.map { try XCTUnwrap($0.fireDate) }

        XCTAssertEqual(requests.map(\.dateComponents.day), [7, 8, 9])
        XCTAssertEqual(requests.map(\.dateComponents.hour), [23, 23, 23])
        XCTAssertNotEqual(dates[1].timeIntervalSince(dates[0]), 24 * 60 * 60)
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

    private func plan(
        _ medications: [MedicationOverview],
        now: Date,
        horizon: Int = 14
    ) -> [MedicationNotificationRequest] {
        MedicationNotificationPlanner.requests(
            ownerID: ownerA,
            medications: medications,
            now: now,
            calendar: calendar,
            missedRoutineHorizonDays: horizon
        )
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
private final class ReminderServiceSpy: MedicationReminderServicing {
    private(set) var deactivateCount = 0

    func requestAuthorization() async -> Bool { true }
    func reconcile(ownerID: UUID, medications: [MedicationOverview], now: Date) async {}
    func deactivate() { deactivateCount += 1 }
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
