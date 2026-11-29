import Foundation
@preconcurrency import UserNotifications

/// The Sendable subset of a notification response that diaPilot acts on.
struct NotificationResponseInput: Equatable, Sendable {
    let actionIdentifier: String
    let ownerID: UUID?
    let medicationID: UUID?
    let occurrenceKey: String?
    let scheduledAt: Date?
    let kind: String?

    init(
        actionIdentifier: String,
        ownerID: UUID?,
        medicationID: UUID?,
        occurrenceKey: String?,
        scheduledAt: Date?,
        kind: String?
    ) {
        self.actionIdentifier = actionIdentifier
        self.ownerID = ownerID
        self.medicationID = medicationID
        self.occurrenceKey = occurrenceKey
        self.scheduledAt = scheduledAt
        self.kind = kind
    }

    init(actionIdentifier: String, userInfo: [AnyHashable: Any]) {
        self.actionIdentifier = actionIdentifier
        ownerID = (userInfo[NotificationPayloadKey.ownerID] as? String).flatMap(UUID.init(uuidString:))
        medicationID = (userInfo[NotificationPayloadKey.medicationID] as? String).flatMap(UUID.init(uuidString:))
        occurrenceKey = userInfo[NotificationPayloadKey.occurrenceKey] as? String
        scheduledAt = (userInfo[NotificationPayloadKey.scheduledAt] as? Double).map(Date.init(timeIntervalSince1970:))
        kind = userInfo[NotificationPayloadKey.kind] as? String
    }
}

enum NotificationResponseOutcome: Equatable, Sendable {
    case navigated(DiaPilotDeepLink)
    case snoozed(until: Date)
    case skipped
    /// Dismissed, malformed, stale, or for an owner who is not signed in on this device.
    case ignored
}

/// Persists which owner's reminders are currently allowed to act, so a notification
/// action handled during a background launch respects the same account isolation as the UI.
enum ReminderSession {
    private static let key = "diaPilot.reminders.activeOwnerID"

    static func activeOwnerID(defaults: UserDefaults = AppPreferences.sharedDefaults) -> UUID? {
        defaults.string(forKey: key).flatMap(UUID.init(uuidString:))
    }

