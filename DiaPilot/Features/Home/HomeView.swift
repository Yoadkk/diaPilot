import SwiftUI
import UIKit

/// The Today tab: next planned dose, today's timeline, quick logging, and medications.
struct HomeView: View {
    let store: MedicationStore
    @Environment(\.openURL) private var openURL
    @State private var presentedSheet: HomeSheet?
    @State private var presentsQuickAdd = false
    @State private var pendingQuickAddSheet: HomeSheet?
    @State private var actionError: String?

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                content(now: context.date)
            }
            .background(DPColor.background)
            .navigationDestination(for: UUID.self) { id in
                MedicationDetailView(medicationID: id, store: store)
            }
            .overlay {
                if store.isLoading && store.activeMedications.isEmpty {
                    ProgressView("Loading medications")
                }
            }
            .refreshable { await store.load() }
            .task {
                await store.load()
                await store.refreshReminderDiagnostics()
            }
            .sheet(item: $presentedSheet) { sheet in
                switch sheet {
                case .add:
                    AddMedicationFlow(store: store)
                case let .log(id, timestamp):
                    LogUseView(medicationID: id, store: store, initialTimestamp: timestamp)
                case .chooseLog:
                    ChooseMedicationToLogView(store: store)
                }
            }
            .sheet(isPresented: $presentsQuickAdd, onDismiss: presentPendingQuickAddSheet) {
                QuickAddSheet(
                    canAddLog: !loggableMedications.isEmpty,
                    addMedication: {
                        pendingQuickAddSheet = .add
                        presentsQuickAdd = false
                    },
                    addLog: {
                        pendingQuickAddSheet = quickLogSheet
                        presentsQuickAdd = false
                    },
                    dismiss: { presentsQuickAdd = false }
                )
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
            }
            .alert("Medication attention needed", isPresented: loadErrorIsPresented) {
                Button("Try Again") { Task { await store.load() } }
                Button("Dismiss", role: .cancel) { store.clearError() }
            } message: {
                Text(
                    store.errorMessage
                        ?? String(localized: "Please try again.", locale: AppPreferences.localizationLocale)
                )
            }
            .alert("Action failed", isPresented: actionErrorIsPresented) {
                Button("OK", role: .cancel) { actionError = nil }
            } message: {
                Text(actionError ?? "")
            }
        }
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        let agenda = store.todayAgenda(now: now)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DPSpacing.xl) {
                TodayHeader(now: now) { presentsQuickAdd = true }

                ReminderStatusBanner(store: store, openURL: { openURL($0) })

                if store.activeMedications.isEmpty {
                    EmptyMedicationView { presentedSheet = .add }
                } else {
                    NextDoseCard(
                        item: agenda.nextItem,
                        agenda: agenda,
                        now: now,
                        visual: { store.visual(for: $0.medication.medication) },
                        log: { item in presentedSheet = .log(item.medication.id, logTimestamp(for: item, now: now)) },
                        skip: { item in perform { try await store.skipOccurrence(item.occurrence) } },
                        snooze: { item, interval in
                            perform { try await store.snoozeOccurrence(item.occurrence, for: interval) }
                        },
                        undo: { item in perform { try await store.clearOccurrenceAction(item.occurrence) } }
                    )

                    TodaySummaryStrip(
                        agenda: agenda,
                        nextReminder: store.reminderDiagnostics.nextReminder,
                        remindersOn: store.remindersRequestedCount > 0
                    )

                    if !loggableMedications.isEmpty {
                        QuickLogRow(
                            medications: loggableMedications,
                            visual: { store.visual(for: $0.medication) },
                            log: { presentedSheet = .log($0, nil) }
                        )
                    }

                    TodayTimelineSection(
                        agenda: agenda,
                        log: { item in presentedSheet = .log(item.medication.id, logTimestamp(for: item, now: now)) },
                        skip: { item in perform { try await store.skipOccurrence(item.occurrence) } },
                        snooze: { item, interval in
                            perform { try await store.snoozeOccurrence(item.occurrence, for: interval) }
                        },
                        undo: { item in perform { try await store.clearOccurrenceAction(item.occurrence) } }
                    )

                    ActiveMedicationSection(
                        medications: store.activeMedications,
                        visualForMedication: store.visual(for:),
                        logAction: { presentedSheet = .log($0, nil) }
                    )
                }
            }
            .padding(.horizontal, DPSpacing.screen)
            .padding(.top, DPSpacing.s)
            .padding(.bottom, DPSpacing.xxxl)
        }
    }

    /// Logging from a planned occurrence pre-fills its scheduled time when that time has
    /// passed today; otherwise the current time. The user can change it before saving.
    private func logTimestamp(for item: TodayAgendaItem, now: Date) -> Date? {
        let scheduled = item.occurrence.scheduledAt
        guard scheduled <= now, Calendar.autoupdatingCurrent.isDate(scheduled, inSameDayAs: now) else { return nil }
        return now.timeIntervalSince(scheduled) < 15 * 60 ? now : scheduled
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        Task {
            do {
                try await action()
            } catch {
                actionError = (error as? LocalizedError)?.errorDescription
                    ?? String(localized: "Please try again.", locale: AppPreferences.localizationLocale)
            }
        }
    }

    private var loggableMedications: [MedicationOverview] {
        store.activeMedications.filter { $0.currentInstance?.lifecycleState != .finished }
    }

    private var quickLogSheet: HomeSheet {
        loggableMedications.only.map { .log($0.id, nil) } ?? .chooseLog
    }

    private func presentPendingQuickAddSheet() {
        guard let pendingQuickAddSheet else { return }
        self.pendingQuickAddSheet = nil
        presentedSheet = pendingQuickAddSheet
    }

    private var loadErrorIsPresented: Binding<Bool> {
        Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.clearError() } }
        )
    }

    private var actionErrorIsPresented: Binding<Bool> {
        Binding(
            get: { actionError != nil },
            set: { if !$0 { actionError = nil } }
        )
    }
}

