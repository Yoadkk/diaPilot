import Foundation

/// Descriptive summaries of recorded activity. Nothing here recommends, predicts, or
/// infers causation; every value is a count or sum of what the user recorded.
/// Metric definitions are documented in `Documentation/ANALYTICS_METRICS.md`.
enum AnalyticsPreset: String, CaseIterable, Identifiable, Sendable {
    case week
    case month
    case quarter
    case custom

    var id: String { rawValue }

    var dayCount: Int? {
        switch self {
        case .week: 7
        case .month: 30
        case .quarter: 90
        case .custom: nil
        }
    }
}

struct AnalyticsPeriod: Equatable, Sendable {
    /// Start of the first local day, inclusive.
    let start: Date
    /// Start of the day after the last local day, exclusive.
    let end: Date
    /// Ordered local days covered by the period.
    let days: [Date]

    var interval: DateInterval { DateInterval(start: start, end: end) }

    /// The `dayCount` local days ending with the day that contains `now`.
    static func trailing(days dayCount: Int, endingOn now: Date, calendar: Calendar) -> AnalyticsPeriod {
        let lastDay = calendar.startOfDay(for: now)
        let firstDay = calendar.date(byAdding: .day, value: -(max(dayCount, 1) - 1), to: lastDay) ?? lastDay
        return between(firstDay, lastDay, calendar: calendar)
    }

    /// Every local day from `firstDay` through `lastDay`, inclusive. Bounds are swapped if reversed.
    static func between(_ firstDay: Date, _ lastDay: Date, calendar: Calendar) -> AnalyticsPeriod {
        var first = calendar.startOfDay(for: min(firstDay, lastDay))
        let last = calendar.startOfDay(for: max(firstDay, lastDay))
        var days: [Date] = []
        while first <= last, days.count < 3660 {
            days.append(first)
            guard let next = calendar.date(byAdding: .day, value: 1, to: first) else { break }
            first = calendar.startOfDay(for: next)
        }
        let end = calendar.date(byAdding: .day, value: 1, to: last).map { calendar.startOfDay(for: $0) } ?? last
        return AnalyticsPeriod(start: days.first ?? last, end: end, days: days)
    }

    /// The same number of local days immediately before this period.
    func preceding(calendar: Calendar) -> AnalyticsPeriod {
        let lastDay = calendar.date(byAdding: .day, value: -1, to: start) ?? start
        let firstDay = calendar.date(byAdding: .day, value: -(days.count - 1), to: lastDay) ?? lastDay
        return AnalyticsPeriod.between(firstDay, lastDay, calendar: calendar)
    }
}

/// Doses are only ever totalled within one medication and one unit.
struct DoseSeriesKey: Hashable, Sendable {
    let medicationID: UUID
    let unit: DoseUnit
}

struct DailyDoseTotal: Identifiable, Equatable, Sendable {
    let day: Date
    let total: Double
    let count: Int
    var id: Date { day }
}

struct DoseTimingPoint: Identifiable, Equatable, Sendable {
    let logID: UUID
    let day: Date
    let minuteOfDay: Int
    let amount: Double
    var id: UUID { logID }
}

struct DoseSeriesSummary: Identifiable, Equatable, Sendable {
    let key: DoseSeriesKey
    let medicationName: String
    /// One entry per local day in the period, zero-filled.
    let daily: [DailyDoseTotal]
    let timing: [DoseTimingPoint]
    let totalAmount: Double
    let logCount: Int
    let daysWithLogs: Int
    let previousTotalAmount: Double
    let previousLogCount: Int
    /// Median local time of day of the records in the period, or nil without records.
    let medianMinuteOfDay: Int?
    /// Scheduled minutes of the medication's current plan, for timing context.
    let scheduledMinutes: [Int]

    var id: DoseSeriesKey { key }

    /// Total ÷ days that have at least one record. Nil without records.
    var averagePerLoggedDay: Double? {
        daysWithLogs > 0 ? totalAmount / Double(daysWithLogs) : nil
    }
}

struct DailyCompletion: Identifiable, Equatable, Sendable {
    let day: Date
    let scheduled: Int
    let logged: Int
    let skipped: Int
    var notLogged: Int { max(scheduled - logged - skipped, 0) }
    var id: Date { day }
}

struct CompletionSummary: Identifiable, Equatable, Sendable {
    let medicationID: UUID
    let medicationName: String
    let scheduled: Int
    let logged: Int
    let skipped: Int
    let previous: CompletionCounts
    let daily: [DailyCompletion]