    static func setActiveOwnerID(_ ownerID: UUID?, defaults: UserDefaults = AppPreferences.sharedDefaults) {
        if let ownerID {
            defaults.set(ownerID.uuidString, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}

/// Routes notification taps and actions. Rules:
/// - Opening or dismissing a notification never records a dose.
/// - "Log Dose…" only opens a pre-filled Log sheet; the user confirms Save.
/// - Snooze and Skip write an explicit, persisted occurrence action and then reconcile,
///   so repeated snoozes replace the same follow-up request instead of adding more.
@MainActor
final class NotificationResponseHandler: NSObject, UNUserNotificationCenterDelegate {
    static let snoozeInterval: TimeInterval = 10 * 60

    private let repository: any MedicationRepository
    private let reminderService: any MedicationReminderServicing
    private let deepLinkRouter: DiaPilotDeepLinkRouter
    private let activeOwnerID: () -> UUID?
    private let now: () -> Date
    /// Lets the visible store refresh after a background action changed data.
    var onDataChanged: (() async -> Void)?

    init(
        repository: any MedicationRepository,
        reminderService: any MedicationReminderServicing,
        deepLinkRouter: DiaPilotDeepLinkRouter,
        activeOwnerID: @escaping () -> UUID? = { ReminderSession.activeOwnerID() },
        now: @escaping () -> Date = { Date.now }
    ) {
        self.repository = repository
        self.reminderService = reminderService
        self.deepLinkRouter = deepLinkRouter
        self.activeOwnerID = activeOwnerID
        self.now = now
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        // With a delegate installed, a delegate that doesn't implement this method gets
        // `UNNotificationPresentationOptionNone` (Apple docs), so reminders would be hidden
        // while diaPilot is open. Present them like any other notification.
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let input = NotificationResponseInput(
            actionIdentifier: response.actionIdentifier,
            userInfo: response.notification.request.content.userInfo
        )
        await handle(input)
    }

    @discardableResult
    func handle(_ input: NotificationResponseInput) async -> NotificationResponseOutcome {
        switch input.actionIdentifier {
        case UNNotificationDismissActionIdentifier:
            return .ignored
        case UNNotificationDefaultActionIdentifier:
            return navigate(to: defaultDestination(for: input))
        case NotificationActionID.logDose:
            guard isForActiveOwner(input), let medicationID = input.medicationID else { return .ignored }
            return navigate(to: .quickLog(medicationID))
        case NotificationActionID.snooze:
            let until = now().addingTimeInterval(Self.snoozeInterval)
            return await record(.snoozed, snoozedUntil: until, for: input) ? .snoozed(until: until) : .ignored
        case NotificationActionID.skip:
            return await record(.skipped, snoozedUntil: nil, for: input) ? .skipped : .ignored
        default:
            return .ignored
        }
    }

    private func defaultDestination(for input: NotificationResponseInput) -> DiaPilotDeepLink {
        if input.kind == MedicationNotificationKind.expiration.rawValue,
           isForActiveOwner(input),
           let medicationID = input.medicationID {
            return .medication(medicationID)
        }
        return .home
    }

    private func navigate(to deepLink: DiaPilotDeepLink) -> NotificationResponseOutcome {
        _ = deepLinkRouter.handle(deepLink.url)
        return .navigated(deepLink)
    }

    private func isForActiveOwner(_ input: NotificationResponseInput) -> Bool {
        guard let ownerID = input.ownerID, let active = activeOwnerID() else { return false }
        return ownerID == active
    }

    private func record(
        _ kind: OccurrenceActionKind,
        snoozedUntil: Date?,
        for input: NotificationResponseInput
    ) async -> Bool {
        guard
            isForActiveOwner(input),
            let ownerID = input.ownerID,
            let medicationID = input.medicationID,
            let key = input.occurrenceKey,
            let scheduledAt = input.scheduledAt
        else { return false }

        let timestamp = now()
        do {
            // Do not act on an occurrence that was logged after the notification was shown.
            let overviews = try await repository.medicationOverviews(ownerID: ownerID, asOf: timestamp)
            guard let overview = overviews.first(where: {
                $0.id == medicationID && $0.medication.lifecycleState == .active
            }) else { return false }
            let occurrence = DoseOccurrence(
                medicationID: medicationID,
                scheduledAt: scheduledAt,
                dayKey: String(key.split(separator: "|").dropFirst().first ?? ""),
                minuteOfDay: Int(key.split(separator: "|").last ?? "") ?? 0
            )
            guard occurrence.key == key else { return false }
            if DoseOccurrencePlanner.match(
                [occurrence],
                logs: overview.logs,
                calendar: .autoupdatingCurrent
            )[key] != nil {
                return false
            }

            try await repository.saveOccurrenceAction(
                OccurrenceAction(
                    id: UUID(),
                    ownerID: ownerID,
                    medicationID: medicationID,
                    occurrenceKey: key,
                    scheduledAt: scheduledAt,
                    kind: kind,
                    snoozedUntil: snoozedUntil,
                    createdAt: timestamp,
                    updatedAt: timestamp
                ),
                ownerID: ownerID
            )
            let actions = try await repository.occurrenceActions(
                ownerID: ownerID,
                since: timestamp.addingTimeInterval(-2 * 24 * 60 * 60)
            )
            await reminderService.reconcile(ReminderReconcileRequest(
                ownerID: ownerID,
                medications: overviews,
                actions: actions,
                now: timestamp,
                reservedSlots: ReminderBudget.reservedSlots(ownerID: ownerID, medications: overviews)
            ))
            await onDataChanged?()
            return true
        } catch {
            return false
        }
    }
}
