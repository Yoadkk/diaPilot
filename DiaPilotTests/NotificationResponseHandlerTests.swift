import UserNotifications
import XCTest
@testable import DiaPilot

@MainActor
final class NotificationResponseHandlerTests: XCTestCase {
    private let utc = Fixture.calendar()

    private struct Harness {
        let container: AppContainer
        let client: FakeNotificationClient
        let reminders: LocalMedicationReminderService
        let handler: NotificationResponseHandler
        let medication: Medication
        let occurrence: DoseOccurrence
    }

    private func makeHarness(
        activeOwner: UUID? = Fixture.ownerA,
        now: Date = Date.now
    ) async throws -> Harness {
        let container = try AppContainer(inMemory: true, reminderService: ReminderServiceSpy())
        let client = FakeNotificationClient()
        let suite = "diaPilot.tests.handler.\(UUID().uuidString)"
        let reminders = LocalMedicationReminderService(
            client: client,
            defaults: UserDefaults(suiteName: suite)!,
            calendarProvider: { Calendar.autoupdatingCurrent },
            localeProvider: { Locale(identifier: "en_US_POSIX") }
        )
        let calendar = Calendar.autoupdatingCurrent
        let medication = Fixture.medication(
            schedule: Fixture.daily(23 * 60 + 59),
            createdAt: calendar.date(byAdding: .day, value: -3, to: now)!
        )
        try await container.medicationRepository.createMedication(medication, ownerID: Fixture.ownerA)
        let occurrence = DoseOccurrencePlanner.occurrences(
            for: medication,
            in: DateInterval(start: calendar.startOfDay(for: now), end: calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!),
            calendar: calendar
        )[0]
        let handler = NotificationResponseHandler(
            repository: container.medicationRepository,
            reminderService: reminders,
            deepLinkRouter: container.deepLinkRouter,
            activeOwnerID: { activeOwner },
            now: { now }
        )
        return Harness(
            container: container,
            client: client,
            reminders: reminders,
            handler: handler,
            medication: medication,
            occurrence: occurrence
        )
    }

    private func input(_ action: String, _ harness: Harness, ownerID: UUID = Fixture.ownerA) -> NotificationResponseInput {
        NotificationResponseInput(
            actionIdentifier: action,
            ownerID: ownerID,
            medicationID: harness.medication.id,
            occurrenceKey: harness.occurrence.key,
            scheduledAt: harness.occurrence.scheduledAt,
            kind: MedicationNotificationKind.dose.rawValue
        )
    }

    private func logCount(_ harness: Harness) async throws -> Int {
        try await harness.container.medicationRepository
            .medicationOverviews(ownerID: Fixture.ownerA, asOf: .now)
            .flatMap(\.logs).count
    }

    func testOpeningOrDismissingNeverRecordsADose() async throws {
        let harness = try await makeHarness()

        let opened = await harness.handler.handle(input(UNNotificationDefaultActionIdentifier, harness))
        let dismissed = await harness.handler.handle(input(UNNotificationDismissActionIdentifier, harness))

        XCTAssertEqual(opened, .navigated(.home))
        XCTAssertEqual(dismissed, .ignored)
        XCTAssertEqual(harness.container.deepLinkRouter.pendingDeepLink, .home)
        let records = try await logCount(harness)
        XCTAssertEqual(records, 0)
        let actions = try await harness.container.medicationRepository.occurrenceActions(ownerID: Fixture.ownerA, since: .distantPast)
        XCTAssertTrue(actions.isEmpty)
    }

    func testLogDoseActionOnlyOpensThePrefilledLogSheet() async throws {
        let harness = try await makeHarness()

        let outcome = await harness.handler.handle(input(NotificationActionID.logDose, harness))

        XCTAssertEqual(outcome, .navigated(.quickLog(harness.medication.id)))
        let records = try await logCount(harness)
        XCTAssertEqual(records, 0, "Logging requires the user to confirm Save in the app")
    }

