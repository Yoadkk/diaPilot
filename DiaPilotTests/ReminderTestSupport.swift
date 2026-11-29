import Foundation
@testable import DiaPilot

/// Synthetic fixtures for reminder, occurrence, and analytics tests. Test data only.
enum Fixture {
    static let ownerA = UUID(uuidString: "A0000000-0000-0000-0000-0000000000A1")!
    static let ownerB = UUID(uuidString: "B0000000-0000-0000-0000-0000000000B2")!

    static func calendar(_ identifier: String = "UTC") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier) ?? TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    static func date(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        _ hour: Int = 0,
        _ minute: Int = 0,
        calendar: Calendar = Fixture.calendar()
    ) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    static func daily(_ minutes: Int...) -> MedicationSchedule {
        MedicationSchedule(frequency: .daily, minutesOfDay: minutes, weekday: nil)
    }

    static func weekly(weekday: Int, _ minutes: Int...) -> MedicationSchedule {
        MedicationSchedule(frequency: .weekly, minutesOfDay: minutes, weekday: weekday)
    }

    static func medication(
        id: UUID = UUID(),
        ownerID: UUID = ownerA,
        name: String = "Test Basal",
        schedule: MedicationSchedule? = nil,
        usageType: MedicationUsageType? = nil,
        reminderEnabled: Bool = true,
        createdAt: Date = Fixture.date(2026, 1, 1),
        lifecycleState: MedicationLifecycleState = .active,
        endedAt: Date? = nil,
        unit: DoseUnit = .units,
        defaultDose: Double = 10
    ) -> Medication {
        Medication(
            id: id,
            ownerID: ownerID,
            name: name,
            usageType: usageType ?? (schedule == nil ? .asNeeded : .scheduled),
            deliveryMethod: .oral,
            defaultDose: defaultDose,
            doseUnit: unit,
            schedule: schedule,
            reminderEnabled: reminderEnabled,
            alarm: nil,
            startedAt: createdAt,
            createdAt: createdAt,
            updatedAt: createdAt,
            lifecycleState: lifecycleState,
            endedAt: endedAt
        )
    }

    static func overview(
        _ medication: Medication,
        logs: [DoseLog] = [],
        instance: Pen? = nil
    ) -> MedicationOverview {
        MedicationOverview(
            medication: medication,
            currentInstance: instance,
            expirationPresentation: .noKnownExpiration,
            effectiveExpirationDate: instance.flatMap { ExpirationPolicy.effectiveExpiration(for: $0) },
            expirationProgress: nil,
            completion: .notConfigured,
            logs: logs.sorted { $0.timestamp > $1.timestamp }
        )
    }

    static func log(
        _ medication: Medication,
        at timestamp: Date,
        amount: Double = 10,
        unit: DoseUnit? = nil,
        id: UUID = UUID()
    ) -> DoseLog {
        DoseLog(
            id: id,
            ownerID: medication.ownerID,
            medicationID: medication.id,
            medicationName: medication.name,
            penID: nil,
            timestamp: timestamp,
            amount: amount,
            unit: unit ?? medication.doseUnit,
            notes: nil,
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }

    static func pen(
        for medication: Medication,
        openedAt: Date,
        lifetimeDays: Int? = nil,
        printedExpiration: Date? = nil,
        state: PenLifecycleState = .active
    ) -> Pen {
        Pen(
            id: UUID(),
            ownerID: medication.ownerID,
            medicationID: medication.id,
            medicationName: medication.name,
            openedAt: openedAt,
            printedExpirationDate: printedExpiration,
            afterOpeningLifetimeDays: lifetimeDays,
            defaultDose: medication.defaultDose,
            doseUnit: medication.doseUnit,
            schedule: medication.schedule,
            usageType: medication.usageType,
            lifecycleState: state,
            endedAt: nil,
            archivedAt: nil,
            createdAt: openedAt,
            updatedAt: openedAt
        )
    }

    static func action(
        _ kind: OccurrenceActionKind,
        for occurrence: DoseOccurrence,
        ownerID: UUID = ownerA,
        snoozedUntil: Date? = nil,
        at timestamp: Date
    ) -> OccurrenceAction {
        OccurrenceAction(
            id: UUID(),
            ownerID: ownerID,
            medicationID: occurrence.medicationID,
            occurrenceKey: occurrence.key,
            scheduledAt: occurrence.scheduledAt,
            kind: kind,
            snoozedUntil: snoozedUntil,
            createdAt: timestamp,
            updatedAt: timestamp
        )
    }
}

