import Foundation

struct ReminderReconcileRequest: Sendable {
    let ownerID: UUID
    let medications: [MedicationOverview]
    let actions: [OccurrenceAction]
    let now: Date
    /// Pending-request slots used by other features (priority-reminder fallbacks).
    let reservedSlots: Int
}

enum ReminderIssue: Equatable, Sendable {
    case permissionNotRequested
    case permissionDenied
    case alertsDisabled
    case schedulingFailed(count: Int)
    case budgetExceeded(count: Int)
}

/// What diaPilot knows about reminder scheduling. "Scheduled" means the system accepted
/// a request; it never means a notification was delivered or seen.
struct ReminderDiagnostics: Equatable, Sendable {
    var settings: NotificationSettingsSnapshot
    /// Planned medications with reminders turned on.
    var remindersRequested: Int
    var pendingCount: Int
    var nextReminder: Date?
    var scheduledThrough: Date?
    var truncatedCount: Int
    var failedCount: Int
    var lastErrorDescription: String?
    var lastReconciledAt: Date?

    static let initial = ReminderDiagnostics(
        settings: .unknown,
        remindersRequested: 0,
        pendingCount: 0,
        nextReminder: nil,
        scheduledThrough: nil,
        truncatedCount: 0,
        failedCount: 0,
        lastErrorDescription: nil,
        lastReconciledAt: nil
    )

    /// The most important problem preventing reminders, if any reminder is turned on.
    var issue: ReminderIssue? {
        guard remindersRequested > 0 else { return nil }
        switch settings.authorization {
        case .notDetermined: return .permissionNotRequested
        case .denied: return .permissionDenied
        case .authorized, .provisional, .ephemeral: break
        }
        if !settings.alertsEnabled && !settings.lockScreenEnabled { return .alertsDisabled }
        if failedCount > 0 { return .schedulingFailed(count: failedCount) }
        if truncatedCount > 0 { return .budgetExceeded(count: truncatedCount) }
        return nil
    }
}

enum TestNotificationResult: Equatable, Sendable {
    case scheduled
    case notAuthorized
    case failed
}

@MainActor
protocol MedicationReminderServicing: AnyObject {
    func requestAuthorization() async -> Bool
    /// Idempotently converges pending system requests to the reminder plan.
    @discardableResult
    func reconcile(_ request: ReminderReconcileRequest) async -> ReminderDiagnostics
    /// Fresh authorization and pending-request state without changing anything.
    func diagnostics(ownerID: UUID?, remindersRequested: Int) async -> ReminderDiagnostics
    func scheduleTestNotification(ownerID: UUID) async -> TestNotificationResult
    /// Removes every pending and delivered reminder (sign-out, account deletion).
    func deactivate()
}

@MainActor
final class LocalMedicationReminderService: MedicationReminderServicing {
    private let client: any NotificationCenterClient
    private let defaults: UserDefaults
    private let calendarProvider: () -> Calendar
    private let localeProvider: () -> Locale
    private let legacyManagedIdentifiersKey = "diaPilot.managedMedicationNotificationIdentifiers"
    /// Reconcile and deactivate run strictly in call order, so a reconcile suspended on
    /// the notification center can never resume after a sign-out and reschedule reminders.
    private var tail: Task<Void, Never>?
    private var last = ReminderDiagnostics.initial