private enum HomeSheet: Identifiable {
    case add
    case log(UUID, Date?)
    case chooseLog

    var id: String {
        switch self {
        case .add: "add"
        case let .log(id, date): "log-\(id)-\(date?.timeIntervalSince1970 ?? 0)"
        case .chooseLog: "choose-log"
        }
    }
}

private extension Collection {
    var only: Element? { count == 1 ? first : nil }
}

// MARK: - Header

private struct TodayHeader: View {
    let now: Date
    let addAction: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: DPSpacing.l) {
            VStack(alignment: .leading, spacing: DPSpacing.xxs) {
                Text(now, format: .dateTime.weekday(.wide).day().month(.wide).locale(AppPreferences.localizationLocale))
                    .font(DPFont.captionEmphasis)
                    .foregroundStyle(DPColor.textSecondary)
                    .textCase(.uppercase)
                Text("Today")
                    .font(DPFont.screenTitle)
                    .foregroundStyle(DPColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: DPSpacing.m)
            Button(action: addAction) {
                Image(systemName: "plus")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(DPColor.onPrimary)
                    .frame(width: 48, height: 48)
                    .background(DPColor.primary, in: .circle)
            }
            .accessibilityLabel("Quick Add")
            .accessibilityHint("Add a medication or medication log")
            .accessibilityIdentifier("home-quick-add")
        }
        .padding(.top, DPSpacing.xs)
    }
}

// MARK: - Reminder status

/// Shown only when something prevents reminders from working, with the action that fixes it.
struct ReminderStatusBanner: View {
    let store: MedicationStore
    let openURL: (URL) -> Void

    var body: some View {
        if let issue = store.reminderDiagnostics.issue {
            content(for: issue)
        } else if let message = store.priorityReminderIssue {
            DPBanner(
                tone: .warning,
                title: String(localized: "Priority reminder not scheduled", locale: AppPreferences.localizationLocale),
                message: message,
                actionTitle: String(localized: "Open Settings", locale: AppPreferences.localizationLocale),
                action: openSettings
            )
        }
    }

