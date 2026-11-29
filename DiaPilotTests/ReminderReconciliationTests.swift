import XCTest
@testable import DiaPilot

@MainActor
final class ReminderReconciliationTests: XCTestCase {
    private let utc = Fixture.calendar()
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "diaPilot.tests.reminders.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func makeService(_ client: FakeNotificationClient) -> LocalMedicationReminderService {
        LocalMedicationReminderService(
            client: client,
            defaults: defaults,
            calendarProvider: { [utc] in utc },
            localeProvider: { Locale(identifier: "en_US_POSIX") }
        )
    }

    private func request(
        _ overviews: [MedicationOverview],
        actions: [OccurrenceAction] = [],
        now: Date,
        ownerID: UUID = Fixture.ownerA
    ) -> ReminderReconcileRequest {
        ReminderReconcileRequest(ownerID: ownerID, medications: overviews, actions: actions, now: now, reservedSlots: 0)
    }

    func testRepeatedReconciliationIsIdempotent() async {
        let client = FakeNotificationClient()
        let service = makeService(client)
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60, 20 * 60))
        let now = Fixture.date(2026, 5, 1, 6)

        let first = await service.reconcile(request([Fixture.overview(medication)], now: now))
        let firstAdded = client.addedIdentifiers.count
        client.resetRecording()
        let second = await service.reconcile(request([Fixture.overview(medication)], now: now))

        XCTAssertGreaterThan(firstAdded, 0)
        XCTAssertTrue(client.addedIdentifiers.isEmpty, "An unchanged plan must not re-add requests")
        XCTAssertTrue(client.removedPendingIdentifiers.isEmpty, "An unchanged plan must not remove requests")
        XCTAssertEqual(first.pendingCount, second.pendingCount)
        XCTAssertEqual(Set(client.pending.keys).count, client.pending.count)
    }

    func testConcurrentReconciliationsDoNotDuplicateRequests() async {
        let client = FakeNotificationClient()
        let service = makeService(client)
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60))
        let now = Fixture.date(2026, 5, 1, 6)
        let shared = request([Fixture.overview(medication)], now: now)

        async let a = service.reconcile(shared)
        async let b = service.reconcile(shared)
        async let c = service.reconcile(shared)
        _ = await (a, b, c)

        let expected = MedicationNotificationPlanner.plan(
            ownerID: Fixture.ownerA,
            medications: [Fixture.overview(medication)],
            actions: [],
            now: now,
            calendar: utc,
            reservedSlots: 1,
            locale: Locale(identifier: "en_US_POSIX")
        ).notifications.count
        XCTAssertEqual(client.pending.count, expected)
        XCTAssertEqual(client.addedIdentifiers.count, expected, "Serialized passes add each request once")
    }

    func testLoggingRemovesThatReminderAndClearsItsDeliveredNotification() async throws {
        let client = FakeNotificationClient()
        let service = makeService(client)
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60, 20 * 60))
        let now = Fixture.date(2026, 5, 1, 8, 5)
        await service.reconcile(request([Fixture.overview(medication)], now: Fixture.date(2026, 5, 1, 6)))
        let morningID = try XCTUnwrap(client.pending.keys.first { $0.contains("dose.") && $0.contains("2026-05-01|0480") })
        client.delivered.insert(morningID)
        let eveningID = try XCTUnwrap(client.pending.keys.first { $0.contains("dose.") && $0.contains("2026-05-01|1200") })

        let log = Fixture.log(medication, at: now)
        await service.reconcile(request([Fixture.overview(medication, logs: [log])], now: now))

        XCTAssertNil(client.pending[morningID])
        XCTAssertFalse(client.delivered.contains(morningID), "A delivered reminder for a logged dose is cleared")
        XCTAssertNotNil(client.pending[eveningID], "Other reminders are untouched")
    }

    func testScheduleChangeReplacesOnlyAffectedRequests() async {
        let client = FakeNotificationClient()
        let service = makeService(client)
        let id = UUID()
        let original = Fixture.medication(id: id, schedule: Fixture.daily(8 * 60))
        let edited = Fixture.medication(id: id, schedule: Fixture.daily(9 * 60))
        let now = Fixture.date(2026, 5, 1, 6)

        await service.reconcile(request([Fixture.overview(original)], now: now))
        let before = Set(client.pending.keys)
        await service.reconcile(request([Fixture.overview(edited)], now: now))
        let after = Set(client.pending.keys)

        XCTAssertTrue(before.filter { $0.contains("|0480") }.allSatisfy { !after.contains($0) })
        XCTAssertFalse(after.filter { $0.contains("dose.") && $0.contains("|0540") }.isEmpty)
    }

    func testRemovingMedicationOrTurningRemindersOffCancelsItsRequests() async {
        let client = FakeNotificationClient()
        let service = makeService(client)
        let id = UUID()
        let on = Fixture.medication(id: id, schedule: Fixture.daily(8 * 60))
        let off = Fixture.medication(id: id, schedule: Fixture.daily(8 * 60), reminderEnabled: false)
        let now = Fixture.date(2026, 5, 1, 6)

        await service.reconcile(request([Fixture.overview(on)], now: now))
        XCTAssertFalse(client.pending.isEmpty)
        await service.reconcile(request([Fixture.overview(off)], now: now))
        XCTAssertTrue(client.pending.isEmpty)

        await service.reconcile(request([Fixture.overview(on)], now: now))
        XCTAssertFalse(client.pending.isEmpty)
        await service.reconcile(request([], now: now))
        XCTAssertTrue(client.pending.isEmpty)
    }

    func testRevokedPermissionRemovesRequestsAndReportsIssue() async {
        let client = FakeNotificationClient()
        let service = makeService(client)
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60))
        let now = Fixture.date(2026, 5, 1, 6)
        await service.reconcile(request([Fixture.overview(medication)], now: now))
        XCTAssertFalse(client.pending.isEmpty)

        client.settingsValue.authorization = .denied
        let diagnostics = await service.reconcile(request([Fixture.overview(medication)], now: now))

        XCTAssertTrue(client.pending.isEmpty)
        XCTAssertEqual(diagnostics.issue, .permissionDenied)
        XCTAssertNil(diagnostics.scheduledThrough)

        client.settingsValue.authorization = .authorized
        let restored = await service.reconcile(request([Fixture.overview(medication)], now: now))
        XCTAssertFalse(client.pending.isEmpty, "Re-enabling permission reschedules on the next reconcile")
        XCTAssertNil(restored.issue)
    }

    func testNotRequestedPermissionIsAnIssueOnlyWhenRemindersAreOn() async {
        let client = FakeNotificationClient()
        client.settingsValue.authorization = .notDetermined
        let service = makeService(client)
        let now = Fixture.date(2026, 5, 1, 6)

        let withReminder = await service.reconcile(request(
            [Fixture.overview(Fixture.medication(schedule: Fixture.daily(8 * 60)))],
            now: now
        ))
        let withoutReminder = await service.reconcile(request(
            [Fixture.overview(Fixture.medication(schedule: Fixture.daily(8 * 60), reminderEnabled: false))],
            now: now
        ))

        XCTAssertEqual(withReminder.issue, .permissionNotRequested)
        XCTAssertNil(withoutReminder.issue)
    }

    func testOtherOwnersAndLegacyRequestsAreRemoved() async {
        let client = FakeNotificationClient()
        let otherOwnerID = MedicationNotificationPlanner.identifier(ownerID: Fixture.ownerB, suffix: "dose.x")
        let legacyID = "\(MedicationNotificationPlanner.legacyIdentifierPrefix)owner.a.medication.b.routine.0"
        let unrelatedID = "diaPilot.medicationAlarms.something"
        client.foreignPending[otherOwnerID] = PendingNotificationInfo(identifier: otherOwnerID, fingerprint: nil, nextFireDate: nil)
        client.foreignPending[legacyID] = PendingNotificationInfo(identifier: legacyID, fingerprint: nil, nextFireDate: nil)
        client.foreignPending[unrelatedID] = PendingNotificationInfo(identifier: unrelatedID, fingerprint: nil, nextFireDate: nil)
        defaults.set(["old-managed-id"], forKey: "diaPilot.managedMedicationNotificationIdentifiers")
        let service = makeService(client)

        await service.reconcile(request([], now: Fixture.date(2026, 5, 1, 6)))

        XCTAssertNil(client.foreignPending[otherOwnerID])
        XCTAssertNil(client.foreignPending[legacyID])
        XCTAssertNotNil(client.foreignPending[unrelatedID], "Priority-reminder fallbacks are managed by the alarm service")
        XCTAssertTrue(client.removedPendingIdentifiers.contains("old-managed-id"))
        XCTAssertNil(defaults.stringArray(forKey: "diaPilot.managedMedicationNotificationIdentifiers"))
    }

    func testSoundChangeReschedulesPendingRequests() async {
        let client = FakeNotificationClient()
        let service = makeService(client)
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60))
        let now = Fixture.date(2026, 5, 1, 6)
        await service.reconcile(request([Fixture.overview(medication)], now: now))
        client.resetRecording()

        defaults.set(ReminderSound.gentle.rawValue, forKey: AppPreferences.reminderSoundKey)
        await service.reconcile(request([Fixture.overview(medication)], now: now))

        XCTAssertFalse(client.addedIdentifiers.isEmpty)
        XCTAssertTrue(client.pending.values.allSatisfy { $0.sound == .gentle })
    }

    func testFailuresAreCountedAndRetriedNextPass() async throws {
        let client = FakeNotificationClient()
        let service = makeService(client)
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60))
        let now = Fixture.date(2026, 5, 1, 6)
        let plan = MedicationNotificationPlanner.plan(
            ownerID: Fixture.ownerA,
            medications: [Fixture.overview(medication)],
            actions: [],
            now: now,
            calendar: utc,
            reservedSlots: 1,
            locale: Locale(identifier: "en_US_POSIX")
        )
        let failing = try XCTUnwrap(plan.notifications.first { $0.kind == .dose }).identifier
        client.failingIdentifiers = [failing]

        let failed = await service.reconcile(request([Fixture.overview(medication)], now: now))
        XCTAssertEqual(failed.failedCount, 1)
        XCTAssertEqual(failed.issue, .schedulingFailed(count: 1))

        client.failingIdentifiers = []
        let recovered = await service.reconcile(request([Fixture.overview(medication)], now: now))
        XCTAssertEqual(recovered.failedCount, 0)
        XCTAssertNotNil(client.pending[failing])
    }

    func testDiagnosticsReportNextPendingRequestNotDelivery() async {
        let client = FakeNotificationClient()
        let service = makeService(client)
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60))
        let now = Fixture.date(2026, 5, 1, 6)

        let diagnostics = await service.reconcile(request([Fixture.overview(medication)], now: now))

        XCTAssertEqual(diagnostics.nextReminder, Fixture.date(2026, 5, 1, 8))
        XCTAssertEqual(diagnostics.remindersRequested, 1)
        XCTAssertEqual(diagnostics.lastReconciledAt, now)
        XCTAssertEqual(diagnostics.pendingCount, client.pending.count)
    }

    func testDeactivateRemovesEverythingAndTestNotificationNeedsPermission() async {
        let client = FakeNotificationClient()
        let service = makeService(client)
        let medication = Fixture.medication(schedule: Fixture.daily(8 * 60))
        await service.reconcile(request([Fixture.overview(medication)], now: Fixture.date(2026, 5, 1, 6)))

        service.deactivate()
        XCTAssertTrue(client.pending.isEmpty)

        let scheduled = await service.scheduleTestNotification(ownerID: Fixture.ownerA)
        XCTAssertEqual(scheduled, .scheduled)
        XCTAssertNotNil(client.pending[MedicationNotificationPlanner.testIdentifier])

        client.settingsValue.authorization = .denied
        let refused = await service.scheduleTestNotification(ownerID: Fixture.ownerA)
        XCTAssertEqual(refused, .notAuthorized)
    }

    func testReconcileLeavesUserTriggeredTestNotificationAlone() async {
        let client = FakeNotificationClient()
        let service = makeService(client)
        _ = await service.scheduleTestNotification(ownerID: Fixture.ownerA)

        await service.reconcile(request([], now: Fixture.date(2026, 5, 1, 6)))

        XCTAssertNotNil(client.pending[MedicationNotificationPlanner.testIdentifier])
    }
}
