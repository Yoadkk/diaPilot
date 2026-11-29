import Foundation
@preconcurrency import AlarmKit
import SwiftUI
import UserNotifications

enum MedicationNotificationKind: String, Equatable, Sendable {
    case routine
    case missedRoutine
    case expirationTomorrow
}

struct MedicationNotificationRequest: Equatable, Sendable {
    let identifier: String
    let ownerID: UUID
    let medicationID: UUID
    let kind: MedicationNotificationKind
    let title: String
    let body: String
    let dateComponents: DateComponents
    let repeats: Bool
    /// A concrete fire date for one-shot requests. Repeating calendar requests leave this nil.
    let fireDate: Date?
}

enum MedicationNotificationPlanner {
    static let identifierPrefix = "diaPilot.medicationNotifications."

    static func requests(
        ownerID: UUID,
        medications: [MedicationOverview],
        now: Date,
        calendar: Calendar = .current,
        missedRoutineHorizonDays: Int = 14,
        maximumPendingRequests: Int = 60
    ) -> [MedicationNotificationRequest] {
        guard maximumPendingRequests > 0 else { return [] }
        let eligible = medications
            .filter {
                $0.medication.ownerID == ownerID
                    && $0.medication.lifecycleState == .active
                    && $0.currentInstance?.lifecycleState != .finished
            }
            .sorted {
                if $0.medication.name != $1.medication.name {
                    return $0.medication.name.localizedCaseInsensitiveCompare($1.medication.name) == .orderedAscending
                }
                return $0.id.uuidString < $1.id.uuidString
            }

        var repeating: [MedicationNotificationRequest] = []
        var oneShot: [MedicationNotificationRequest] = []

        for overview in eligible {
            let medication = overview.medication
            if medication.usageType == .scheduled,
               medication.reminderEnabled,
               let schedule = medication.schedule,
               schedule.isValid {
                repeating.append(contentsOf: routineRequests(
                    ownerID: ownerID,
                    medication: medication,
                    schedule: schedule
                ))
                oneShot.append(contentsOf: missedRoutineRequests(
                    ownerID: ownerID,
                    overview: overview,
                    schedule: schedule,
                    now: now,
                    calendar: calendar,
                    horizonDays: missedRoutineHorizonDays
                ))
            }

            if let expiration = expirationTomorrowRequest(
                ownerID: ownerID,
                overview: overview,
                now: now,
                calendar: calendar
            ) {
                oneShot.append(expiration)
            }
        }

        repeating.sort { $0.identifier < $1.identifier }
        oneShot.sort {
            if $0.fireDate != $1.fireDate {
                return ($0.fireDate ?? .distantFuture) < ($1.fireDate ?? .distantFuture)
            }
            return $0.identifier < $1.identifier
        }
        return Array((repeating + oneShot).prefix(maximumPendingRequests))
    }

    private static func routineRequests(
        ownerID: UUID,
        medication: Medication,
        schedule: MedicationSchedule
    ) -> [MedicationNotificationRequest] {
        schedule.minutesOfDay.sorted().enumerated().map { index, minutes in
            var components = DateComponents()
            if schedule.frequency == .weekly {
                components.weekday = schedule.weekday
            }
            components.hour = minutes / 60
            components.minute = minutes % 60
            return MedicationNotificationRequest(
                identifier: identifier(
                    ownerID: ownerID,
                    medicationID: medication.id,
                    suffix: "routine.\(index)"
                ),
                ownerID: ownerID,
                medicationID: medication.id,
                kind: .routine,
                title: String(
                    localized: "Medication reminder",
                    locale: AppPreferences.localizationLocale
                ),
                body: String(
                    localized: "A planned medication is due.",
                    locale: AppPreferences.localizationLocale
                ),
                dateComponents: components,
                repeats: true,
                fireDate: nil
            )
        }
    }

