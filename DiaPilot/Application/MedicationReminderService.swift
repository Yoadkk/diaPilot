import Foundation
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
            if medication.reminderEnabled, let schedule = medication.schedule, schedule.isValid {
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
                title: "Time for \(medication.name)",
                body: "Your scheduled \(medication.name) dose is due.",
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
                    title: "Did you forget \(medication.name)?",
                    body: "No dose has been logged for today’s scheduled medication.",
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
            title: "\(overview.medication.name) expires tomorrow",
            body: "Your current \(overview.medication.name) is expected to reach its in-use expiration tomorrow.",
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

    init(
        center: UNUserNotificationCenter = .current(),
        defaults: UserDefaults = .standard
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
            content.sound = .default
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
    }

    private func removeManagedNotifications() {
        let identifiers = defaults.stringArray(forKey: managedIdentifiersKey) ?? []
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
        defaults.removeObject(forKey: managedIdentifiersKey)
    }
}

@MainActor
final class NoopMedicationReminderService: MedicationReminderServicing {
    func requestAuthorization() async -> Bool { true }
    func reconcile(ownerID: UUID, medications: [MedicationOverview], now: Date) async {}
    func deactivate() {}
}
