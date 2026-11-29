import Charts
import SwiftUI

/// Descriptive analytics of the active owner's recorded activity, computed on-device from
/// persisted records. Definitions: `Documentation/ANALYTICS_METRICS.md`.
struct AnalyticsView: View {
    let store: MedicationStore
    @State private var preset: AnalyticsPreset = .month
    @State private var customStart = Calendar.autoupdatingCurrent.date(byAdding: .day, value: -13, to: .now) ?? .now
    @State private var customEnd = Date.now
    @State private var selectedSeries: DoseSeriesKey?

    var body: some View {
        NavigationStack {
            ScrollView {
                let calendar = Calendar.autoupdatingCurrent
                let now = Date.now
                let report = store.analyticsReport(period: period(now: now, calendar: calendar), now: now, calendar: calendar)
                LazyVStack(alignment: .leading, spacing: DPSpacing.xl) {
                    rangeControls

                    if let error = store.errorMessage {
                        DPBanner(
                            tone: .warning,
                            title: String(localized: "Analytics couldn’t be updated", locale: AppPreferences.localizationLocale),
                            message: error,
                            actionTitle: String(localized: "Try Again", locale: AppPreferences.localizationLocale),
                            action: { Task { await store.load() } }
                        )
                    }

                    if store.isLoading && store.recentLogs.isEmpty {
                        ProgressView("Loading your records")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, DPSpacing.xxl)
                    } else if report.isEmpty {
                        DPEmptyState(
                            systemImage: "chart.bar.xaxis",
                            title: "No recorded activity in this period",
                            message: "Analytics summarize the doses you log and the plans you set. Choose a longer period or log a dose to begin."
                        )
                    } else {
                        if report.isSparse {
                            DPBanner(
                                tone: .info,
                                title: String(localized: "Limited data", locale: AppPreferences.localizationLocale),
                                message: String(
                                    localized: "Only a few records exist in this period, so patterns may not be representative.",
                                    locale: AppPreferences.localizationLocale
                                )
                            )
                        }
                        OverviewTiles(report: report)
                        if !report.series.isEmpty {
                            DoseTrendSection(
                                report: report,
                                selection: resolvedSeries(in: report),
                                selectSeries: { selectedSeries = $0 }
                            )
                            TimingSection(series: resolvedSeries(in: report))
                        }
                        CompletionSection(report: report)
                    }

                    GlucoseUnavailableCard()
                    MetricDefinitions()
                }
                .padding(.horizontal, DPSpacing.screen)
                .padding(.top, DPSpacing.s)
                .padding(.bottom, DPSpacing.xxxl)
            }
            .background(DPColor.background)
            .navigationTitle("Analytics")
            .refreshable { await store.load() }
            .task { await store.load() }
        }
    }

    private var rangeControls: some View {
        VStack(alignment: .leading, spacing: DPSpacing.s) {
            Picker("Period", selection: $preset) {
                Text("7D").tag(AnalyticsPreset.week)
                Text("30D").tag(AnalyticsPreset.month)
                Text("90D").tag(AnalyticsPreset.quarter)
                Text("Custom").tag(AnalyticsPreset.custom)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("analytics-period")

            if preset == .custom {
                VStack(spacing: DPSpacing.xs) {
                    DatePicker("From", selection: $customStart, in: ...customEnd, displayedComponents: .date)
                    DatePicker("To", selection: $customEnd, in: customStart...Date.now, displayedComponents: .date)
                }
                .font(DPFont.caption)
                .dpCard(padding: DPSpacing.m)
            }
        }
    }

    private func period(now: Date, calendar: Calendar) -> AnalyticsPeriod {
        if preset == .custom {
            return AnalyticsPeriod.between(customStart, min(customEnd, now), calendar: calendar)
        }
        return AnalyticsPeriod.trailing(days: preset.dayCount ?? 30, endingOn: now, calendar: calendar)
    }

    private func resolvedSeries(in report: AnalyticsReport) -> DoseSeriesSummary? {
        report.series.first { $0.key == selectedSeries } ?? report.series.first
    }
}