    @ViewBuilder
    private func content(for issue: ReminderIssue) -> some View {
        let locale = AppPreferences.localizationLocale
        switch issue {
        case .permissionNotRequested:
            DPBanner(
                tone: .info,
                title: String(localized: "Turn on reminder notifications", locale: locale),
                message: String(localized: "You have reminders set, but diaPilot hasn’t been allowed to send notifications yet.", locale: locale),
                actionTitle: String(localized: "Allow Notifications", locale: locale),
                action: {
                    Task {
                        _ = await store.requestReminderAuthorization()
                        await store.refreshNotificationSchedules()
                    }
                }
            )
        case .permissionDenied:
            DPBanner(
                tone: .warning,
                title: String(localized: "Reminders can’t be delivered", locale: locale),
                message: String(localized: "Notifications for diaPilot are turned off in iOS Settings, so medication reminders won’t appear.", locale: locale),
                actionTitle: String(localized: "Open Notification Settings", locale: locale),
                action: openSettings
            )
        case .alertsDisabled:
            DPBanner(
                tone: .warning,
                title: String(localized: "Reminder alerts are hidden", locale: locale),
                message: String(localized: "Notifications are allowed, but banners and the Lock Screen are turned off for diaPilot.", locale: locale),
                actionTitle: String(localized: "Open Notification Settings", locale: locale),
                action: openSettings
            )
        case let .schedulingFailed(count):
            DPBanner(
                tone: .warning,
                title: String(localized: "Some reminders weren’t scheduled", locale: locale),
                message: String(localized: "iOS didn’t accept \(count) reminder requests. Pull to refresh to try again.", locale: locale)
            )
        case let .budgetExceeded(count):
            DPBanner(
                tone: .info,
                title: String(localized: "Reminders scheduled in batches", locale: locale),
                message: String(localized: "iOS limits pending notifications, so \(count) later reminders will be scheduled the next time you open diaPilot.", locale: locale)
            )
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            openURL(url)
        }
    }
}

// MARK: - Next dose

