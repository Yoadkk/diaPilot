import SwiftUI

struct MedicationDetailView: View {
    let medicationID: UUID
    let store: MedicationStore
    @State private var presentedSheet: DetailSheet?
    @State private var confirmsFinish = false
    @State private var isFinishing = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let item = store.medication(id: medicationID) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        MedicationDetailHero(
                            item: item,
                            visual: store.visual(for: item.medication)
                        )
                        MedicationLifetimeCard(item: item)
                        MedicationSecondaryFacts(item: item)
                        MedicationLogHistory(logs: logs(for: item))
                        if canStartReplacement(item) {
                            Button("Start Another", systemImage: "arrow.clockwise") {
                                presentedSheet = .replacement
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(DiaPilotStyle.appPrimary)
                            .controlSize(.large)
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("start-replacement")
                        }
                        if canFinish(item) {
                            Button(role: .destructive) {
                                confirmsFinish = true
                            } label: {
                                Text(item.currentInstance == nil ? "Finish Medication" : "Mark Current Item Finished")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .tint(.red)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 3)
                            .accessibilityIdentifier("finish-medication")
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 24)
                }
                .background(DiaPilotStyle.appBackground)
                .navigationTitle(item.medication.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Edit", systemImage: "slider.horizontal.3") {
                            presentedSheet = .edit
                        }
                        .accessibilityIdentifier("edit-medication")
                    }
                }
                .overlay { if isFinishing { ProgressView("Finishing medication") } }
                .safeAreaInset(edge: .bottom) {
                    if canLog(item) {
                        Button { presentedSheet = .log } label: {
                            Text("Log dose")
                                .frame(maxWidth: .infinity)
                        }
                            .buttonStyle(.borderedProminent)
                            .tint(DiaPilotStyle.appPrimary)
                            .controlSize(.large)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 18)
                            .padding(.top, 10)
                            .padding(.bottom, 6)
                            .background(.ultraThinMaterial)
                            .accessibilityIdentifier("detail-log-use")
                    }
                }
                .sheet(item: $presentedSheet) { sheet in
                    switch sheet {
                    case .log:
                        LogUseView(medicationID: medicationID, store: store)
                    case .edit:
                        EditMedicationConfigurationView(item: item, store: store)
                    case .replacement:
                        StartReplacementView(item: item, store: store)
                    }
                }
                .confirmationDialog(
                    "Finish this medication?",
                    isPresented: $confirmsFinish,
                    titleVisibility: .visible
                ) {
                    Button("Finish Medication", role: .destructive) {
                        Task { await finish() }
                    }
                    Button("Cancel", role: .cancel) { }
                } message: {
                    Text(item.currentInstance == nil
                         ? "It will move to Previous Medications. Its logs will be preserved."
                         : "The current physical item and its logs will be preserved until you start another.")
                }
            } else {
                ContentUnavailableView(
                    "Medication unavailable",
                    systemImage: "cross.case",
                    description: Text("This medication could not be loaded.")
                )
            }
        }
        .alert("Action failed", isPresented: errorIsPresented) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(
                errorMessage
                    ?? String(localized: "Please try again.", locale: AppPreferences.localizationLocale)
            )
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    private func finish() async {
        isFinishing = true
        defer { isFinishing = false }
        do {
            try await store.finishCurrentInstance(medicationID: medicationID)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription
                ?? String(localized: "The medication could not be finished.", locale: AppPreferences.localizationLocale)
        }
    }

    private func canLog(_ item: MedicationOverview) -> Bool {
        guard item.medication.lifecycleState == .active else { return false }
        return item.currentInstance?.lifecycleState != .finished
    }

    private func canFinish(_ item: MedicationOverview) -> Bool {
        item.medication.lifecycleState == .active
            && item.currentInstance?.lifecycleState != .finished
    }

    private func canStartReplacement(_ item: MedicationOverview) -> Bool {
        guard let instance = item.currentInstance else { return false }
        return instance.lifecycleState == .finished
            || instance.homePresentationState(on: .now) == .expired
    }

    private func logs(for item: MedicationOverview) -> [DoseLog] {
        guard let instanceID = item.currentInstance?.id else { return item.logs }
        return item.logs.filter { $0.penID == instanceID }
    }
}