    private static func missedRoutineRequests(
        ownerID: UUID,
        overview: MedicationOverview,
        schedule: MedicationSchedule,
        now: Date,
        calendar: Calendar,
        horizonDays: Int
    ) -> [MedicationNotificationRequest] {
        guard horizonDays > 0 else { return [] }
        let medication = overview.medication
        let firstDay = calendar.startOfDay(for: now)
        var requests: [MedicationNotificationRequest] = []

        for offset in 0..<horizonDays {
            guard
                let day = calendar.date(byAdding: .day, value: offset, to: firstDay),
                schedule.isExpected(on: day, calendar: calendar),
                !overview.logs.contains(where: { calendar.isDate($0.timestamp, inSameDayAs: day) }),
                let fireDate = calendar.date(bySettingHour: 23, minute: 0, second: 0, of: day),
                fireDate > now
            else { continue }

            let dayKey = dateKey(day, calendar: calendar)
            requests.append(
                MedicationNotificationRequest(
                    identifier: identifier(
                        ownerID: ownerID,
                        medicationID: medication.id,
                        suffix: "missed.\(dayKey)"
                    ),
                    ownerID: ownerID,
                    medicationID: medication.id,
                    kind: .missedRoutine,
                    title: String(
                        localized: "Medication check-in",
                        locale: AppPreferences.localizationLocale
                    ),
                    body: String(
                        localized: "No dose has been logged for today’s scheduled medication.",
                        locale: AppPreferences.localizationLocale
                    ),
                    dateComponents: fullDateComponents(for: fireDate, calendar: calendar),
                    repeats: false,
                    fireDate: fireDate
                )
            )
        }
        return requests
    }

    private static func expirationTomorrowRequest(
        ownerID: UUID,
        overview: MedicationOverview,
        now: Date,
        calendar: Calendar
    ) -> MedicationNotificationRequest? {
        guard
            let instance = overview.currentInstance,
            instance.lifecycleState == .active,
            let expirationDate = ExpirationPolicy.effectiveExpiration(for: instance, calendar: calendar),
            let reminderDay = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: expirationDate)),
            reminderDay >= calendar.startOfDay(for: now),
            let nineAM = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: reminderDay)
        else { return nil }

        let fireDate: Date
        if nineAM > now {
            fireDate = nineAM
        } else {
            let soon = now.addingTimeInterval(60)
            guard soon < calendar.startOfDay(for: expirationDate) else { return nil }
            fireDate = soon
        }

        return MedicationNotificationRequest(
            identifier: identifier(
                ownerID: ownerID,
                medicationID: overview.id,
                suffix: "expirationTomorrow"
            ),
            ownerID: ownerID,
            medicationID: overview.id,
            kind: .expirationTomorrow,
            title: String(
                localized: "Medication ending soon",
                locale: AppPreferences.localizationLocale
            ),
            body: String(
                localized: "A current medication is expected to reach its in-use expiration tomorrow.",
                locale: AppPreferences.localizationLocale
            ),
            dateComponents: fullDateComponents(for: fireDate, calendar: calendar),
            repeats: false,
            fireDate: fireDate
        )
    }

    private static func identifier(ownerID: UUID, medicationID: UUID, suffix: String) -> String {
        "\(identifierPrefix)owner.\(ownerID.uuidString.lowercased()).medication.\(medicationID.uuidString.lowercased()).\(suffix)"
    }

    private static func dateKey(_ date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }

    private static func fullDateComponents(for date: Date, calendar: Calendar) -> DateComponents {
        calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    }
}

@MainActor
protocol MedicationReminderServicing: AnyObject {
    func requestAuthorization() async -> Bool
    func reconcile(ownerID: UUID, medications: [MedicationOverview], now: Date) async
    func deactivate()
}

@MainActor
final class LocalMedicationReminderService: MedicationReminderServicing {
    private let center: UNUserNotificationCenter
    private let defaults: UserDefaults
    private let managedIdentifiersKey = "diaPilot.managedMedicationNotificationIdentifiers"
    /// Reconcile and deactivate run strictly in call order. Without this, a reconcile that
    /// was suspended on the notification center when the user signed out would resume and
    /// schedule the signed-out owner's reminders again.
    private var tail: Task<Void, Never>?

