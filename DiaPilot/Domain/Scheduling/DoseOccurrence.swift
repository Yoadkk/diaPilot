import Foundation

/// One expected dose of a Planned medication at a local clock time.
///
/// Identity is the medication plus the *local calendar day and minute-of-day*, not an
/// absolute instant. "08:00 on 29 Nov" therefore stays the same occurrence after a
/// time-zone change, which is what makes skip/snooze records and notification
/// identifiers stable across travel and daylight-saving transitions.
struct DoseOccurrence: Identifiable, Hashable, Sendable {
    let medicationID: UUID
    /// The absolute instant the local clock time resolves to in the calendar used to plan it.
    let scheduledAt: Date
    /// `yyyy-MM-dd` in the planning calendar.
    let dayKey: String
    /// Scheduled minute after local midnight (0...1439).
    let minuteOfDay: Int

    var id: String { key }

    var key: String {
        Self.key(medicationID: medicationID, dayKey: dayKey, minuteOfDay: minuteOfDay)
    }

    static func key(medicationID: UUID, dayKey: String, minuteOfDay: Int) -> String {
        "\(medicationID.uuidString.lowercased())|\(dayKey)|\(String(format: "%04ld", minuteOfDay))"
    }
}

/// A user's explicit decision about one occurrence. Logging is never inferred from these.
enum OccurrenceActionKind: String, Codable, Sendable {
    case skipped
    case snoozed
}

struct OccurrenceAction: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let ownerID: UUID
    let medicationID: UUID
    let occurrenceKey: String
    let scheduledAt: Date
    var kind: OccurrenceActionKind
    /// Absolute end of a snooze. A snooze is an elapsed interval, unlike the clock-time schedule.
    var snoozedUntil: Date?
    let createdAt: Date
    var updatedAt: Date
}

enum DoseOccurrenceStatus: Equatable, Sendable {
    /// Scheduled time is still ahead.
    case upcoming
    /// Within the due window that starts at the scheduled time.
    case due
    /// Same local day, past the due window, and no matching record.
    case overdue
    /// A previous day with no matching record. This only means nothing was *recorded*;
    /// it does not mean the medication was not taken.
    case notLogged
    case logged
    case skipped
    case snoozed(until: Date)

    var isResolved: Bool {
        switch self {
        case .logged, .skipped: true
        default: false
        }
    }
}

struct ResolvedOccurrence: Identifiable, Equatable, Sendable {
    let occurrence: DoseOccurrence
    let status: DoseOccurrenceStatus
    let matchedLog: DoseLog?

    var id: String { occurrence.key }
}

enum DoseOccurrencePlanner {
    /// How long after the scheduled time an unrecorded occurrence counts as "due"
    /// rather than "overdue". Also the delay before an occurrence counts in analytics.
    static let dueWindow: TimeInterval = 60 * 60