private enum DetailSheet: String, Identifiable {
    case log
    case edit
    case replacement

    var id: String { rawValue }
}

private struct MedicationDetailHero: View {
    let item: MedicationOverview
    let visual: MedicationVisual

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.medication.name)
                    .font(.title.bold())
                    .lineLimit(3)
                Text(item.medication.presentationName ?? item.medication.deliveryMethod.displayName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            MedicationDeviceImage(visual: visual)
                .frame(height: 112)
            if item.currentInstance?.lifecycleState == .finished || item.medication.lifecycleState == .finished {
                Label("Finished", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("instance-finished-state")
            } else if item.currentInstance?.homePresentationState(on: .now) == .expired {
                Label("Expired", systemImage: "xmark.octagon.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.red)
            } else {
                ScheduleCompletionLabel(completion: item.completion)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MedicationLifetimeCard: View {
    let item: MedicationOverview
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 14) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 12) {
                    LifetimeMetric(title: startTitle, value: startValue, icon: "calendar", horizontal: true)
                    Divider()
                    LifetimeMetric(
                        title: "Days left",
                        value: item.expirationPresentation.conciseText,
                        icon: "hourglass",
                        accent: item.expirationPresentation.statusColor,
                        horizontal: true
                    )
                    Divider()
                    LifetimeMetric(title: "Expires on", value: expirationValue, icon: "calendar.badge.clock", horizontal: true)
                }
            } else {
                HStack(alignment: .top, spacing: 0) {
                    LifetimeMetric(title: startTitle, value: startValue, icon: "calendar")
                    Divider().frame(height: 60)
                    LifetimeMetric(
                        title: "Days left",
                        value: item.expirationPresentation.conciseText,
                        icon: "hourglass",
                        accent: item.expirationPresentation.statusColor
                    )
                    Divider().frame(height: 60)
                    LifetimeMetric(title: "Expires on", value: expirationValue, icon: "calendar.badge.clock")
                }
            }
            if let progress = item.expirationProgress {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: progress)
                        .tint(item.expirationPresentation.statusColor)
                    Text("\(progress, format: .percent.precision(.fractionLength(0))) of the tracked in-use window")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .diaPilotCard(cornerRadius: 18)
        .accessibilityElement(children: .contain)
    }

    private var startTitle: LocalizedStringKey { item.currentInstance == nil ? "Started" : "Opened on" }
    private var startValue: String {
        let date = item.currentInstance?.openedAt ?? item.medication.startedAt ?? item.medication.createdAt
        return date.formatted(
            .dateTime.month(.abbreviated).day().year().locale(AppPreferences.localizationLocale)
        )
    }
    private var expirationValue: String {
        item.effectiveExpirationDate?.formatted(
            .dateTime.month(.abbreviated).day().year().locale(AppPreferences.localizationLocale)
        ) ?? String(localized: "Unknown", locale: AppPreferences.localizationLocale)
    }
}

private struct LifetimeMetric: View {
    let title: LocalizedStringKey
    let value: String
    let icon: String
    var accent: Color = .primary
    var horizontal = false