    func testRepeatedSnoozeKeepsOneActionAndOneFollowUp() async throws {
        let harness = try await makeHarness()

        let first = await harness.handler.handle(input(NotificationActionID.snooze, harness))
        let second = await harness.handler.handle(input(NotificationActionID.snooze, harness))

        guard case .snoozed = first, case .snoozed = second else {
            return XCTFail("Expected both snoozes to be recorded, got \(first) and \(second)")
        }
        let actions = try await harness.container.medicationRepository.occurrenceActions(ownerID: Fixture.ownerA, since: .distantPast)
        XCTAssertEqual(actions.count, 1)
        XCTAssertEqual(actions.first?.kind, .snoozed)
        let snoozes = harness.client.pendingNotifications.filter { $0.kind == .snooze }
        XCTAssertEqual(snoozes.count, 1)
        XCTAssertEqual(snoozes.first?.occurrence?.key, harness.occurrence.key)
        XCTAssertNil(
            harness.client.pendingNotifications.first { $0.kind == .dose && $0.occurrence?.key == harness.occurrence.key },
            "The snoozed occurrence's original reminder is replaced, not duplicated"
        )
        let records = try await logCount(harness)
        XCTAssertEqual(records, 0)
    }

    func testSkipRecordsAnExplicitSkip() async throws {
        let harness = try await makeHarness()

        let outcome = await harness.handler.handle(input(NotificationActionID.skip, harness))

        XCTAssertEqual(outcome, .skipped)
        let actions = try await harness.container.medicationRepository.occurrenceActions(ownerID: Fixture.ownerA, since: .distantPast)
        XCTAssertEqual(actions.map(\.kind), [.skipped])
    }

    func testActionsForAnotherOrSignedOutOwnerAreIgnored() async throws {
        let signedOut = try await makeHarness(activeOwner: nil)
        let otherOwner = try await makeHarness(activeOwner: Fixture.ownerB)

        let a = await signedOut.handler.handle(input(NotificationActionID.snooze, signedOut))
        let b = await otherOwner.handler.handle(input(NotificationActionID.skip, otherOwner))
        let c = await otherOwner.handler.handle(input(NotificationActionID.logDose, otherOwner))

        XCTAssertEqual(a, .ignored)
        XCTAssertEqual(b, .ignored)
        XCTAssertEqual(c, .ignored)
        XCTAssertTrue(otherOwner.client.pending.isEmpty)
    }

    func testSkipIsIgnoredWhenTheDoseWasAlreadyLogged() async throws {
        let harness = try await makeHarness()
        let log = Fixture.log(harness.medication, at: harness.occurrence.scheduledAt.addingTimeInterval(-60))
        try await harness.container.medicationRepository.createDoseLog(log, ownerID: Fixture.ownerA)

        let outcome = await harness.handler.handle(input(NotificationActionID.skip, harness))

        XCTAssertEqual(outcome, .ignored)
    }

    func testMalformedPayloadIsIgnored() async throws {
        let harness = try await makeHarness()
        let parsed = NotificationResponseInput(
            actionIdentifier: NotificationActionID.snooze,
            userInfo: ["ownerID": "not-a-uuid", "occurrenceKey": 42]
        )

        let outcome = await harness.handler.handle(parsed)

        XCTAssertEqual(outcome, .ignored)
        XCTAssertNil(parsed.ownerID)
        XCTAssertNil(parsed.occurrenceKey)
    }

    func testExpirationNotificationOpensItsMedication() async throws {
        let harness = try await makeHarness()
        let expiration = NotificationResponseInput(
            actionIdentifier: UNNotificationDefaultActionIdentifier,
            ownerID: Fixture.ownerA,
            medicationID: harness.medication.id,
            occurrenceKey: nil,
            scheduledAt: nil,
            kind: MedicationNotificationKind.expiration.rawValue
        )

        let outcome = await harness.handler.handle(expiration)

        XCTAssertEqual(outcome, .navigated(.medication(harness.medication.id)))
    }
}
