import Foundation

enum MedicationNotificationKind: String, Equatable, Sendable {
    /// One-shot reminder at a Planned occurrence's local clock time.
    case dose
    /// Follow-up after the user snoozed an occurrence (fixed elapsed interval).
    case snooze
    /// End-of-day check-in when a day's Planned occurrences remain unrecorded.
    case checkIn
    /// The day before a physical item's derived in-use expiration.
    case expiration
    /// Fires only if diaPilot has not been opened before the scheduling horizon runs out.
    case horizonEnd
    /// User-triggered from Settings.
    case test
}

enum NotificationTriggerSpec: Equatable, Sendable {
    /// Floating local date components (no time zone), so the request follows the device's
    /// current time zone — a local clock-time schedule.
    case calendar(DateComponents)
    /// A fixed elapsed interval from when the request is added.
    case interval(TimeInterval)
}

enum NotificationCategoryID {
    static let dose = "diaPilot.category.dose"
    static let checkIn = "diaPilot.category.checkIn"
    static let general = "diaPilot.category.general"
}

enum NotificationActionID {
    /// Opens diaPilot on the Log sheet. Never records anything by itself.
    static let logDose = "diaPilot.action.logDose"
    static let snooze = "diaPilot.action.snooze"
    static let skip = "diaPilot.action.skip"
}

enum NotificationPayloadKey {
    static let ownerID = "ownerID"
    static let medicationID = "medicationID"
    static let occurrenceKey = "occurrenceKey"
    static let scheduledAt = "scheduledAt"
    static let kind = "kind"
    static let fingerprint = "fingerprint"
}

struct PlannedNotification: Equatable, Sendable {
    let identifier: String
    let kind: MedicationNotificationKind
    let ownerID: UUID
    let medicationID: UUID?
    let occurrence: DoseOccurrence?
    let title: String
    let body: String
    let categoryID: String
    let trigger: NotificationTriggerSpec
    /// Planned absolute fire time, used for ordering, budgeting, and diagnostics.
    let fireDate: Date

    /// Everything that affects what the system will show. A pending request whose stored
    /// fingerprint differs is replaced; an identical one is left untouched (idempotency).
    var fingerprint: String {
        let triggerPart: String = switch trigger {
        case let .calendar(components):
            [components.year, components.month, components.day, components.hour, components.minute]
                .map { $0.map(String.init) ?? "-" }
                .joined(separator: "-")
        case .interval:
            // Intervals are re-derived from an absolute deadline on every pass, so compare
            // the deadline (to the minute) rather than the shrinking interval.
            "until-\(Int(fireDate.timeIntervalSince1970 / 60))"
        }
        return [kind.rawValue, triggerPart, title, body, categoryID].joined(separator: "|")
    }
}

struct ReminderPlan: Equatable, Sendable {
    let notifications: [PlannedNotification]
    /// Occurrences already logged or skipped; delivered notifications for them can be cleared.
    let resolvedOccurrenceKeys: Set<String>
    /// Reminders that did not fit the pending-request budget.
    let truncatedCount: Int
    /// The last dose occurrence covered by a scheduled reminder.
    let scheduledThrough: Date?
}

/// Pure, deterministic reminder planning. Given the same inputs it always produces the
/// same identifiers and fingerprints, which is what makes reconciliation idempotent.
enum MedicationNotificationPlanner {
    static let identifierPrefix = "diaPilot.reminders."
    /// Prefix used by releases before occurrence-based reminders; always cleaned up.
    static let legacyIdentifierPrefix = "diaPilot.medicationNotifications."
    /// iOS keeps only the soonest 64 pending requests per app and silently discards the rest.
    static let systemPendingLimit = 64
    static let defaultHorizonDays = 7
    static let checkInDelay: TimeInterval = 2 * 60 * 60
    static let checkInLatestMinute = 23 * 60 + 30