private struct NextDoseCard: View {
    let item: TodayAgendaItem?
    let agenda: TodayAgenda
    let now: Date
    let visual: (TodayAgendaItem) -> MedicationVisual
    let log: (TodayAgendaItem) -> Void
    let skip: (TodayAgendaItem) -> Void
    let snooze: (TodayAgendaItem, TimeInterval) -> Void
    let undo: (TodayAgendaItem) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if let item {
            card(for: item)
        } else if !agenda.items.isEmpty {
            completeCard
        } else {
            noPlanCard
        }
    }

    private func card(for item: TodayAgendaItem) -> some View {
        let isToday = Calendar.autoupdatingCurrent.isDate(item.occurrence.scheduledAt, inSameDayAs: now)
        return VStack(alignment: .leading, spacing: DPSpacing.l) {
            HStack(alignment: .center) {
                Group {
                    if isToday {
                        Text("Next planned dose")
                    } else {
                        Text("Next planned dose, later")
                    }
                }
                .font(DPFont.captionEmphasis)
                .foregroundStyle(DPColor.textSecondary)
                .textCase(.uppercase)
                Spacer(minLength: DPSpacing.s)
                StatusBadge(status: item.status)
            }

            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DPSpacing.m))
                : AnyLayout(HStackLayout(alignment: .center, spacing: DPSpacing.l))
            NavigationLink(value: item.medication.id) {
                layout {
                    MedicationDeviceImage(visual: visual(item))
                        .frame(width: 88, height: 66)
                    VStack(alignment: .leading, spacing: DPSpacing.xs) {
                        Text(item.medication.medication.name)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(DPColor.textPrimary)
                            .lineLimit(3)
                        DoseAmountText(
                            amount: item.medication.medication.defaultDose,
                            unit: item.medication.medication.doseUnit,
                            font: DPFont.doseValue
                        )
                        Label {
                            Text(scheduledText(item))
                        } icon: {
                            Image(systemName: "clock")
                        }
                        .font(DPFont.time)
                        .foregroundStyle(DPColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens medication details")

            if case .snoozed = item.status {
                HStack(spacing: DPSpacing.s) {
                    Button("Log Dose") { log(item) }
                        .buttonStyle(.dpPrimary)
                        .accessibilityIdentifier("next-dose-log")
                    Button("Cancel Snooze") { undo(item) }
                        .buttonStyle(.dpSecondary)
                }
            } else if isToday {
                VStack(spacing: DPSpacing.s) {
                    Button("Log Dose") { log(item) }
                        .buttonStyle(.dpPrimary)
                        .accessibilityIdentifier("next-dose-log")
                    HStack(spacing: DPSpacing.s) {
                        SnoozeMenu { interval in snooze(item, interval) }
                        Button("Skip") { skip(item) }
                            .buttonStyle(.dp(.secondary, size: .compact))
                            .accessibilityHint("Records that you chose not to log this planned dose")
                    }
                }
            }
        }
        .padding(DPSpacing.l)
        .background(DPColor.surface, in: .rect(cornerRadius: DPRadius.xl))
        .overlay {
            RoundedRectangle(cornerRadius: DPRadius.xl)
                .strokeBorder(borderColor(item.status), lineWidth: 1.5)
        }
        .accessibilityIdentifier("next-dose-card")
    }

    private var completeCard: some View {
        HStack(spacing: DPSpacing.m) {
            DPIconTile(systemName: "checkmark", tint: DPColor.success, background: DPColor.successSoft)
            VStack(alignment: .leading, spacing: DPSpacing.xxs) {
                Text("Today’s plan is complete")
                    .font(DPFont.cardTitle)
                Text("Every planned dose today is logged or skipped.")
                    .font(DPFont.caption)
                    .foregroundStyle(DPColor.textSecondary)
            }
        }
        .dpCard()
        .accessibilityElement(children: .combine)
    }

    private var noPlanCard: some View {
        HStack(spacing: DPSpacing.m) {
            DPIconTile(systemName: "calendar")
            VStack(alignment: .leading, spacing: DPSpacing.xxs) {
                Text("No planned doses today")
                    .font(DPFont.cardTitle)
                Text("Log doses whenever you take them, or add a schedule to a medication to see it here.")
                    .font(DPFont.caption)
                    .foregroundStyle(DPColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .dpCard()
        .accessibilityElement(children: .combine)
    }

    private func scheduledText(_ item: TodayAgendaItem) -> String {
        let locale = AppPreferences.localizationLocale
        let date = item.occurrence.scheduledAt
        if Calendar.autoupdatingCurrent.isDate(date, inSameDayAs: now) {
            return date.formatted(.dateTime.hour().minute().locale(locale))
        }
        return date.formatted(.dateTime.weekday(.abbreviated).hour().minute().locale(locale))
    }

    private func borderColor(_ status: DoseOccurrenceStatus) -> Color {
        switch status {
        case .overdue: DPColor.warning.opacity(0.5)
        case .due: DPColor.primary.opacity(0.55)
        default: DPColor.separator
        }
    }
}

private struct SnoozeMenu: View {
    let snooze: (TimeInterval) -> Void

    var body: some View {
        Menu {
            Button("15 minutes") { snooze(15 * 60) }
            Button("30 minutes") { snooze(30 * 60) }
            Button("1 hour") { snooze(60 * 60) }
        } label: {
            Label("Snooze", systemImage: "zzz")
                .font(DPFont.captionEmphasis)
                .foregroundStyle(DPColor.primary)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(DPColor.surface, in: .rect(cornerRadius: DPRadius.m))
                .overlay {
                    RoundedRectangle(cornerRadius: DPRadius.m)
                        .strokeBorder(DPColor.primary.opacity(0.35), lineWidth: 1)
                }
        }
        .accessibilityHint("Delays this reminder without logging the dose")
    }
}

// MARK: - Summary

private struct TodaySummaryStrip: View {
    let agenda: TodayAgenda
    let nextReminder: Date?
    let remindersOn: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: DPSpacing.s) { tiles }
            VStack(spacing: DPSpacing.s) { tiles }
        }
    }

    @ViewBuilder
    private var tiles: some View {
        let locale = AppPreferences.localizationLocale
        DPMetricTile(
            title: String(localized: "Logged today", locale: locale),
            value: agenda.logsToday.count.formatted(.number.locale(locale))
        )
        DPMetricTile(
            title: String(localized: "Planned left", locale: locale),
            value: agenda.remainingCount.formatted(.number.locale(locale)),
            footnote: agenda.items.isEmpty
                ? nil
                : String(localized: "of \(agenda.items.count) today", locale: locale)
        )
        DPMetricTile(
            title: String(localized: "Next reminder", locale: locale),
            value: nextReminderText,
            footnote: remindersOn ? nil : String(localized: "Reminders off", locale: locale)
        )
    }

    private var nextReminderText: String {
        guard let nextReminder else { return "—" }
        let locale = AppPreferences.localizationLocale
        if Calendar.autoupdatingCurrent.isDateInToday(nextReminder) {
            return nextReminder.formatted(.dateTime.hour().minute().locale(locale))
        }
        return nextReminder.formatted(.dateTime.weekday(.abbreviated).hour().minute().locale(locale))
    }
}

// MARK: - Quick log

private struct QuickLogRow: View {
    let medications: [MedicationOverview]
    let visual: (MedicationOverview) -> MedicationVisual
    let log: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DPSpacing.s) {
            DPSectionHeader(title: "Quick log", subtitle: "Records your usual amount after you confirm.")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DPSpacing.s) {
                    ForEach(medications) { item in
                        Button { log(item.id) } label: {
                            HStack(spacing: DPSpacing.s) {
                                Image(systemName: item.medication.deliveryMethod.systemImage)
                                    .foregroundStyle(DPColor.primary)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(item.medication.name)
                                        .font(DPFont.captionEmphasis)
                                        .foregroundStyle(DPColor.textPrimary)
                                        .lineLimit(1)
                                    Text(DoseAmountText.accessibilityText(
                                        amount: item.medication.defaultDose,
                                        unit: item.medication.doseUnit
                                    ))
                                    .font(DPFont.micro)
                                    .foregroundStyle(DPColor.textSecondary)
                                }
                            }
                            .padding(.horizontal, DPSpacing.m)
                            .frame(minHeight: 48)
                            .background(DPColor.surface, in: .capsule)
                            .overlay { Capsule().strokeBorder(DPColor.separator, lineWidth: 1) }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Log \(item.medication.name)"))
                        .accessibilityIdentifier("quick-log-chip-\(item.id)")
                    }
                }
                .padding(.vertical, DPSpacing.xxs)
            }
            .scrollClipDisabled()
        }
    }
}