    var id: UUID { medicationID }
    var notLogged: Int { max(scheduled - logged - skipped, 0) }
    var counts: CompletionCounts { CompletionCounts(scheduled: scheduled, logged: logged, skipped: skipped) }
}

struct CompletionCounts: Equatable, Sendable {
    var scheduled: Int
    var logged: Int
    var skipped: Int

    static let zero = CompletionCounts(scheduled: 0, logged: 0, skipped: 0)

    /// Logged ÷ (scheduled − skipped). Nil when no occurrence remains to be logged.
    var rate: Double? {
        let eligible = scheduled - skipped
        return eligible > 0 ? Double(logged) / Double(eligible) : nil
    }

    static func + (lhs: Self, rhs: Self) -> Self {
        Self(
            scheduled: lhs.scheduled + rhs.scheduled,
            logged: lhs.logged + rhs.logged,
            skipped: lhs.skipped + rhs.skipped
        )
    }
}

struct AnalyticsReport: Equatable, Sendable {
    let period: AnalyticsPeriod
    let previousPeriod: AnalyticsPeriod
    let series: [DoseSeriesSummary]
    let completion: [CompletionSummary]
    let logCount: Int
    let previousLogCount: Int
    let daysWithAnyLog: Int

    /// Counts across medications. Occurrence counts are unitless, so summing them is valid;
    /// dose amounts are never summed across medications or units.
    var overallCompletion: CompletionCounts { completion.map(\.counts).reduce(.zero, +) }
    var previousOverallCompletion: CompletionCounts { completion.map(\.previous).reduce(.zero, +) }

    var isEmpty: Bool { logCount == 0 && overallCompletion.scheduled == 0 }
    /// Fewer than three records: trends are shown but flagged as limited.
    var isSparse: Bool { logCount < 3 }
}

enum AnalyticsEngine {
    /// - Parameters:
    ///   - logs: The active owner's non-deleted records (all medications).
    ///   - medications: The owner's medications, used for schedules and current names.
    ///   - actions: Skip/snooze decisions; only skips affect completion.
    ///   - now: Occurrences count toward completion once `scheduledAt + dueWindow <= now`.
    static func report(
        logs: [DoseLog],
        medications: [Medication],
        actions: [OccurrenceAction],
        period: AnalyticsPeriod,
        now: Date,
        calendar: Calendar
    ) -> AnalyticsReport {
        let previousPeriod = period.preceding(calendar: calendar)
        let inPeriod = logs.filter { $0.timestamp >= period.start && $0.timestamp < period.end }
        let inPrevious = logs.filter { $0.timestamp >= previousPeriod.start && $0.timestamp < previousPeriod.end }
        let medicationByID = Dictionary(medications.map { ($0.id, $0) }, uniquingKeysWith: { lhs, _ in lhs })

        // Dose series: one per (medication, unit), ordered by record count then name.
        let currentGroups = Dictionary(grouping: inPeriod) { DoseSeriesKey(medicationID: $0.medicationID, unit: $0.unit) }
        let previousGroups = Dictionary(grouping: inPrevious) { DoseSeriesKey(medicationID: $0.medicationID, unit: $0.unit) }
        let series: [DoseSeriesSummary] = currentGroups.map { key, groupLogs -> DoseSeriesSummary in
            let byDay = Dictionary(grouping: groupLogs) { calendar.startOfDay(for: $0.timestamp) }
            let daily = period.days.map { day -> DailyDoseTotal in
                let dayLogs = byDay[day] ?? []
                return DailyDoseTotal(day: day, total: dayLogs.reduce(0) { $0 + $1.amount }, count: dayLogs.count)
            }
            let timing = groupLogs
                .map { log -> DoseTimingPoint in
                    DoseTimingPoint(
                        logID: log.id,
                        day: calendar.startOfDay(for: log.timestamp),
                        minuteOfDay: minuteOfDay(log.timestamp, calendar: calendar),
                        amount: log.amount
                    )
                }
                .sorted { $0.day == $1.day ? $0.minuteOfDay < $1.minuteOfDay : $0.day < $1.day }
            let previous = previousGroups[key] ?? []
            let medication = medicationByID[key.medicationID]
            let name = medication?.name
                ?? groupLogs.max(by: { $0.timestamp < $1.timestamp })?.medicationName
                ?? ""
            return DoseSeriesSummary(
                key: key,
                medicationName: name,
                daily: daily,
                timing: timing,
                totalAmount: groupLogs.reduce(0) { $0 + $1.amount },
                logCount: groupLogs.count,
                daysWithLogs: byDay.count,
                previousTotalAmount: previous.reduce(0) { $0 + $1.amount },
                previousLogCount: previous.count,
                medianMinuteOfDay: median(timing.map(\.minuteOfDay)),
                scheduledMinutes: medication?.usageType == .scheduled
                    ? (medication?.schedule?.minutesOfDay.sorted() ?? [])
                    : []
            )
        }
        .sorted {
            if $0.logCount != $1.logCount { return $0.logCount > $1.logCount }
            return $0.medicationName.localizedCaseInsensitiveCompare($1.medicationName) == .orderedAscending
        }

        // Completion: Planned medications only. As-needed medications have no expected occurrences.
        let countableEnd = now.addingTimeInterval(-DoseOccurrencePlanner.dueWindow)
        let completion: [CompletionSummary] = medications
            .filter { $0.usageType == .scheduled && $0.schedule?.isValid == true }
            .compactMap { medication -> CompletionSummary? in
                let current = completionCounts(
                    medication: medication,
                    period: period,
                    countableEnd: countableEnd,
                    logs: logs,
                    actions: actions,
                    now: now,
                    calendar: calendar
                )
                let previous = completionCounts(
                    medication: medication,
                    period: previousPeriod,
                    countableEnd: countableEnd,
                    logs: logs,
                    actions: actions,
                    now: now,
                    calendar: calendar
                )
                guard current.totals.scheduled > 0 || previous.totals.scheduled > 0 else { return nil }
                return CompletionSummary(
                    medicationID: medication.id,
                    medicationName: medication.name,
                    scheduled: current.totals.scheduled,
                    logged: current.totals.logged,
                    skipped: current.totals.skipped,
                    previous: previous.totals,
                    daily: current.daily
                )
            }
            .sorted { $0.medicationName.localizedCaseInsensitiveCompare($1.medicationName) == .orderedAscending }

        return AnalyticsReport(
            period: period,
            previousPeriod: previousPeriod,
            series: series,
            completion: completion,
            logCount: inPeriod.count,
            previousLogCount: inPrevious.count,
            daysWithAnyLog: Set(inPeriod.map { calendar.startOfDay(for: $0.timestamp) }).count
        )
    }