    static func plan(
        ownerID: UUID,
        medications: [MedicationOverview],
        actions: [OccurrenceAction],
        now: Date,
        calendar: Calendar,
        horizonDays: Int = defaultHorizonDays,
        reservedSlots: Int = 0,
        locale: Locale = AppPreferences.localizationLocale
    ) -> ReminderPlan {
        let budget = max(systemPendingLimit - max(reservedSlots, 0), 0)
        let eligible = medications.filter {
            $0.medication.ownerID == ownerID
                && $0.medication.lifecycleState == .active
                && $0.currentInstance?.lifecycleState != .finished
        }
        let ownerActions = actions.filter { $0.ownerID == ownerID }
        let horizonStart = calendar.startOfDay(for: now)
        let horizonEnd = calendar.date(byAdding: .day, value: max(horizonDays, 1), to: horizonStart) ?? now
        let window = DateInterval(start: horizonStart, end: max(horizonEnd, horizonStart))

        var doses: [PlannedNotification] = []
        var snoozes: [PlannedNotification] = []
        var expirations: [PlannedNotification] = []
        var unresolvedByDay: [String: (day: Date, latest: Date)] = [:]
        var resolvedKeys = Set<String>()

        for overview in eligible {
            let medication = overview.medication
            if medication.usageType == .scheduled, medication.schedule?.isValid == true {
                let occurrences = DoseOccurrencePlanner.occurrences(for: medication, in: window, calendar: calendar)
                let resolved = DoseOccurrencePlanner.resolve(
                    occurrences,
                    logs: overview.logs,
                    actions: ownerActions.filter { $0.medicationID == medication.id },
                    now: now,
                    calendar: calendar
                )
                for item in resolved {
                    let occurrence = item.occurrence
                    if item.status.isResolved {
                        resolvedKeys.insert(occurrence.key)
                        continue
                    }
                    guard medication.reminderEnabled else { continue }
                    if case let .snoozed(until) = item.status {
                        snoozes.append(snoozeNotification(
                            ownerID: ownerID,
                            occurrence: occurrence,
                            until: until,
                            now: now,
                            calendar: calendar,
                            locale: locale
                        ))
                    } else if occurrence.scheduledAt > now {
                        doses.append(doseNotification(
                            ownerID: ownerID,
                            occurrence: occurrence,
                            calendar: calendar,
                            locale: locale
                        ))
                    }
                    let day = calendar.startOfDay(for: occurrence.scheduledAt)
                    let latest = max(unresolvedByDay[occurrence.dayKey]?.latest ?? occurrence.scheduledAt, occurrence.scheduledAt)
                    unresolvedByDay[occurrence.dayKey] = (day, latest)
                }
            }
            if let expiration = expirationNotification(
                ownerID: ownerID,
                overview: overview,
                now: now,
                calendar: calendar,
                locale: locale
            ) {
                expirations.append(expiration)
            }
        }

        let checkIns = unresolvedByDay.compactMap { dayKey, value in
            checkInNotification(
                ownerID: ownerID,
                dayKey: dayKey,
                day: value.day,
                latestOccurrence: value.latest,
                now: now,
                calendar: calendar,
                locale: locale
            )
        }

        // Priority when the budget is tight: an active snooze, then the soonest doses,
        // expiration notices, and finally check-ins. Within a group, soonest first.
        let byTime: (PlannedNotification, PlannedNotification) -> Bool = {
            $0.fireDate == $1.fireDate ? $0.identifier < $1.identifier : $0.fireDate < $1.fireDate
        }
        let reserveForHorizonNotice = doses.isEmpty ? 0 : 1
        var selected: [PlannedNotification] = []
        var truncated = 0
        for group in [snoozes.sorted(by: byTime), doses.sorted(by: byTime), expirations.sorted(by: byTime), checkIns.sorted(by: byTime)] {
            for notification in group {
                if selected.count < budget - reserveForHorizonNotice {
                    selected.append(notification)
                } else {
                    truncated += 1
                }
            }
        }

        let scheduledDoses = selected.filter { $0.kind == .dose }
        let scheduledThrough = scheduledDoses.map(\.fireDate).max()
        if let lastDose = scheduledThrough, budget > 0, let notice = horizonNotice(
            ownerID: ownerID,
            after: lastDose,
            calendar: calendar,
            locale: locale
        ) {
            selected.append(notice)
        }

        return ReminderPlan(
            notifications: selected.sorted(by: byTime),
            resolvedOccurrenceKeys: resolvedKeys,
            truncatedCount: truncated,
            scheduledThrough: scheduledThrough
        )
    }

    // MARK: - Builders

    static func identifier(ownerID: UUID, suffix: String) -> String {
        "\(identifierPrefix)owner.\(ownerID.uuidString.lowercased()).\(suffix)"
    }

    static func ownerPrefix(_ ownerID: UUID) -> String {
        "\(identifierPrefix)owner.\(ownerID.uuidString.lowercased())."
    }

    static let testIdentifier = "\(identifierPrefix)test"

    private static func doseNotification(
        ownerID: UUID,
        occurrence: DoseOccurrence,
        calendar: Calendar,
        locale: Locale
    ) -> PlannedNotification {
        PlannedNotification(
            identifier: identifier(ownerID: ownerID, suffix: "dose.\(occurrence.key)"),
            kind: .dose,
            ownerID: ownerID,
            medicationID: occurrence.medicationID,
            occurrence: occurrence,
            // Lock-screen copy never names the medication (privacy); the app shows details.
            title: String(localized: "Medication reminder", locale: locale),
            body: String(
                localized: "A planned medication is scheduled for \(timeText(occurrence.scheduledAt, calendar: calendar, locale: locale)).",
                locale: locale
            ),
            categoryID: NotificationCategoryID.dose,
            trigger: .calendar(floatingComponents(occurrence.scheduledAt, calendar: calendar)),
            fireDate: occurrence.scheduledAt
        )
    }