// MARK: - Overview

private struct OverviewTiles: View {
    let report: AnalyticsReport

    var body: some View {
        let locale = AppPreferences.localizationLocale
        let completion = report.overallCompletion
        let previous = report.previousOverallCompletion
        VStack(alignment: .leading, spacing: DPSpacing.s) {
            DPSectionHeader(title: "Overview", subtitle: LocalizedStringKey(periodText))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: DPSpacing.s)], spacing: DPSpacing.s) {
                DPMetricTile(
                    title: String(localized: "Records", locale: locale),
                    value: report.logCount.formatted(.number.locale(locale)),
                    footnote: changeText(current: report.logCount, previous: report.previousLogCount)
                )
                DPMetricTile(
                    title: String(localized: "Days with records", locale: locale),
                    value: report.daysWithAnyLog.formatted(.number.locale(locale)),
                    footnote: String(localized: "of \(report.period.days.count) days", locale: locale)
                )
                DPMetricTile(
                    title: String(localized: "Planned doses logged", locale: locale),
                    value: completion.rate.map { $0.formatted(.percent.precision(.fractionLength(0)).locale(locale)) } ?? "—",
                    footnote: completion.scheduled > 0
                        ? rateChangeText(current: completion.rate, previous: previous.rate)
                        : String(localized: "No planned doses", locale: locale)
                )
            }
        }
    }

    private var periodText: String {
        let locale = AppPreferences.localizationLocale
        let start = report.period.start.formatted(.dateTime.month(.abbreviated).day().locale(locale))
        let lastDay = report.period.days.last ?? report.period.start
        let end = lastDay.formatted(.dateTime.month(.abbreviated).day().year().locale(locale))
        return "\(start) – \(end)"
    }

    private func changeText(current: Int, previous: Int) -> String {
        let locale = AppPreferences.localizationLocale
        let delta = current - previous
        if delta == 0 {
            return String(localized: "Same as previous period", locale: locale)
        }
        let signed = delta.formatted(.number.sign(strategy: .always()).locale(locale))
        return String(localized: "\(signed) vs previous period", locale: locale)
    }

    private func rateChangeText(current: Double?, previous: Double?) -> String {
        let locale = AppPreferences.localizationLocale
        guard let current, let previous else {
            return String(localized: "No previous period to compare", locale: locale)
        }
        let points = Int(((current - previous) * 100).rounded())
        if points == 0 {
            return String(localized: "Same as previous period", locale: locale)
        }
        let signed = points.formatted(.number.sign(strategy: .always()).locale(locale))
        return String(localized: "\(signed) pts vs previous period", locale: locale)
    }
}

// MARK: - Dose trend