    var body: some View {
        Group {
            if horizontal {
                HStack(spacing: 10) {
                    Label(title, systemImage: icon)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                    Text(value)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accent)
                        .multilineTextAlignment(.trailing)
                }
            } else {
                VStack(spacing: 5) {
                    Text(title)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(value)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(accent)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.72)
                    Image(systemName: icon)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct MedicationSecondaryFacts: View {
    let item: MedicationOverview

    var body: some View {
        VStack(spacing: 0) {
            DetailFactRow(label: "Method", value: item.medication.deliveryMethod.displayName)
            Divider()
            DetailFactRow(
                label: "Usual amount",
                value: "\(item.medication.defaultDose.formatted(.number.precision(.fractionLength(0...2)))) \(item.medication.doseUnit.displayName)"
            )
            if let schedule = item.medication.schedule {
                Divider()
                DetailFactRow(label: "Schedule", value: schedule.summary)
            }
            if let alarm = item.medication.alarm {
                Divider()
                DetailFactRow(
                    label: "Priority reminder",
                    value: alarm.isEnabled
                        ? alarm.schedule.summary
                        : String(
                            localized: "Off · \(alarm.schedule.summary)",
                            locale: AppPreferences.localizationLocale
                        )
                )
            }
            if let remaining = item.currentInstance?.remainingQuantity {
                Divider()
                DetailFactRow(
                    label: "Remaining",
                    value: "\(remaining.formatted(.number.precision(.fractionLength(0...2)))) \(item.medication.doseUnit.displayName)"
                )
            }
            if let endedAt = item.medication.endedAt {
                Divider()
                DetailFactRow(label: "Finished", date: endedAt)
            }
            if let notes = item.medication.notes, !notes.isEmpty {
                Divider()
                DetailFactRow(label: "Notes", value: notes)
            }
        }
        .padding(.horizontal, 15)
        .diaPilotCard(cornerRadius: 18)
    }
}

private extension MedicationSchedule {
    var summary: String {
        var calendar = Calendar.current
        calendar.locale = AppPreferences.localizationLocale
        let times = minutesOfDay.map { minutes in
            let date = calendar.date(from: DateComponents(hour: minutes / 60, minute: minutes % 60)) ?? .now
            return date.formatted(.dateTime.hour().minute().locale(AppPreferences.localizationLocale))
        }.joined(separator: ", ")
        if frequency == .weekly, let weekday {
            let symbols = calendar.weekdaySymbols
            let day = symbols.indices.contains(weekday - 1)
                ? symbols[weekday - 1]
                : String(localized: "Weekly", locale: AppPreferences.localizationLocale)
            return String(localized: "\(day) at \(times)", locale: AppPreferences.localizationLocale)
        }
        return String(localized: "Daily at \(times)", locale: AppPreferences.localizationLocale)
    }
}

struct MedicationInstanceDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let instanceID: UUID
    let store: MedicationStore
    @State private var confirmsDelete = false
    @State private var isDeleting = false
    @State private var deletionError: String?

    var body: some View {
        Group {
            if let item = store.instance(id: instanceID) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(item.instance.medicationName)
                                .font(.title.bold())
                            Text(item.instance.presentationName ?? item.instance.deliveryMethod.displayName)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            MedicationDeviceImage(visual: store.visual(for: item.instance))
                                .frame(height: 112)
                            InstanceLifecycleLabel(instance: item.instance)
                        }
                        VStack(spacing: 0) {
                            DetailFactRow(label: "Started", date: item.instance.openedAt)
                            Divider()
                            DetailFactRow(label: "Expiration", value: item.expirationPresentation.fullText)
                            if let endedAt = item.instance.endedAt {
                                Divider()
                                DetailFactRow(label: "Finished", date: endedAt)
                            }
                            if let archivedAt = item.instance.archivedAt {
                                Divider()
                                DetailFactRow(label: "Archived", date: archivedAt)
                            }
                            Divider()
                            DetailFactRow(
                                label: "Usual amount",
                                value: "\(item.instance.defaultDose.formatted(.number.precision(.fractionLength(0...2)))) \(item.instance.doseUnit.displayName)"
                            )
                        }
                        .padding(.horizontal, 15)
                        .diaPilotCard(cornerRadius: 18)
                        MedicationLogHistory(logs: item.logs)
                        if item.instance.lifecycleState == .archived {
                            Button(role: .destructive) {
                                confirmsDelete = true
                            } label: {
                                Text("Delete Archived Pen")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .tint(.red)
                            .controlSize(.large)
                            .accessibilityIdentifier("delete-archived-pen")
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                }
                .background(DiaPilotStyle.appBackground)
                .navigationTitle("Medication History")
                .navigationBarTitleDisplayMode(.inline)
                .overlay { if isDeleting { ProgressView("Deleting archived pen") } }
            } else {
                ContentUnavailableView("Instance unavailable", systemImage: "cross.case")
            }
        }
        .confirmationDialog(
            "Delete this pen?",
            isPresented: $confirmsDelete,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                Task { await deleteArchivedPen() }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("The archived pen will be permanently removed. Its dose logs will remain in medication history without a pen link.")
        }
        .alert("Unable to delete pen", isPresented: deletionErrorIsPresented) {
            Button("OK", role: .cancel) { deletionError = nil }
        } message: {
            Text(
                deletionError
                    ?? String(localized: "Please try again.", locale: AppPreferences.localizationLocale)
            )
        }
    }

    private var deletionErrorIsPresented: Binding<Bool> {
        Binding(
            get: { deletionError != nil },
            set: { if !$0 { deletionError = nil } }
        )
    }

    private func deleteArchivedPen() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await store.deleteArchivedInstance(id: instanceID)
            dismiss()
        } catch {
            deletionError = String(
                localized: "The archived pen could not be deleted. Your history was not changed.",
                locale: AppPreferences.localizationLocale
            )
        }
    }
}