    init(
        center: UNUserNotificationCenter = .current(),
        defaults: UserDefaults = AppPreferences.sharedDefaults
    ) {
        self.center = center
        self.defaults = defaults
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    func reconcile(ownerID: UUID, medications: [MedicationOverview], now: Date) async {
        let previous = tail
        let task = Task { @MainActor [weak self] in
            await previous?.value
            await self?.performReconcile(ownerID: ownerID, medications: medications, now: now)
        }
        tail = task
        await task.value
    }

    private func performReconcile(ownerID: UUID, medications: [MedicationOverview], now: Date) async {
        removeManagedNotifications()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
                || settings.authorizationStatus == .ephemeral
        else { return }

        let requests = MedicationNotificationPlanner.requests(
            ownerID: ownerID,
            medications: medications,
            now: now
        )
        defaults.set(requests.map(\.identifier), forKey: managedIdentifiersKey)

        for planned in requests {
            let content = UNMutableNotificationContent()
            content.title = planned.title
            content.body = planned.body
            content.sound = notificationSound(ReminderSound.load(from: defaults))
            content.userInfo = [
                "ownerID": planned.ownerID.uuidString,
                "medicationID": planned.medicationID.uuidString,
                "kind": planned.kind.rawValue
            ]
            let trigger = UNCalendarNotificationTrigger(
                dateMatching: planned.dateComponents,
                repeats: planned.repeats
            )
            do {
                try await center.add(
                    UNNotificationRequest(
                        identifier: planned.identifier,
                        content: content,
                        trigger: trigger
                    )
                )
            } catch {
                // The next lifecycle reconciliation retries failed requests.
            }
        }
    }

    func deactivate() {
        removeManagedNotifications()
        // Clean up again once any in-flight reconcile has finished.
        let previous = tail
        tail = Task { @MainActor [weak self] in
            await previous?.value
            self?.removeManagedNotifications()
        }
    }

    private func removeManagedNotifications() {
        let identifiers = defaults.stringArray(forKey: managedIdentifiersKey) ?? []
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
        defaults.removeObject(forKey: managedIdentifiersKey)
    }

    private func notificationSound(_ sound: ReminderSound) -> UNNotificationSound {
        guard let filename = sound.bundledFilename else { return .default }
        return UNNotificationSound(named: UNNotificationSoundName(rawValue: filename))
    }
}

@MainActor
final class NoopMedicationReminderService: MedicationReminderServicing {
    func requestAuthorization() async -> Bool { true }
    func reconcile(ownerID: UUID, medications: [MedicationOverview], now: Date) async {}
    func deactivate() {}
}

enum MedicationAlarmDelivery: Equatable, Sendable {
    case systemAlarm
    case notificationFallback

    static var current: Self {
        if #available(iOS 26.0, *) { .systemAlarm } else { .notificationFallback }
    }

    var permissionDeniedMessage: String {
        switch self {
        case .systemAlarm:
            String(
                localized: "Priority medication reminders are turned off. Enable Alarms for diaPilot in Settings.",
                locale: AppPreferences.localizationLocale
            )
        case .notificationFallback:
            String(
                localized: "Notifications are turned off. Enable notifications for diaPilot in Settings to receive priority medication reminders.",
                locale: AppPreferences.localizationLocale
            )
        }
    }
}

struct MedicationAlarmAuthorizationResult: Equatable, Sendable {
    let isAuthorized: Bool
    let delivery: MedicationAlarmDelivery

    var permissionDeniedMessage: String { delivery.permissionDeniedMessage }
}

struct MedicationAlarmReconcileResult: Equatable, Sendable {
    let failedCount: Int
    let delivery: MedicationAlarmDelivery

    static func success(delivery: MedicationAlarmDelivery) -> Self {
        Self(failedCount: 0, delivery: delivery)
    }

    var isSuccess: Bool { failedCount == 0 }

    var message: String {
        switch delivery {
        case .systemAlarm:
            String(
                localized: "Your medication was saved, but its priority reminder could not be scheduled. Check diaPilot’s Alarms permission in Settings.",
                locale: AppPreferences.localizationLocale
            )
        case .notificationFallback:
            String(
                localized: "Your medication was saved, but its priority reminder could not be scheduled. Check diaPilot’s notification permission in Settings.",
                locale: AppPreferences.localizationLocale
            )
        }
    }
}

struct MedicationAlarmRequest: Equatable, Sendable {
    let id: UUID
    let ownerID: UUID
    let medicationID: UUID
    let medicationName: String
    let schedule: MedicationSchedule