private struct DoseTrendSection: View {
    let report: AnalyticsReport
    let selection: DoseSeriesSummary?
    let selectSeries: (DoseSeriesKey) -> Void
    @State private var selectedDay: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: DPSpacing.m) {
            DPSectionHeader(title: "Daily totals", subtitle: "Sum of recorded amounts per day, for one medication and unit.") {
                if report.series.count > 1 {
                    seriesMenu
                }
            }
            if let series = selection {
                VStack(alignment: .leading, spacing: DPSpacing.m) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(series.medicationName)
                            .font(DPFont.cardTitle)
                        Text(series.key.unit.displayName)
                            .font(DPFont.captionEmphasis)
                            .foregroundStyle(DPColor.textSecondary)
                        Spacer()
                    }
                    selectionDetail(series)
                    chart(series)
                        .frame(height: 200)
                    summary(series)
                }
                .dpCard()
            }
        }
    }

    private var seriesMenu: some View {
        Menu {
            ForEach(report.series) { series in
                Button {
                    selectSeries(series.key)
                } label: {
                    Text("\(series.medicationName) (\(series.key.unit.displayName))")
                }
            }
        } label: {
            Label("Medication", systemImage: "chevron.up.chevron.down")
                .font(DPFont.captionEmphasis)
        }
        .accessibilityIdentifier("analytics-series-menu")
    }

    @ViewBuilder
    private func selectionDetail(_ series: DoseSeriesSummary) -> some View {
        let calendar = Calendar.autoupdatingCurrent
        let locale = AppPreferences.localizationLocale
        if let selectedDay, let entry = series.daily.first(where: { calendar.isDate($0.day, inSameDayAs: selectedDay) }) {
            HStack(spacing: DPSpacing.s) {
                Text(entry.day, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day().locale(locale))
                    .font(DPFont.captionEmphasis)
                Spacer()
                DoseAmountText(amount: entry.total, unit: series.key.unit)
                Text(entry.count == 1
                     ? String(localized: "1 record", locale: locale)
                     : String(localized: "\(entry.count) records", locale: locale))
                    .font(DPFont.micro)
                    .foregroundStyle(DPColor.textSecondary)
            }
            .padding(DPSpacing.s)
            .background(DPColor.primarySoft, in: .rect(cornerRadius: DPRadius.s))
            .accessibilityElement(children: .combine)
        } else {
            Text("Touch and hold the chart to see a day’s total.")
                .font(DPFont.micro)
                .foregroundStyle(DPColor.textSecondary)
        }
    }

    private func chart(_ series: DoseSeriesSummary) -> some View {
        let locale = AppPreferences.localizationLocale
        return Chart {
            ForEach(series.daily) { entry in
                BarMark(
                    x: .value("Day", entry.day, unit: .day),
                    y: .value("Total", entry.total)
                )
                .foregroundStyle(DPColor.primary)
                .cornerRadius(3)
                .accessibilityLabel(entry.day.formatted(.dateTime.month(.abbreviated).day().locale(locale)))
                .accessibilityValue(DoseAmountText.accessibilityText(amount: entry.total, unit: series.key.unit))
            }
            if let selectedDay {
                RuleMark(x: .value("Selected", selectedDay, unit: .day))
                    .foregroundStyle(DPColor.textTertiary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
        }
        .chartXSelection(value: $selectedDay)
        .chartYAxisLabel(series.key.unit.displayName)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
    }

    private func summary(_ series: DoseSeriesSummary) -> some View {
        let locale = AppPreferences.localizationLocale
        let unit = series.key.unit.displayName
        let format = FloatingPointFormatStyle<Double>(locale: locale).precision(.fractionLength(0...1))
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: DPSpacing.s)], spacing: DPSpacing.s) {
            DPMetricTile(
                title: String(localized: "Total recorded", locale: locale),
                value: series.totalAmount.formatted(format),
                unit: unit,
                footnote: String(
                    localized: "Previous period: \(series.previousTotalAmount.formatted(format)) \(unit)",
                    locale: locale
                )
            )
            DPMetricTile(
                title: String(localized: "Per day with records", locale: locale),
                value: series.averagePerLoggedDay.map { $0.formatted(format) } ?? "—",
                unit: unit,
                footnote: String(localized: "\(series.daysWithLogs) days with records", locale: locale)
            )
        }
    }
}

// MARK: - Timing

private struct TimingSection: View {
    let series: DoseSeriesSummary?