    /// Occurrences of a Planned medication whose scheduled instant falls in `interval`
    /// (start inclusive, end exclusive).
    ///
    /// - Occurrences are not generated before the medication was added to diaPilot
    ///   (`createdAt`) or after it was finished (`endedAt`).
    /// - Each local day's clock times are resolved with the calendar's own rules, so a
    ///   daily 08:00 dose stays at 08:00 across daylight-saving changes. A time that does
    ///   not exist on a spring-forward day resolves to the first valid instant after the
    ///   gap; a time that occurs twice on a fall-back day uses its first occurrence.
    /// - Only the medication's *current* schedule is known, so history is planned from it.
    static func occurrences(
        for medication: Medication,
        in interval: DateInterval,
        calendar: Calendar
    ) -> [DoseOccurrence] {
        guard
            medication.usageType == .scheduled,
            let schedule = medication.schedule,
            schedule.isValid
        else { return [] }

        let lowerBound = max(interval.start, medication.createdAt)
        var upperBound = interval.end
        if medication.lifecycleState != .active, let endedAt = medication.endedAt {
            upperBound = min(upperBound, endedAt)
        }
        guard lowerBound < upperBound else { return [] }

        let minutes = schedule.minutesOfDay.sorted()
        var result: [DoseOccurrence] = []
        var day = calendar.startOfDay(for: lowerBound)
        // A safety bound so a malformed interval can never loop indefinitely.
        var iterations = 0
        while day < upperBound, iterations < 5000 {
            iterations += 1
            if schedule.isExpected(on: day, calendar: calendar) {
                let dayKey = Self.dayKey(day, calendar: calendar)
                for minute in minutes {
                    guard let instant = calendar.date(
                        bySettingHour: minute / 60,
                        minute: minute % 60,
                        second: 0,
                        of: day,
                        matchingPolicy: .nextTime,
                        repeatedTimePolicy: .first,
                        direction: .forward
                    ) else { continue }
                    guard instant >= lowerBound, instant < upperBound else { continue }
                    result.append(DoseOccurrence(
                        medicationID: medication.id,
                        scheduledAt: instant,
                        dayKey: dayKey,
                        minuteOfDay: minute
                    ))
                }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = calendar.startOfDay(for: next)
        }
        return result
    }

    /// Resolves occurrences against recorded logs and explicit skip/snooze actions.
    ///
    /// Matching rule: a log can only satisfy an occurrence of the same medication on the
    /// same local calendar day. Within a day, candidate pairs are taken closest-in-time
    /// first, and each log and each occurrence is used at most once, so one record can
    /// never satisfy two occurrences. Logs left over are extra, unscheduled records.
    /// A matching log always wins over a skip or snooze recorded for the same occurrence.
    static func resolve(
        _ occurrences: [DoseOccurrence],
        logs: [DoseLog],
        actions: [OccurrenceAction],
        now: Date,
        calendar: Calendar
    ) -> [ResolvedOccurrence] {
        let matches = match(occurrences, logs: logs, calendar: calendar)
        let actionsByKey = Dictionary(
            actions.map { ($0.occurrenceKey, $0) },
            uniquingKeysWith: { lhs, rhs in lhs.updatedAt >= rhs.updatedAt ? lhs : rhs }
        )
        let today = dayKey(now, calendar: calendar)

        return occurrences
            .sorted { $0.scheduledAt < $1.scheduledAt }
            .map { occurrence in
                if let log = matches[occurrence.key] {
                    return ResolvedOccurrence(occurrence: occurrence, status: .logged, matchedLog: log)
                }
                if let action = actionsByKey[occurrence.key] {
                    switch action.kind {
                    case .skipped:
                        return ResolvedOccurrence(occurrence: occurrence, status: .skipped, matchedLog: nil)
                    case .snoozed:
                        if let until = action.snoozedUntil, until > now {
                            return ResolvedOccurrence(
                                occurrence: occurrence,
                                status: .snoozed(until: until),
                                matchedLog: nil
                            )
                        }
                    }
                }
                let status: DoseOccurrenceStatus
                if occurrence.scheduledAt > now {
                    status = .upcoming
                } else if now.timeIntervalSince(occurrence.scheduledAt) < dueWindow {
                    status = .due
                } else if occurrence.dayKey == today {
                    status = .overdue
                } else {
                    status = .notLogged
                }
                return ResolvedOccurrence(occurrence: occurrence, status: status, matchedLog: nil)
            }
    }

    /// Occurrence key → matched log, using the same-day, closest-first, one-to-one rule.
    static func match(
        _ occurrences: [DoseOccurrence],
        logs: [DoseLog],
        calendar: Calendar
    ) -> [String: DoseLog] {
        struct GroupKey: Hashable {
            let medicationID: UUID
            let dayKey: String
        }
        let occurrenceGroups = Dictionary(grouping: occurrences) {
            GroupKey(medicationID: $0.medicationID, dayKey: $0.dayKey)
        }
        let logGroups = Dictionary(grouping: logs) {
            GroupKey(medicationID: $0.medicationID, dayKey: dayKey($0.timestamp, calendar: calendar))
        }

        var result: [String: DoseLog] = [:]
        for (key, groupOccurrences) in occurrenceGroups {
            guard let groupLogs = logGroups[key], !groupLogs.isEmpty else { continue }
            var pairs: [(occurrence: DoseOccurrence, log: DoseLog, distance: TimeInterval)] = []
            for occurrence in groupOccurrences {
                for log in groupLogs {
                    pairs.append((occurrence, log, abs(log.timestamp.timeIntervalSince(occurrence.scheduledAt))))
                }
            }
            // Deterministic order: closest first, then earlier occurrence, then earlier log, then ID.
            pairs.sort {
                if $0.distance != $1.distance { return $0.distance < $1.distance }
                if $0.occurrence.scheduledAt != $1.occurrence.scheduledAt {
                    return $0.occurrence.scheduledAt < $1.occurrence.scheduledAt
                }
                if $0.log.timestamp != $1.log.timestamp { return $0.log.timestamp < $1.log.timestamp }
                return $0.log.id.uuidString < $1.log.id.uuidString
            }
            var usedLogs = Set<UUID>()
            for pair in pairs where result[pair.occurrence.key] == nil && !usedLogs.contains(pair.log.id) {
                result[pair.occurrence.key] = pair.log
                usedLogs.insert(pair.log.id)
            }
        }
        return result
    }

    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04ld-%02ld-%02ld",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }
}