// MARK: - Timeline

private struct TodayTimelineSection: View {
    let agenda: TodayAgenda
    let log: (TodayAgendaItem) -> Void
    let skip: (TodayAgendaItem) -> Void
    let snooze: (TodayAgendaItem, TimeInterval) -> Void
    let undo: (TodayAgendaItem) -> Void

    private enum Entry: Identifiable {
        case planned(TodayAgendaItem)
        case record(DoseLog)

        var id: String {
            switch self {
            case let .planned(item): "planned-\(item.id)"
            case let .record(log): "record-\(log.id)"
            }
        }

        var time: Date {
            switch self {
            case let .planned(item): item.resolved.matchedLog?.timestamp ?? item.occurrence.scheduledAt
            case let .record(log): log.timestamp
            }
        }
    }

    private var entries: [Entry] {
        (agenda.items.map(Entry.planned) + agenda.unmatchedLogs.map(Entry.record))
            .sorted { $0.time < $1.time }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DPSpacing.s) {
            DPSectionHeader(title: "Today’s timeline")
            if entries.isEmpty {
                Text("Nothing planned or recorded yet today.")
                    .font(DPFont.caption)
                    .foregroundStyle(DPColor.textSecondary)
                    .dpCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(entries) { entry in
                        row(entry)
                        if entry.id != entries.last?.id {
                            Divider().padding(.leading, 72)
                        }
                    }
                }
                .padding(.vertical, DPSpacing.xs)
                .diaPilotCard(cornerRadius: DPRadius.l)
            }
        }
    }

    @ViewBuilder
    private func row(_ entry: Entry) -> some View {
        switch entry {
        case let .planned(item):
            TimelineRow(
                time: item.occurrence.scheduledAt,
                title: item.medication.medication.name,
                amount: item.resolved.matchedLog?.amount ?? item.medication.medication.defaultDose,
                unit: item.resolved.matchedLog?.unit ?? item.medication.medication.doseUnit,
                detail: item.resolved.matchedLog.map { loggedAtText($0.timestamp) },
                status: item.status
            )
            .contextMenu { plannedActions(item) }
            .accessibilityActions { plannedActions(item) }
        case let .record(log):
            TimelineRow(
                time: log.timestamp,
                title: log.medicationName,
                amount: log.amount,
                unit: log.unit,
                detail: String(localized: "Recorded, not on a plan", locale: AppPreferences.localizationLocale),
                status: .logged
            )
        }
    }

    @ViewBuilder
    private func plannedActions(_ item: TodayAgendaItem) -> some View {
        switch item.status {
        case .logged:
            EmptyView()
        case .skipped:
            Button("Undo Skip", systemImage: "arrow.uturn.backward") { undo(item) }
        case .snoozed:
            Button("Log Dose", systemImage: "plus.circle") { log(item) }
            Button("Cancel Snooze", systemImage: "bell") { undo(item) }
        case .upcoming, .due, .overdue, .notLogged:
            Button("Log Dose", systemImage: "plus.circle") { log(item) }
            Button("Snooze 15 Minutes", systemImage: "zzz") { snooze(item, 15 * 60) }
            Button("Skip", systemImage: "forward.end") { skip(item) }
        }
    }

    private func loggedAtText(_ date: Date) -> String {
        let time = date.formatted(.dateTime.hour().minute().locale(AppPreferences.localizationLocale))
        return String(localized: "Logged at \(time)", locale: AppPreferences.localizationLocale)
    }
}