    var fingerprint: String {
        [
            ownerID.uuidString.lowercased(),
            medicationID.uuidString.lowercased(),
            medicationName,
            schedule.frequency.rawValue,
            schedule.minutesOfDay.map(String.init).joined(separator: ","),
            schedule.weekday.map(String.init) ?? "-"
        ].joined(separator: "|")
    }

    func fallbackFingerprint(sound: ReminderSound) -> String {
        "\(fingerprint)|\(sound.rawValue)"
    }
}

enum MedicationAlarmPlanner {
    static func requests(ownerID: UUID, medications: [MedicationOverview]) -> [MedicationAlarmRequest] {
        medications.compactMap { overview in
            let medication = overview.medication
            guard
                medication.ownerID == ownerID,
                medication.lifecycleState == .active,
                medication.usageType == .scheduled,
                overview.currentInstance?.lifecycleState != .finished,
                let alarm = medication.alarm,
                alarm.isEnabled,
                alarm.isValid
            else { return nil }

            return MedicationAlarmRequest(
                id: medication.id,
                ownerID: ownerID,
                medicationID: medication.id,
                medicationName: medication.name,
                schedule: alarm.schedule
            )
        }
        .sorted { $0.id.uuidString < $1.id.uuidString }
    }
}

@MainActor
protocol MedicationAlarmServicing: AnyObject {
    func requestAuthorization() async -> MedicationAlarmAuthorizationResult
    func reconcile(ownerID: UUID, medications: [MedicationOverview]) async -> MedicationAlarmReconcileResult
    func deactivate()
}

@MainActor
final class LocalMedicationAlarmService: MedicationAlarmServicing {
    private let center: UNUserNotificationCenter
    private let defaults: UserDefaults
    private let systemAlarmFingerprintsKey = "diaPilot.managedSystemAlarmFingerprints"
    private let fallbackFingerprintsKey = "diaPilot.managedAlarmNotificationFingerprints"
    private let fallbackIdentifierPrefix = "diaPilot.medicationAlarms."
    /// Serializes reconcile/deactivate for the same reason as the reminder service.
    private var tail: Task<Void, Never>?

    init(
        center: UNUserNotificationCenter = .current(),
        defaults: UserDefaults = AppPreferences.sharedDefaults
    ) {
        self.center = center
        self.defaults = defaults
    }

    func requestAuthorization() async -> MedicationAlarmAuthorizationResult {
        if #available(iOS 26.0, *) {
            do {
                let state = try await AlarmManager.shared.requestAuthorization()
                return MedicationAlarmAuthorizationResult(
                    isAuthorized: state == .authorized,
                    delivery: .systemAlarm
                )
            } catch {
                return MedicationAlarmAuthorizationResult(isAuthorized: false, delivery: .systemAlarm)
            }
        }

        do {
            let authorized = try await center.requestAuthorization(options: [.alert, .sound])
            return MedicationAlarmAuthorizationResult(
                isAuthorized: authorized,
                delivery: .notificationFallback
            )
        } catch {
            return MedicationAlarmAuthorizationResult(
                isAuthorized: false,
                delivery: .notificationFallback
            )
        }
    }

    func reconcile(
        ownerID: UUID,
        medications: [MedicationOverview]
    ) async -> MedicationAlarmReconcileResult {
        let requests = MedicationAlarmPlanner.requests(ownerID: ownerID, medications: medications)
        let previous = tail
        let task = Task { @MainActor [weak self] () -> MedicationAlarmReconcileResult in
            await previous?.value
            guard let self else { return .success(delivery: .current) }
            return await self.performReconcile(requests)
        }
        tail = Task { _ = await task.value }
        return await task.value
    }