/// In-memory notification center. Records every mutation so tests can assert idempotency.
@MainActor
final class FakeNotificationClient: NotificationCenterClient {
    struct Stored: Equatable {
        let notification: PlannedNotification
        let fingerprint: String
        let sound: ReminderSound
    }

    var settingsValue = NotificationSettingsSnapshot(
        authorization: .authorized,
        alertsEnabled: true,
        soundsEnabled: true,
        lockScreenEnabled: true
    )
    var authorizationResult = true
    var failingIdentifiers: Set<String> = []
    private(set) var pending: [String: Stored] = [:]
    /// Pending requests created outside the planner (legacy or other owners).
    var foreignPending: [String: PendingNotificationInfo] = [:]
    var delivered: Set<String> = []
    private(set) var addedIdentifiers: [String] = []
    private(set) var removedPendingIdentifiers: [String] = []
    private(set) var removedDeliveredIdentifiers: [String] = []
    private(set) var removeAllCount = 0
    private(set) var registeredCategoryCount = 0

    func settings() async -> NotificationSettingsSnapshot { settingsValue }

    func requestAuthorization() async throws -> Bool {
        if authorizationResult {
            settingsValue.authorization = .authorized
        } else {
            settingsValue.authorization = .denied
        }
        return authorizationResult
    }

    func pendingRequests() async -> [PendingNotificationInfo] {
        pending.values.map {
            PendingNotificationInfo(
                identifier: $0.notification.identifier,
                fingerprint: $0.fingerprint,
                nextFireDate: $0.notification.fireDate
            )
        } + Array(foreignPending.values)
    }

    func deliveredIdentifiers() async -> [String] { Array(delivered) }

    func add(_ notification: PlannedNotification, fingerprint: String, sound: ReminderSound) async throws {
        if failingIdentifiers.contains(notification.identifier) {
            throw NSError(domain: "FakeNotificationClient", code: 1)
        }
        pending[notification.identifier] = Stored(notification: notification, fingerprint: fingerprint, sound: sound)
        addedIdentifiers.append(notification.identifier)
    }

    func removePending(identifiers: [String]) {
        for identifier in identifiers {
            pending.removeValue(forKey: identifier)
            foreignPending.removeValue(forKey: identifier)
        }
        removedPendingIdentifiers.append(contentsOf: identifiers)
    }

    func removeDelivered(identifiers: [String]) {
        delivered.subtract(identifiers)
        removedDeliveredIdentifiers.append(contentsOf: identifiers)
    }

    func removeAll() {
        pending.removeAll()
        foreignPending.removeAll()
        delivered.removeAll()
        removeAllCount += 1
    }

    func registerCategories(locale: Locale) {
        registeredCategoryCount += 1
    }

    func resetRecording() {
        addedIdentifiers.removeAll()
        removedPendingIdentifiers.removeAll()
        removedDeliveredIdentifiers.removeAll()
    }

    var pendingNotifications: [PlannedNotification] {
        pending.values.map(\.notification).sorted { $0.fireDate < $1.fireDate }
    }
}

/// Records reconcile calls without touching any notification center.
@MainActor
final class ReminderServiceSpy: MedicationReminderServicing {
    private(set) var deactivateCount = 0
    private(set) var requests: [ReminderReconcileRequest] = []

    func requestAuthorization() async -> Bool { true }

    @discardableResult
    func reconcile(_ request: ReminderReconcileRequest) async -> ReminderDiagnostics {
        requests.append(request)
        return .initial
    }

    func diagnostics(ownerID: UUID?, remindersRequested: Int) async -> ReminderDiagnostics { .initial }

    func scheduleTestNotification(ownerID: UUID) async -> TestNotificationResult { .scheduled }

    func deactivate() { deactivateCount += 1 }
}