    private static func snoozeNotification(
        ownerID: UUID,
        occurrence: DoseOccurrence,
        until: Date,
        now: Date,
        calendar: Calendar,
        locale: Locale
    ) -> PlannedNotification {
        PlannedNotification(
            // One identifier per occurrence: snoozing again replaces, never duplicates.
            identifier: identifier(ownerID: ownerID, suffix: "snooze.\(occurrence.key)"),
            kind: .snooze,
            ownerID: ownerID,
            medicationID: occurrence.medicationID,
            occurrence: occurrence,
            title: String(localized: "Snoozed medication reminder", locale: locale),
            body: String(
                localized: "Your \(timeText(occurrence.scheduledAt, calendar: calendar, locale: locale)) planned medication hasn’t been logged yet.",
                locale: locale
            ),
            categoryID: NotificationCategoryID.dose,
            trigger: .interval(max(until.timeIntervalSince(now), 1)),
            fireDate: until
        )
    }

    private static func checkInNotification(
        ownerID: UUID,
        dayKey: String,
        day: Date,
        latestOccurrence: Date,
        now: Date,
        calendar: Calendar,
        locale: Locale
    ) -> PlannedNotification? {
        guard let latestAllowed = calendar.date(
            bySettingHour: checkInLatestMinute / 60,
            minute: checkInLatestMinute % 60,
            second: 0,
            of: day
        ) else { return nil }
        let fireDate = min(latestOccurrence.addingTimeInterval(checkInDelay), latestAllowed)
        // Never ask about a dose before (or right at) its scheduled time.
        guard fireDate > latestOccurrence, fireDate > now else { return nil }
        return PlannedNotification(
            identifier: identifier(ownerID: ownerID, suffix: "checkin.\(dayKey)"),
            kind: .checkIn,
            ownerID: ownerID,
            medicationID: nil,
            occurrence: nil,
            title: String(localized: "Medication check-in", locale: locale),
            body: String(
                localized: "Some of today’s planned medications haven’t been logged. Open diaPilot to record or skip them.",
                locale: locale
            ),
            categoryID: NotificationCategoryID.checkIn,
            trigger: .calendar(floatingComponents(fireDate, calendar: calendar)),
            fireDate: fireDate
        )
    }

    private static func expirationNotification(
        ownerID: UUID,
        overview: MedicationOverview,
        now: Date,
        calendar: Calendar,
        locale: Locale
    ) -> PlannedNotification? {
        guard
            let instance = overview.currentInstance,
            instance.lifecycleState == .active,
            let expiration = ExpirationPolicy.effectiveExpiration(for: instance, calendar: calendar),
            let reminderDay = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: expiration)),
            let fireDate = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: reminderDay),
            // Only a future 09:00. Re-planning after 09:00 must not re-fire a notice the
            // user may already have seen; the Today screen shows the status instead.
            fireDate > now
        else { return nil }
        let dateKey = DoseOccurrencePlanner.dayKey(expiration, calendar: calendar)
        return PlannedNotification(
            identifier: identifier(
                ownerID: ownerID,
                suffix: "expiration.\(instance.id.uuidString.lowercased()).\(dateKey)"
            ),
            kind: .expiration,
            ownerID: ownerID,
            medicationID: overview.id,
            occurrence: nil,
            title: String(localized: "Medication ending soon", locale: locale),
            body: String(
                localized: "A current medication is expected to reach its in-use expiration tomorrow.",
                locale: locale
            ),
            categoryID: NotificationCategoryID.general,
            trigger: .calendar(floatingComponents(fireDate, calendar: calendar)),
            fireDate: fireDate
        )
    }

    private static func horizonNotice(
        ownerID: UUID,
        after lastDose: Date,
        calendar: Calendar,
        locale: Locale
    ) -> PlannedNotification? {
        let fireDate = lastDose.addingTimeInterval(30 * 60)
        return PlannedNotification(
            identifier: identifier(ownerID: ownerID, suffix: "horizon"),
            kind: .horizonEnd,
            ownerID: ownerID,
            medicationID: nil,
            occurrence: nil,
            title: String(localized: "Keep reminders on schedule", locale: locale),
            body: String(
                localized: "Open diaPilot to schedule your upcoming medication reminders.",
                locale: locale
            ),
            categoryID: NotificationCategoryID.general,
            trigger: .calendar(floatingComponents(fireDate, calendar: calendar)),
            fireDate: fireDate
        )
    }

    static func floatingComponents(_ date: Date, calendar: Calendar) -> DateComponents {
        calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
    }

    private static func timeText(_ date: Date, calendar: Calendar, locale: Locale) -> String {
        date.formatted(Date.FormatStyle(
            date: .omitted,
            time: .shortened,
            locale: locale,
            calendar: calendar,
            timeZone: calendar.timeZone
        ))
    }
}