    init(
        client: (any NotificationCenterClient)? = nil,
        defaults: UserDefaults = AppPreferences.sharedDefaults,
        calendarProvider: @escaping () -> Calendar = { Calendar.autoupdatingCurrent },
        localeProvider: @escaping () -> Locale = { AppPreferences.localizationLocale }
    ) {
        self.client = client ?? SystemNotificationCenterClient()
        self.defaults = defaults
        self.calendarProvider = calendarProvider
        self.localeProvider = localeProvider
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await client.requestAuthorization()
        } catch {
            return false
        }
    }

    @discardableResult
    func reconcile(_ request: ReminderReconcileRequest) async -> ReminderDiagnostics {
        let previous = tail
        let task = Task { @MainActor [weak self] () -> ReminderDiagnostics in
            await previous?.value
            guard let self else { return .initial }
            return await self.performReconcile(request)
        }
        tail = Task { _ = await task.value }
        return await task.value
    }

    func diagnostics(ownerID: UUID?, remindersRequested: Int) async -> ReminderDiagnostics {
        var result = last
        result.settings = await client.settings()
        result.remindersRequested = remindersRequested
        let pending = await ownedPending(ownerID: ownerID)
        result.pendingCount = pending.count
        result.nextReminder = pending.compactMap(\.nextFireDate).min()
        return result
    }

    func scheduleTestNotification(ownerID: UUID) async -> TestNotificationResult {
        // Run after any queued reconcile or sign-out cleanup so it is never swept away.
        await tail?.value
        let settings = await client.settings()
        guard settings.authorization.allowsScheduling else { return .notAuthorized }
        let locale = localeProvider()
        client.registerCategories(locale: locale)
        let notification = PlannedNotification(
            identifier: MedicationNotificationPlanner.testIdentifier,
            kind: .test,
            ownerID: ownerID,
            medicationID: nil,
            occurrence: nil,
            title: String(localized: "diaPilot test notification", locale: locale),
            body: String(
                localized: "If you can see this, notifications from diaPilot can reach this iPhone.",
                locale: locale
            ),
            categoryID: NotificationCategoryID.general,
            trigger: .interval(5),
            fireDate: Date.now.addingTimeInterval(5)
        )
        do {
            try await client.add(
                notification,
                fingerprint: notification.fingerprint,
                sound: ReminderSound.load(from: defaults)
            )
            return .scheduled
        } catch {
            return .failed
        }
    }

    func deactivate() {
        client.removeAll()
        last = .initial
        defaults.removeObject(forKey: legacyManagedIdentifiersKey)
        // Clean up again after any in-flight reconcile has finished.
        let previous = tail
        tail = Task { @MainActor [weak self] in
            await previous?.value
            self?.client.removeAll()
        }
    }

    // MARK: - Reconciliation

    private func performReconcile(_ request: ReminderReconcileRequest) async -> ReminderDiagnostics {
        let locale = localeProvider()
        let calendar = calendarProvider()
        client.registerCategories(locale: locale)
        removeLegacyManagedRequests()

        let settings = await client.settings()
        let plan = MedicationNotificationPlanner.plan(
            ownerID: request.ownerID,
            medications: request.medications,
            actions: request.actions,
            now: request.now,
            calendar: calendar,
            // One slot stays free for a user-triggered test notification.
            reservedSlots: request.reservedSlots + 1,
            locale: locale
        )
        let sound = ReminderSound.load(from: defaults)
        let desired = settings.authorization.allowsScheduling ? plan.notifications : []
        let desiredByID = Dictionary(
            desired.map { ($0.identifier, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        // Every diaPilot reminder that is not exactly desired is removed: stale occurrences,
        // edited schedules, other owners' leftovers, and legacy repeating requests.
        let pending = await client.pendingRequests().filter(isManagedReminder)
        var keep = Set<String>()
        var remove: [String] = []
        for item in pending {
            if let wanted = desiredByID[item.identifier],
               item.fingerprint == Self.fingerprint(wanted, sound: sound) {
                keep.insert(item.identifier)
            } else {
                remove.append(item.identifier)
            }
        }
        client.removePending(identifiers: remove)

        var failed = 0
        var lastError: String?
        for notification in desired where !keep.contains(notification.identifier) {
            do {
                try await client.add(notification, fingerprint: Self.fingerprint(notification, sound: sound), sound: sound)
            } catch {
                failed += 1
                lastError = error.localizedDescription
            }
        }

        // A reminder already in Notification Center for a dose that is now logged or
        // skipped is no longer useful.
        let delivered = await client.deliveredIdentifiers()
        let resolvedDelivered = delivered.filter { identifier in
            guard isManagedReminder(identifier),
                  let key = Self.occurrenceKey(fromIdentifier: identifier) else { return false }
            return plan.resolvedOccurrenceKeys.contains(key)
        }
        client.removeDelivered(identifiers: resolvedDelivered)

        let after = await ownedPending(ownerID: request.ownerID)
        last = ReminderDiagnostics(
            settings: settings,
            remindersRequested: request.medications.filter {
                $0.medication.ownerID == request.ownerID
                    && $0.medication.lifecycleState == .active
                    && $0.medication.usageType == .scheduled
                    && $0.medication.reminderEnabled
            }.count,
            pendingCount: after.count,
            nextReminder: after.compactMap(\.nextFireDate).min(),
            scheduledThrough: settings.authorization.allowsScheduling ? plan.scheduledThrough : nil,
            truncatedCount: plan.truncatedCount,
            failedCount: failed,
            lastErrorDescription: lastError,
            lastReconciledAt: request.now
        )
        return last
    }

    private func ownedPending(ownerID: UUID?) async -> [PendingNotificationInfo] {
        guard let ownerID else { return [] }
        let prefix = MedicationNotificationPlanner.ownerPrefix(ownerID)
        return await client.pendingRequests().filter { $0.identifier.hasPrefix(prefix) }
    }

    private func isManagedReminder(_ item: PendingNotificationInfo) -> Bool {
        isManagedReminder(item.identifier)
    }

    private func isManagedReminder(_ identifier: String) -> Bool {
        guard identifier != MedicationNotificationPlanner.testIdentifier else { return false }
        return identifier.hasPrefix(MedicationNotificationPlanner.identifierPrefix)
            || identifier.hasPrefix(MedicationNotificationPlanner.legacyIdentifierPrefix)
    }

    /// Releases before occurrence-based reminders tracked their repeating requests in
    /// defaults. Remove those once; their prefix is also swept on every reconcile.
    private func removeLegacyManagedRequests() {
        let identifiers = defaults.stringArray(forKey: legacyManagedIdentifiersKey) ?? []
        guard !identifiers.isEmpty else { return }
        client.removePending(identifiers: identifiers)
        client.removeDelivered(identifiers: identifiers)
        defaults.removeObject(forKey: legacyManagedIdentifiersKey)
    }

    static func fingerprint(_ notification: PlannedNotification, sound: ReminderSound) -> String {
        "\(notification.fingerprint)|\(sound.rawValue)"
    }

    static func occurrenceKey(fromIdentifier identifier: String) -> String? {
        for marker in [".dose.", ".snooze."] {
            if let range = identifier.range(of: marker) {
                return String(identifier[range.upperBound...])
            }
        }
        return nil
    }
}

@MainActor
final class NoopMedicationReminderService: MedicationReminderServicing {
    func requestAuthorization() async -> Bool { true }

    @discardableResult
    func reconcile(_ request: ReminderReconcileRequest) async -> ReminderDiagnostics { .initial }

    func diagnostics(ownerID: UUID?, remindersRequested: Int) async -> ReminderDiagnostics { .initial }

    func scheduleTestNotification(ownerID: UUID) async -> TestNotificationResult { .notAuthorized }

    func deactivate() {}
}

/// Slots consumed by priority-reminder notification fallbacks (iOS versions without
/// AlarmKit), which share the same per-app pending-request limit.
enum ReminderBudget {
    static func reservedSlots(ownerID: UUID, medications: [MedicationOverview]) -> Int {
        guard MedicationAlarmDelivery.current == .notificationFallback else { return 0 }
        return MedicationAlarmPlanner.requests(ownerID: ownerID, medications: medications).count
    }
}