private struct TimelineRow: View {
    let time: Date
    let title: String
    let amount: Double
    let unit: DoseUnit
    let detail: String?
    let status: DoseOccurrenceStatus

    var body: some View {
        let style = DoseStatusStyle(status)
        HStack(alignment: .top, spacing: DPSpacing.m) {
            Text(time, format: .dateTime.hour().minute().locale(AppPreferences.localizationLocale))
                .font(DPFont.time)
                .foregroundStyle(DPColor.textSecondary)
                .frame(minWidth: 52, alignment: .leading)
            Image(systemName: style.systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(style.foreground)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DPSpacing.xxs) {
                Text(title)
                    .font(DPFont.bodyEmphasis)
                    .foregroundStyle(DPColor.textPrimary)
                    .lineLimit(2)
                DoseAmountText(amount: amount, unit: unit)
                if let detail {
                    Text(detail)
                        .font(DPFont.micro)
                        .foregroundStyle(DPColor.textSecondary)
                }
            }
            Spacer(minLength: DPSpacing.xs)
            StatusBadge(status: status)
        }
        .padding(.horizontal, DPSpacing.m)
        .padding(.vertical, DPSpacing.m)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Medications

private struct ActiveMedicationSection: View {
    let medications: [MedicationOverview]
    let visualForMedication: (Medication) -> MedicationVisual
    let logAction: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DPSpacing.m) {
            DPSectionHeader(title: "My Medications")
            ForEach(medications) { medication in
                MedicationCard(
                    item: medication,
                    visual: visualForMedication(medication.medication),
                    logAction: logAction
                )
            }
        }
    }
}

private struct EmptyMedicationView: View {
    let addAction: () -> Void

    var body: some View {
        DPEmptyState(
            systemImage: "cross.case.fill",
            title: "Add your current medication",
            message: "Choose it from the catalog. After that, logging a dose takes only a couple of taps."
        ) {
            Button("Add Medication", systemImage: "plus", action: addAction)
                .buttonStyle(.dp(.primary, fullWidth: false))
                .accessibilityIdentifier("empty-add-medication")
        }
    }
}

private struct QuickAddSheet: View {
    let canAddLog: Bool
    let addMedication: () -> Void
    let addLog: () -> Void
    let dismiss: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    quickAddButton(
                        title: "Add Medication or Device",
                        subtitle: "Set up a medication, pen, or package.",
                        systemImage: "cross.case.fill",
                        identifier: "quick-add-medication",
                        action: addMedication
                    )
                    quickAddButton(
                        title: "Add Medication Log",
                        subtitle: canAddLog
                            ? "Record a dose or medication use."
                            : "Add a medication before recording a log.",
                        systemImage: "list.clipboard.fill",
                        identifier: "quick-add-log",
                        action: addLog
                    )
                    .disabled(!canAddLog)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(DiaPilotStyle.appBackground)
            .navigationTitle("Quick Add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: dismiss)
                        .accessibilityIdentifier("quick-add-done")
                }
            }
        }
        .accessibilityIdentifier("quick-add-sheet")
    }

    private func quickAddButton(
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        systemImage: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(DiaPilotStyle.appPrimary, in: .rect(cornerRadius: 11))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 5)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
