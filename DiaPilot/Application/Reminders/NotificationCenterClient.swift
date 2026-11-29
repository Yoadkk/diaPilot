import Foundation
@preconcurrency import UserNotifications

enum NotificationAuthorizationState: String, Equatable, Sendable {
    case notDetermined
    case denied
    case authorized
    case provisional
    case ephemeral

    var allowsScheduling: Bool {
        switch self {
        case .authorized, .provisional, .ephemeral: true
        case .notDetermined, .denied: false
        }
    }
}

/// A Sendable snapshot of the parts of `UNNotificationSettings` that affect reminders.
struct NotificationSettingsSnapshot: Equatable, Sendable {
    var authorization: NotificationAuthorizationState
    var alertsEnabled: Bool
    var soundsEnabled: Bool
    var lockScreenEnabled: Bool

    static let unknown = NotificationSettingsSnapshot(
        authorization: .notDetermined,
        alertsEnabled: false,
        soundsEnabled: false,
        lockScreenEnabled: false
    )
}

struct PendingNotificationInfo: Equatable, Sendable {
    let identifier: String
    let fingerprint: String?
    let nextFireDate: Date?
}

/// The notification-center surface the reminder service depends on. Injected so
/// scheduling, reconciliation, and action handling are testable without the system.
@MainActor
protocol NotificationCenterClient: AnyObject {
    func settings() async -> NotificationSettingsSnapshot
    func requestAuthorization() async throws -> Bool
    func pendingRequests() async -> [PendingNotificationInfo]
    func deliveredIdentifiers() async -> [String]
    func add(_ notification: PlannedNotification, fingerprint: String, sound: ReminderSound) async throws
    func removePending(identifiers: [String])
    func removeDelivered(identifiers: [String])
    func removeAll()
    func registerCategories(locale: Locale)
}

@MainActor
final class SystemNotificationCenterClient: NotificationCenterClient {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func settings() async -> NotificationSettingsSnapshot {
        let settings = await center.notificationSettings()
        let authorization: NotificationAuthorizationState = switch settings.authorizationStatus {
        case .authorized: .authorized
        case .provisional: .provisional
        case .ephemeral: .ephemeral
        case .denied: .denied
        case .notDetermined: .notDetermined
        @unknown default: .denied
        }
        return NotificationSettingsSnapshot(
            authorization: authorization,
            alertsEnabled: settings.alertSetting == .enabled,
            soundsEnabled: settings.soundSetting == .enabled,
            lockScreenEnabled: settings.lockScreenSetting == .enabled
        )
    }

    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound])
    }

    func pendingRequests() async -> [PendingNotificationInfo] {
        let requests = await center.pendingNotificationRequests()
        return requests.map { request in
            let fireDate: Date? = if let calendar = request.trigger as? UNCalendarNotificationTrigger {
                calendar.nextTriggerDate()
            } else if let interval = request.trigger as? UNTimeIntervalNotificationTrigger {
                interval.nextTriggerDate()
            } else {
                nil
            }
            return PendingNotificationInfo(
                identifier: request.identifier,
                fingerprint: request.content.userInfo[NotificationPayloadKey.fingerprint] as? String,
                nextFireDate: fireDate
            )
        }
    }

    func deliveredIdentifiers() async -> [String] {
        await center.deliveredNotifications().map(\.request.identifier)
    }

    func add(_ notification: PlannedNotification, fingerprint: String, sound: ReminderSound) async throws {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.categoryIdentifier = notification.categoryID
        content.threadIdentifier = "diaPilot.medication"
        content.sound = Self.notificationSound(sound)
        content.interruptionLevel = .active
        var userInfo: [String: Any] = [
            NotificationPayloadKey.ownerID: notification.ownerID.uuidString,
            NotificationPayloadKey.kind: notification.kind.rawValue,
            NotificationPayloadKey.fingerprint: fingerprint
        ]
        if let medicationID = notification.medicationID {
            userInfo[NotificationPayloadKey.medicationID] = medicationID.uuidString
        }
        if let occurrence = notification.occurrence {
            userInfo[NotificationPayloadKey.occurrenceKey] = occurrence.key
            userInfo[NotificationPayloadKey.scheduledAt] = occurrence.scheduledAt.timeIntervalSince1970
        }
        content.userInfo = userInfo

        let trigger: UNNotificationTrigger = switch notification.trigger {
        case let .calendar(components):
            UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        case let .interval(seconds):
            UNTimeIntervalNotificationTrigger(timeInterval: max(seconds, 1), repeats: false)
        }
        try await center.add(UNNotificationRequest(
            identifier: notification.identifier,
            content: content,
            trigger: trigger
        ))
    }

    func removePending(identifiers: [String]) {
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func removeDelivered(identifiers: [String]) {
        guard !identifiers.isEmpty else { return }
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    func removeAll() {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    func registerCategories(locale: Locale) {
        let logDose = UNNotificationAction(
            identifier: NotificationActionID.logDose,
            title: String(localized: "Log Dose…", locale: locale),
            // Opens the app on a pre-filled Log sheet; the user still confirms Save.
            options: [.foreground],
            icon: UNNotificationActionIcon(systemImageName: "plus.circle")
        )
        let snooze = UNNotificationAction(
            identifier: NotificationActionID.snooze,
            title: String(localized: "Snooze 10 Minutes", locale: locale),
            options: [],
            icon: UNNotificationActionIcon(systemImageName: "zzz")
        )
        let skip = UNNotificationAction(
            identifier: NotificationActionID.skip,
            title: String(localized: "Skip This Dose", locale: locale),
            options: [.authenticationRequired],
            icon: UNNotificationActionIcon(systemImageName: "forward.end")
        )
        center.setNotificationCategories([
            UNNotificationCategory(
                identifier: NotificationCategoryID.dose,
                actions: [logDose, snooze, skip],
                intentIdentifiers: [],
                options: []
            ),
            UNNotificationCategory(
                identifier: NotificationCategoryID.checkIn,
                actions: [],
                intentIdentifiers: [],
                options: []
            ),
            UNNotificationCategory(
                identifier: NotificationCategoryID.general,
                actions: [],
                intentIdentifiers: [],
                options: []
            )
        ])
    }

    static func notificationSound(_ sound: ReminderSound) -> UNNotificationSound {
        guard let filename = sound.bundledFilename else { return .default }
        return UNNotificationSound(named: UNNotificationSoundName(rawValue: filename))
    }
}