    var body: some View {
        if let series, !series.timing.isEmpty {
            VStack(alignment: .leading, spacing: DPSpacing.m) {
                DPSectionHeader(title: "Timing", subtitle: "When each record was logged, by local time of day.")
                VStack(alignment: .leading, spacing: DPSpacing.m) {
                    Chart {
                        ForEach(series.timing) { point in
                            PointMark(
                                x: .value("Day", point.day, unit: .day),
                                y: .value("Time of day", point.minuteOfDay)
                            )
                            .foregroundStyle(DPColor.primary)
                            .symbolSize(40)
                            .accessibilityLabel(point.day.formatted(.dateTime.month(.abbreviated).day()))
                            .accessibilityValue(timeLabel(point.minuteOfDay))
                        }
                        ForEach(series.scheduledMinutes, id: \.self) { minute in
                            RuleMark(y: .value("Planned time", minute))
                                .foregroundStyle(DPColor.success.opacity(0.7))
                                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        }
                    }
                    .chartYScale(domain: 0...1440)
                    .chartYAxis {
                        AxisMarks(values: [0, 360, 720, 1080, 1440]) { value in
                            AxisGridLine()
                            AxisValueLabel {
                                if let minute = value.as(Int.self) {
                                    Text(timeLabel(minute))
                                }
                            }
                        }
                    }
                    .frame(height: 200)

                    HStack(spacing: DPSpacing.l) {
                        if let median = series.medianMinuteOfDay {
                            Label {
                                Text("Median time \(timeLabel(median))")
                            } icon: {
                                Image(systemName: "clock")
                            }
                        }
                        if !series.scheduledMinutes.isEmpty {
                            Label {
                                Text("Planned time")
                            } icon: {
                                Image(systemName: "line.horizontal.3.decrease")
                                    .foregroundStyle(DPColor.success)
                            }
                        }
                    }
                    .font(DPFont.caption)
                    .foregroundStyle(DPColor.textSecondary)
                }
                .dpCard()
            }
        }
    }

    private func timeLabel(_ minute: Int) -> String {
        let clamped = min(max(minute, 0), 1439)
        var components = DateComponents()
        components.hour = clamped / 60
        components.minute = clamped % 60
        let date = Calendar.autoupdatingCurrent.date(from: components) ?? .now
        return date.formatted(.dateTime.hour().minute().locale(AppPreferences.localizationLocale))
    }
}

// MARK: - Completion

private struct CompletionSection: View {
    let report: AnalyticsReport

    var body: some View {
        VStack(alignment: .leading, spacing: DPSpacing.m) {
            DPSectionHeader(
                title: "Planned dose logging",
                subtitle: "How many planned doses have a matching record. “Not logged” means no record exists — not that a dose was missed."
            )
            if report.completion.isEmpty {
                DPEmptyState(
                    systemImage: "calendar.badge.clock",
                    title: "No planned doses in this period",
                    message: "Add a daily or weekly plan to a medication to see how often planned doses are logged. As-needed medications are not included."
                )
            } else {
                VStack(alignment: .leading, spacing: DPSpacing.m) {
                    Chart {
                        ForEach(dailyTotals) { day in
                            BarMark(x: .value("Day", day.day, unit: .day), y: .value("Count", day.logged))
                                .foregroundStyle(by: .value("Status", statusName(.logged)))
                            BarMark(x: .value("Day", day.day, unit: .day), y: .value("Count", day.skipped))
                                .foregroundStyle(by: .value("Status", statusName(.skipped)))
                            BarMark(x: .value("Day", day.day, unit: .day), y: .value("Count", day.notLogged))
                                .foregroundStyle(by: .value("Status", statusName(.notLogged)))
                        }
                    }
                    .chartForegroundStyleScale([
                        statusName(.logged): DPColor.success,
                        statusName(.skipped): DPColor.neutral.opacity(0.6),
                        statusName(.notLogged): DPColor.neutralSoft
                    ])
                    .chartLegend(position: .bottom, alignment: .leading)
                    .frame(height: 170)

                    ForEach(report.completion) { item in
                        CompletionRow(item: item)
                    }
                }
                .dpCard()
            }
        }
    }

    private var dailyTotals: [DailyCompletion] {
        guard let first = report.completion.first else { return [] }
        return first.daily.indices.map { index -> DailyCompletion in
            let day = first.daily[index].day
            var scheduled = 0
            var logged = 0
            var skipped = 0
            for item in report.completion where index < item.daily.count {
                scheduled += item.daily[index].scheduled
                logged += item.daily[index].logged
                skipped += item.daily[index].skipped
            }
            return DailyCompletion(day: day, scheduled: scheduled, logged: logged, skipped: skipped)
        }
    }

    private func statusName(_ status: DoseOccurrenceStatus) -> String {
        DoseStatusStyle(status).title
    }
}

private struct CompletionRow: View {
    let item: CompletionSummary