    private static func completionCounts(
        medication: Medication,
        period: AnalyticsPeriod,
        countableEnd: Date,
        logs: [DoseLog],
        actions: [OccurrenceAction],
        now: Date,
        calendar: Calendar
    ) -> (totals: CompletionCounts, daily: [DailyCompletion]) {
        let end = min(period.end, countableEnd)
        guard end > period.start else {
            return (.zero, period.days.map { DailyCompletion(day: $0, scheduled: 0, logged: 0, skipped: 0) })
        }
        let occurrences = DoseOccurrencePlanner.occurrences(
            for: medication,
            in: DateInterval(start: period.start, end: end),
            calendar: calendar
        )
        // Only logs of this medication on the occurrences' days can match.
        let medicationLogs = logs.filter { $0.medicationID == medication.id }
        let medicationActions = actions.filter { $0.medicationID == medication.id }
        let resolved = DoseOccurrencePlanner.resolve(
            occurrences,
            logs: medicationLogs,
            actions: medicationActions,
            now: now,
            calendar: calendar
        )
        let byDay = Dictionary(grouping: resolved) { calendar.startOfDay(for: $0.occurrence.scheduledAt) }
        let daily = period.days.map { day -> DailyCompletion in
            let items = byDay[day] ?? []
            return DailyCompletion(
                day: day,
                scheduled: items.count,
                logged: items.filter { $0.status == .logged }.count,
                skipped: items.filter { $0.status == .skipped }.count
            )
        }
        let totals = CompletionCounts(
            scheduled: resolved.count,
            logged: resolved.filter { $0.status == .logged }.count,
            skipped: resolved.filter { $0.status == .skipped }.count
        )
        return (totals, daily)
    }

    static func minuteOfDay(_ date: Date, calendar: Calendar) -> Int {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    static func median(_ values: [Int]) -> Int? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2)
            ? (sorted[middle - 1] + sorted[middle]) / 2
            : sorted[middle]
    }
}