    private func performReconcile(
        _ requests: [MedicationAlarmRequest]
    ) async -> MedicationAlarmReconcileResult {
        if #available(iOS 26.0, *) {
            removeFallbackNotifications()
            return await reconcileSystemAlarms(requests)
        }
        return await reconcileFallbackNotifications(requests)
    }

    func deactivate() {
        removeAllManagedAlarms()
        // Clean up again once any in-flight reconcile has finished.
        let previous = tail
        tail = Task { @MainActor [weak self] in
            await previous?.value
            self?.removeAllManagedAlarms()
        }
    }

    private func removeAllManagedAlarms() {
        if #available(iOS 26.0, *) {
            cancelAllSystemAlarms()
        }
        removeFallbackNotifications()
    }

    private func fallbackIdentifier(for id: UUID) -> String {
        "\(fallbackIdentifierPrefix)\(id.uuidString.lowercased())"
    }

    private func storedFingerprints(forKey key: String) -> [String: String] {
        defaults.dictionary(forKey: key) as? [String: String] ?? [:]
    }

    private func removeFallbackNotifications() {
        let stored = storedFingerprints(forKey: fallbackFingerprintsKey)
        let identifiers = stored.keys.compactMap(UUID.init(uuidString:)).map(fallbackIdentifier(for:))
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
        defaults.removeObject(forKey: fallbackFingerprintsKey)
    }

    private func reconcileFallbackNotifications(
        _ requests: [MedicationAlarmRequest]
    ) async -> MedicationAlarmReconcileResult {
        let delivery = MedicationAlarmDelivery.notificationFallback
        let sound = ReminderSound.load(from: defaults)
        let settings = await center.notificationSettings()
        let isAuthorized = settings.authorizationStatus == .authorized
            || settings.authorizationStatus == .provisional
            || settings.authorizationStatus == .ephemeral
        var stored = storedFingerprints(forKey: fallbackFingerprintsKey)
        let desired = Dictionary(uniqueKeysWithValues: requests.map { ($0.id.uuidString, $0) })
        let pendingIDs = Set(await center.pendingNotificationRequests().map(\.identifier))

        for (idString, fingerprint) in Array(stored) {
            guard let id = UUID(uuidString: idString) else {
                stored.removeValue(forKey: idString)
                continue
            }
            let identifier = fallbackIdentifier(for: id)
            let desiredFingerprint = desired[idString].map { $0.fallbackFingerprint(sound: sound) }
            if desiredFingerprint != fingerprint {
                center.removePendingNotificationRequests(withIdentifiers: [identifier])
                center.removeDeliveredNotifications(withIdentifiers: [identifier])
                stored.removeValue(forKey: idString)
            }
        }

        var failedCount = 0
        for request in requests {
            let idString = request.id.uuidString
            let identifier = fallbackIdentifier(for: request.id)
            let fingerprint = request.fallbackFingerprint(sound: sound)
            guard stored[idString] != fingerprint || !pendingIDs.contains(identifier) else { continue }
            guard isAuthorized else {
                failedCount += 1
                continue
            }

            let content = UNMutableNotificationContent()
            content.title = String(
                localized: "Medication reminder",
                locale: AppPreferences.localizationLocale
            )
            content.body = String(
                localized: "Your priority medication reminder is due.",
                locale: AppPreferences.localizationLocale
            )
            content.sound = notificationSound(sound)
            content.interruptionLevel = .timeSensitive
            content.userInfo = [
                "ownerID": request.ownerID.uuidString,
                "medicationID": request.medicationID.uuidString,
                "kind": "medicationAlarmFallback"
            ]
            let minutes = request.schedule.minutesOfDay[0]
            var components = DateComponents()
            components.hour = minutes / 60
            components.minute = minutes % 60
            if request.schedule.frequency == .weekly {
                components.weekday = request.schedule.weekday
            }
            do {
                try await center.add(
                    UNNotificationRequest(
                        identifier: identifier,
                        content: content,
                        trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
                    )
                )
                stored[idString] = fingerprint
            } catch {
                failedCount += 1
                stored.removeValue(forKey: idString)
            }
        }

        defaults.set(stored, forKey: fallbackFingerprintsKey)
        return MedicationAlarmReconcileResult(failedCount: failedCount, delivery: delivery)
    }

    private func notificationSound(_ sound: ReminderSound) -> UNNotificationSound {
        guard let filename = sound.bundledFilename else { return .default }
        return UNNotificationSound(named: UNNotificationSoundName(rawValue: filename))
    }

    @available(iOS 26.0, *)
    private func reconcileSystemAlarms(
        _ requests: [MedicationAlarmRequest]
    ) async -> MedicationAlarmReconcileResult {
        let manager = AlarmManager.shared
        var stored = storedFingerprints(forKey: systemAlarmFingerprintsKey)
        let desired = Dictionary(uniqueKeysWithValues: requests.map { ($0.id.uuidString, $0) })
        let scheduledIDs = Set((try? manager.alarms.map(\.id)) ?? [])

        for (idString, fingerprint) in Array(stored) {
            guard let id = UUID(uuidString: idString) else {
                stored.removeValue(forKey: idString)
                continue
            }
            if desired[idString]?.fingerprint != fingerprint {
                try? manager.cancel(id: id)
                stored.removeValue(forKey: idString)
            }
        }

        var failedCount = 0
        for request in requests {
            let idString = request.id.uuidString
            guard stored[idString] != request.fingerprint || !scheduledIDs.contains(request.id) else { continue }
            guard manager.authorizationState == .authorized else {
                failedCount += 1
                continue
            }

            do {
                _ = try await manager.schedule(
                    id: request.id,
                    configuration: alarmConfiguration(for: request)
                )
                stored[idString] = request.fingerprint
            } catch {
                failedCount += 1
                stored.removeValue(forKey: idString)
            }
        }

        defaults.set(stored, forKey: systemAlarmFingerprintsKey)
        return MedicationAlarmReconcileResult(failedCount: failedCount, delivery: .systemAlarm)
    }

    @available(iOS 26.0, *)
    private func alarmConfiguration(
        for request: MedicationAlarmRequest
    ) -> AlarmManager.AlarmConfiguration<MedicationAlarmMetadata> {
        let minutes = request.schedule.minutesOfDay[0]
        let time = Alarm.Schedule.Relative.Time(hour: minutes / 60, minute: minutes % 60)
        let recurrence: Alarm.Schedule.Relative.Recurrence = switch request.schedule.frequency {
        case .daily:
            .weekly([.sunday, .monday, .tuesday, .wednesday, .thursday, .friday, .saturday])
        case .weekly:
            .weekly([localeWeekday(request.schedule.weekday ?? 1)])
        }
        let schedule = Alarm.Schedule.relative(.init(time: time, repeats: recurrence))
        let title: LocalizedStringResource = "Medication reminder"
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title)
        } else {
            alert = AlarmPresentation.Alert(
                title: title,
                stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill")
            )
        }
        let attributes = AlarmAttributes(
            presentation: AlarmPresentation(alert: alert),
            metadata: MedicationAlarmMetadata(
                ownerID: request.ownerID,
                medicationID: request.medicationID,
                medicationName: request.medicationName
            ),
            tintColor: DiaPilotStyle.appPrimary
        )
        return .alarm(schedule: schedule, attributes: attributes)
    }

    @available(iOS 26.0, *)
    private func localeWeekday(_ calendarWeekday: Int) -> Locale.Weekday {
        switch calendarWeekday {
        case 2: .monday
        case 3: .tuesday
        case 4: .wednesday
        case 5: .thursday
        case 6: .friday
        case 7: .saturday
        default: .sunday
        }
    }

    @available(iOS 26.0, *)
    private func cancelAllSystemAlarms() {
        let stored = storedFingerprints(forKey: systemAlarmFingerprintsKey)
        for id in stored.keys.compactMap(UUID.init(uuidString:)) {
            try? AlarmManager.shared.cancel(id: id)
        }
        defaults.removeObject(forKey: systemAlarmFingerprintsKey)
    }
}

@available(iOS 26.0, *)
private struct MedicationAlarmMetadata: AlarmMetadata {
    let ownerID: UUID
    let medicationID: UUID
    let medicationName: String
}

@MainActor
final class NoopMedicationAlarmService: MedicationAlarmServicing {
    func requestAuthorization() async -> MedicationAlarmAuthorizationResult {
        MedicationAlarmAuthorizationResult(isAuthorized: true, delivery: .current)
    }

    func reconcile(
        ownerID: UUID,
        medications: [MedicationOverview]
    ) async -> MedicationAlarmReconcileResult {
        .success(delivery: .current)
    }

    func deactivate() {}
}