private struct InstanceLifecycleLabel: View {
    let instance: Pen

    var body: some View {
        Label(title, systemImage: icon)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            .accessibilityLabel("Lifecycle: \(title)")
    }

    private var title: String {
        switch instance.lifecycleState {
        case .active:
            String(
                localized: instance.homePresentationState(on: .now) == .expired ? "Active · Expired" : "Active",
                locale: AppPreferences.localizationLocale
            )
        case .finished: String(localized: "Finished", locale: AppPreferences.localizationLocale)
        case .archived: String(localized: "Archived", locale: AppPreferences.localizationLocale)
        }
    }

    private var icon: String {
        switch instance.lifecycleState {
        case .active: "checkmark.circle.fill"
        case .finished: "checkmark.seal.fill"
        case .archived: "archivebox.fill"
        }
    }

    private var color: Color {
        instance.lifecycleState == .active && instance.homePresentationState(on: .now) != .expired
            ? DiaPilotStyle.appPrimary
            : .secondary
    }
}

private struct DetailFactRow: View {
    let label: LocalizedStringKey
    let value: String?
    let date: Date?

    init(label: LocalizedStringKey, value: String) {
        self.label = label
        self.value = value
        date = nil
    }

    init(label: LocalizedStringKey, date: Date) {
        self.label = label
        value = nil
        self.date = date
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
            Spacer(minLength: 12)
            if let value {
                Text(value)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            } else if let date {
                Text(date, format: .dateTime.month(.abbreviated).day().year())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 13)
        .accessibilityElement(children: .combine)
    }
}

private struct MedicationLogHistory: View {
    let logs: [DoseLog]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Dose log")
                    .font(.title3.bold())
                Spacer()
                Text("\(logs.count) log\(logs.count == 1 ? "" : "s")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if logs.isEmpty {
                ContentUnavailableView(
                    "No logs yet",
                    systemImage: "list.bullet.clipboard",
                    description: Text("Recorded use will appear here.")
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .diaPilotCard(cornerRadius: 18)
            } else {
                VStack(spacing: 0) {
                    ForEach(logs) { log in
                        DoseLogRow(log: log)
                        if log.id != logs.last?.id { Divider().padding(.leading, 44) }
                    }
                }
                .padding(.horizontal, 14)
                .diaPilotCard(cornerRadius: 18)
            }
        }
    }
}