    var body: some View {
        let locale = AppPreferences.localizationLocale
        VStack(alignment: .leading, spacing: DPSpacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.medicationName)
                    .font(DPFont.bodyEmphasis)
                    .lineLimit(2)
                Spacer()
                Text(item.counts.rate.map { $0.formatted(.percent.precision(.fractionLength(0)).locale(locale)) } ?? "—")
                    .font(DPFont.doseValueCompact)
            }
            ProgressView(value: item.counts.rate ?? 0)
                .tint(DPColor.success)
                .accessibilityHidden(true)
            Text("\(item.logged) of \(item.scheduled - item.skipped) logged · \(item.skipped) skipped · \(item.notLogged) not logged")
                .font(DPFont.micro)
                .foregroundStyle(DPColor.textSecondary)
            if let previous = item.previous.rate {
                Text("Previous period: \(previous.formatted(.percent.precision(.fractionLength(0)).locale(locale)))")
                    .font(DPFont.micro)
                    .foregroundStyle(DPColor.textSecondary)
            }
        }
        .padding(.top, DPSpacing.xs)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Glucose and definitions

private struct GlucoseUnavailableCard: View {
    @AppStorage(AppPreferences.glucoseUnitKey, store: AppPreferences.sharedDefaults)
    private var glucoseUnitRaw = GlucoseUnit.default.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: DPSpacing.s) {
            DPSectionHeader(title: "Glucose")
            HStack(alignment: .top, spacing: DPSpacing.m) {
                DPIconTile(systemName: "drop", tint: DPColor.neutral, background: DPColor.neutralSoft)
                VStack(alignment: .leading, spacing: DPSpacing.xs) {
                    Text("No glucose readings in diaPilot")
                        .font(DPFont.bodyEmphasis)
                    Text("diaPilot doesn’t record glucose or connect to a CGM yet, so glucose trends and time in range aren’t shown. Nothing here is estimated.")
                        .font(DPFont.caption)
                        .foregroundStyle(DPColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Preferred unit: \((GlucoseUnit(rawValue: glucoseUnitRaw) ?? .default).symbol)")
                        .font(DPFont.micro)
                        .foregroundStyle(DPColor.textSecondary)
                }
            }
            .dpCard()
        }
    }
}

private struct MetricDefinitions: View {
    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            VStack(alignment: .leading, spacing: DPSpacing.m) {
                definition(
                    "Records",
                    "Doses you logged with a time inside the period. Deleted records are excluded; edited records use their current time."
                )
                definition(
                    "Daily totals",
                    "The sum of recorded amounts for each local day, shown separately for every medication and unit. Different medications or units are never added together."
                )
                definition(
                    "Planned doses logged",
                    "Each daily or weekly planned time is one planned dose. A record of the same medication on the same local day matches the closest planned time; each record matches at most one planned dose. Rate = logged ÷ (planned − skipped). A planned dose counts once an hour has passed since its time."
                )
                definition(
                    "Skipped and not logged",
                    "Skipped means you chose Skip. Not logged means no matching record exists; it does not mean the medication wasn’t taken. As-needed medications have no planned doses."
                )
                definition(
                    "Schedules and time zones",
                    "Planned doses are calculated from each medication’s current plan, starting when it was added to diaPilot and ending when it was finished. Days and times use this iPhone’s current time zone."
                )
                definition(
                    "Previous period",
                    "The same number of days immediately before the selected period."
                )
                Text("These figures describe what was recorded. They are not medical advice and don’t suggest dose changes.")
                    .font(DPFont.micro)
                    .foregroundStyle(DPColor.textSecondary)
            }
            .padding(.top, DPSpacing.s)
        } label: {
            Label("How these numbers are calculated", systemImage: "info.circle")
                .font(DPFont.bodyEmphasis)
        }
        .dpCard()
    }

    private func definition(_ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: DPSpacing.xxs) {
            Text(title).font(DPFont.captionEmphasis)
            Text(text)
                .font(DPFont.caption)
                .foregroundStyle(DPColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
