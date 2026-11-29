import SwiftUI

/// The History tab: every record grouped by day, filterable by medication and period,
/// searchable by name or note, with edit and delete (confirmed) on each record.
struct MedicationLogView: View {
    let store: MedicationStore
    @State private var medicationFilter: UUID?
    @State private var period: HistoryPeriod = .all
    @State private var searchText = ""
    @State private var pendingDeletion: DoseLog?
    @State private var editingLog: DoseLog?
    @State private var actionError: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HistoryFilterBar(
                        medications: filterableMedications,
                        medicationFilter: $medicationFilter,
                        period: $period
                    )
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                if let error = store.errorMessage {
                    Section {
                        DPBanner(
                            tone: .warning,
                            title: String(localized: "History couldn’t be loaded", locale: AppPreferences.localizationLocale),
                            message: error,
                            actionTitle: String(localized: "Try Again", locale: AppPreferences.localizationLocale),
                            action: { Task { await store.load() } }
                        )
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                }

                if store.recentLogs.isEmpty {
                    Section {
                        DPEmptyState(
                            systemImage: "list.bullet.clipboard",
                            title: "No records yet",
                            message: "Doses you log from Today or a medication appear here, grouped by day."
                        )
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                } else if groups.isEmpty {
                    Section {
                        DPEmptyState(
                            systemImage: "line.3.horizontal.decrease.circle",
                            title: "No matching records",
                            message: "Try another medication, a longer period, or a different search."
                        ) {
                            Button("Clear Filters") {
                                medicationFilter = nil
                                period = .all
                                searchText = ""
                            }
                            .buttonStyle(.dp(.secondary, size: .compact, fullWidth: false))
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                } else {
                    ForEach(groups) { group in
                        Section {
                            ForEach(group.logs) { log in
                                NavigationLink(value: LogItemDestination.log(log.id)) {
                                    HistoryRecordRow(log: log)
                                }
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button("Delete", systemImage: "trash", role: .destructive) {
                                        pendingDeletion = log
                                    }
                                    Button("Edit", systemImage: "pencil") {
                                        editingLog = log
                                    }
                                    .tint(DPColor.primary)
                                }
                                .contextMenu {
                                    Button("Edit", systemImage: "pencil") { editingLog = log }
                                    Button("Delete", systemImage: "trash", role: .destructive) {
                                        pendingDeletion = log
                                    }
                                }
                            }
                        } header: {
                            HistoryDayHeader(group: group)
                        }
                    }
                }

            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(DPColor.background)
            .navigationTitle("History")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: LogDestination.previousMedications) {
                        Label("Previous medications (\(previousCount))", systemImage: "clock.arrow.circlepath")
                    }
                    .accessibilityIdentifier("previous-medications")
                }
            }
            .searchable(text: $searchText, prompt: Text("Medication or note"))
            .navigationDestination(for: LogItemDestination.self) { destination in
                switch destination {
                case let .medication(id): MedicationDetailView(medicationID: id, store: store)
                case let .instance(id): MedicationInstanceDetailView(instanceID: id, store: store)
                case let .log(id): DoseLogDetailView(logID: id, store: store)
                }
            }
            .navigationDestination(for: LogDestination.self) { destination in
                switch destination {
                case .previousMedications:
                    PreviousMedicationsList(store: store)
                }
            }
            .sheet(item: $editingLog) { log in
                EditDoseLogView(log: log, store: store)
            }
            .confirmationDialog(
                "Delete this record?",
                isPresented: deletionIsPresented,
                titleVisibility: .visible,
                presenting: pendingDeletion
            ) { log in
                Button("Delete Record", role: .destructive) {
                    Task { await delete(log) }
                }
                Button("Cancel", role: .cancel) { pendingDeletion = nil }
            } message: { log in
                Text(deletionMessage(log))
            }
            .alert("Action failed", isPresented: actionErrorIsPresented) {
                Button("OK", role: .cancel) { actionError = nil }
            } message: {
                Text(actionError ?? "")
            }
            .refreshable { await store.load() }
            .task { await store.load() }
        }
    }

    private var filterableMedications: [HistoryMedicationOption] {
        var seen = Set<UUID>()
        var result: [HistoryMedicationOption] = []
        for log in store.recentLogs where !seen.contains(log.medicationID) {
            seen.insert(log.medicationID)
            result.append(HistoryMedicationOption(
                id: log.medicationID,
                name: store.medication(id: log.medicationID)?.medication.name ?? log.medicationName
            ))
        }
        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var filteredLogs: [DoseLog] {
        let calendar = Calendar.autoupdatingCurrent
        let start = period.startDate(now: .now, calendar: calendar)
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return store.recentLogs.filter { log in
            if let medicationFilter, log.medicationID != medicationFilter { return false }
            if let start, log.timestamp < start { return false }
            if !query.isEmpty {
                let inName = log.medicationName.localizedCaseInsensitiveContains(query)
                let inNotes = log.notes?.localizedCaseInsensitiveContains(query) ?? false
                if !inName && !inNotes { return false }
            }
            return true
        }
    }

    private var previousCount: Int {
        store.medicationInstances.filter { $0.instance.lifecycleState != .active }.count
            + store.previousMedications.filter { $0.currentInstance == nil }.count
    }

    private var groups: [LogDayGroup] {
        let calendar = Calendar.autoupdatingCurrent
        let grouped = Dictionary(grouping: filteredLogs) { calendar.startOfDay(for: $0.timestamp) }
        return grouped
            .map { LogDayGroup(date: $0.key, logs: $0.value.sorted { $0.timestamp > $1.timestamp }) }
            .sorted { $0.date > $1.date }
    }

    private var deletionIsPresented: Binding<Bool> {
        Binding(
            get: { pendingDeletion != nil },
            set: { if !$0 { pendingDeletion = nil } }
        )
    }

    private var actionErrorIsPresented: Binding<Bool> {
        Binding(
            get: { actionError != nil },
            set: { if !$0 { actionError = nil } }
        )
    }

    private func deletionMessage(_ log: DoseLog) -> String {
        let locale = AppPreferences.localizationLocale
        let amount = DoseAmountText.accessibilityText(amount: log.amount, unit: log.unit)
        let date = log.timestamp.formatted(.dateTime.month(.abbreviated).day().hour().minute().locale(locale))
        return String(
            localized: "\(log.medicationName), \(amount), \(date). This removes the record from history and analytics. Any tracked remaining quantity is restored.",
            locale: locale
        )
    }

    private func delete(_ log: DoseLog) async {
        pendingDeletion = nil
        do {
            try await store.deleteDoseLog(id: log.id)
        } catch {
            actionError = String(localized: "The record could not be deleted.", locale: AppPreferences.localizationLocale)
        }
    }
}

private enum HistoryPeriod: String, CaseIterable, Identifiable {
    case week
    case month
    case quarter
    case all

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .week: "7 days"
        case .month: "30 days"
        case .quarter: "90 days"
        case .all: "All"
        }
    }

    func startDate(now: Date, calendar: Calendar) -> Date? {
        let days: Int? = switch self {
        case .week: 7
        case .month: 30
        case .quarter: 90
        case .all: nil
        }
        guard let days else { return nil }
        return calendar.date(byAdding: .day, value: -(days - 1), to: calendar.startOfDay(for: now))
    }
}

private struct HistoryMedicationOption: Identifiable, Hashable {
    let id: UUID
    let name: String
}

private struct HistoryFilterBar: View {
    let medications: [HistoryMedicationOption]
    @Binding var medicationFilter: UUID?
    @Binding var period: HistoryPeriod

    var body: some View {
        VStack(alignment: .leading, spacing: DPSpacing.s) {
            Picker("Period", selection: $period) {
                ForEach(HistoryPeriod.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("history-period")

            if medications.count > 1 {
                Menu {
                    Picker("Medication", selection: $medicationFilter) {
                        Text("All medications").tag(UUID?.none)
                        ForEach(medications) { medication in
                            Text(medication.name).tag(UUID?.some(medication.id))
                        }
                    }
                } label: {
                    Label(selectedName, systemImage: "line.3.horizontal.decrease.circle")
                        .font(DPFont.captionEmphasis)
                        .foregroundStyle(DPColor.primary)
                        .padding(.horizontal, DPSpacing.m)
                        .frame(minHeight: 36)
                        .background(DPColor.primarySoft, in: .capsule)
                }
                .accessibilityIdentifier("history-medication-filter")
            }
        }
        .padding(.vertical, DPSpacing.xs)
    }

    private var selectedName: String {
        if let medicationFilter, let match = medications.first(where: { $0.id == medicationFilter }) {
            return match.name
        }
        return String(localized: "All medications", locale: AppPreferences.localizationLocale)
    }
}

private enum LogDestination: Hashable {
    case previousMedications
}

private enum LogItemDestination: Hashable {
    case medication(UUID)
    case instance(UUID)
    case log(UUID)
}

private struct LogDayGroup: Identifiable {
    let date: Date
    let logs: [DoseLog]
    var id: Date { date }
}

private struct HistoryDayHeader: View {
    let group: LogDayGroup

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(dayTitle)
                .font(DPFont.captionEmphasis)
                .foregroundStyle(DPColor.textPrimary)
            Spacer()
            Text(countText)
                .font(DPFont.micro)
                .foregroundStyle(DPColor.textSecondary)
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var countText: String {
        let count = group.logs.count
        if count == 1 {
            return String(localized: "1 record", locale: AppPreferences.localizationLocale)
        }
        return String(localized: "\(count) records", locale: AppPreferences.localizationLocale)
    }

    private var dayTitle: String {
        let calendar = Calendar.autoupdatingCurrent
        if calendar.isDateInToday(group.date) {
            return String(localized: "Today", locale: AppPreferences.localizationLocale)
        }
        if calendar.isDateInYesterday(group.date) {
            return String(localized: "Yesterday", locale: AppPreferences.localizationLocale)
        }
        return group.date.formatted(
            .dateTime.weekday(.wide).month(.abbreviated).day().year().locale(AppPreferences.localizationLocale)
        )
    }
}

private struct HistoryRecordRow: View {
    let log: DoseLog

    var body: some View {
        HStack(alignment: .top, spacing: DPSpacing.m) {
            Text(log.timestamp, format: .dateTime.hour().minute().locale(AppPreferences.localizationLocale))
                .font(DPFont.time)
                .foregroundStyle(DPColor.textSecondary)
                .frame(minWidth: 52, alignment: .leading)
            VStack(alignment: .leading, spacing: DPSpacing.xxs) {
                Text(log.medicationName)
                    .font(DPFont.bodyEmphasis)
                    .foregroundStyle(DPColor.textPrimary)
                    .lineLimit(2)
                DoseAmountText(amount: log.amount, unit: log.unit)
                if let notes = log.notes, !notes.isEmpty {
                    Text(notes)
                        .font(DPFont.caption)
                        .foregroundStyle(DPColor.textSecondary)
                        .lineLimit(2)
                }
            }
        }
        .padding(.vertical, DPSpacing.xxs)
        .accessibilityElement(children: .combine)
    }
}

private struct DoseLogDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let logID: UUID
    let store: MedicationStore
    @State private var isEditing = false
    @State private var confirmsDeletion = false
    @State private var deletionFailed = false

    var body: some View {
        Group {
            if let log = store.log(id: logID) {
                List {
                    Section("Log Details") {
                        LabeledContent("Medication", value: log.medicationName)
                        LabeledContent("Amount") {
                            Text("\(log.amount, format: .number.precision(.fractionLength(0...2))) \(log.unit.displayName)")
                        }
                        LabeledContent("When") {
                            Text(log.timestamp, format: .dateTime.year().month().day().hour().minute())
                        }
                    }
                    Section("Notes") {
                        if let notes = log.notes, !notes.isEmpty {
                            Text(notes)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        } else {
                            Text("No notes")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Section {
                        NavigationLink(value: LogItemDestination.medication(log.medicationID)) {
                            Label("View Medication", systemImage: "cross.case")
                        }
                    }
                    Section {
                        Button("Delete Record", systemImage: "trash", role: .destructive) {
                            confirmsDeletion = true
                        }
                        .accessibilityIdentifier("log-delete")
                    } footer: {
                        Text("Deleting removes this record from history and analytics.")
                    }
                }
                .scrollContentBackground(.hidden)
                .background(DiaPilotStyle.appBackground)
                .confirmationDialog(
                    "Delete this record?",
                    isPresented: $confirmsDeletion,
                    titleVisibility: .visible
                ) {
                    Button("Delete Record", role: .destructive) {
                        Task {
                            do {
                                try await store.deleteDoseLog(id: log.id)
                                dismiss()
                            } catch {
                                deletionFailed = true
                            }
                        }
                    }
                    Button("Cancel", role: .cancel) { }
                } message: {
                    Text("This can’t be undone. Any tracked remaining quantity is restored.")
                }
                .alert("The record could not be deleted.", isPresented: $deletionFailed) {
                    Button("OK", role: .cancel) { }
                }
                .navigationTitle("Log Detail")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Edit", systemImage: "pencil") { isEditing = true }
                            .accessibilityIdentifier("log-edit")
                    }
                }
                .sheet(isPresented: $isEditing) {
                    EditDoseLogView(log: log, store: store)
                }
            } else {
                ContentUnavailableView("Log unavailable", systemImage: "list.clipboard")
            }
        }
    }
}

private struct EditDoseLogView: View {
    @Environment(\.dismiss) private var dismiss
    let log: DoseLog
    let store: MedicationStore
    @State private var timestamp: Date
    @State private var notes: String
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(log: DoseLog, store: MedicationStore) {
        self.log = log
        self.store = store
        _timestamp = State(initialValue: log.timestamp)
        _notes = State(initialValue: log.notes ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Log") {
                    LabeledContent("Medication", value: log.medicationName)
                    LabeledContent("Amount") {
                        Text("\(log.amount, format: .number.precision(.fractionLength(0...2))) \(log.unit.displayName)")
                    }
                    DatePicker("When", selection: $timestamp, in: ...Date.now)
                }
                Section("Notes") {
                    TextField("Notes (optional)", text: $notes, axis: .vertical)
                        .lineLimit(3...8)
                        .accessibilityIdentifier("log-edit-notes")
                }
            }
            .navigationTitle("Edit Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(isSaving)
                        .accessibilityIdentifier("log-edit-save")
                }
            }
            .disabled(isSaving)
            .overlay { if isSaving { ProgressView("Saving log") } }
        }
        .alert("Log wasn’t saved", isPresented: errorIsPresented) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "Please try again.")
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await store.updateDoseLog(id: log.id, timestamp: timestamp, notes: notes)
            dismiss()
        } catch {
            errorMessage = String(
                localized: "The log could not be updated.",
                locale: AppPreferences.localizationLocale
            )
        }
    }
}

private struct PreviousMedicationsList: View {
    let store: MedicationStore

    private var instances: [MedicationInstanceOverview] {
        store.medicationInstances.filter { $0.instance.lifecycleState != .active }
    }

    private var medications: [MedicationOverview] {
        store.previousMedications.filter { $0.currentInstance == nil }
    }

    var body: some View {
        Group {
            if instances.isEmpty && medications.isEmpty {
                ContentUnavailableView(
                    "No previous medications",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Medications you finish will remain here with their logs.")
                )
            } else {
                List {
                    if !instances.isEmpty {
                        Section("Devices and Packages") {
                            ForEach(instances) { item in
                                NavigationLink(value: LogItemDestination.instance(item.id)) {
                                    MedicationInstanceHistoryRow(item: item, visual: store.visual(for: item.instance))
                                }
                            }
                        }
                    }
                    if !medications.isEmpty {
                        Section("Medications") {
                            ForEach(medications) { item in
                                NavigationLink(value: LogItemDestination.medication(item.id)) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.medication.name).font(.headline)
                                        Text("Finished · \(item.logs.count) log\(item.logs.count == 1 ? "" : "s")")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .background(DiaPilotStyle.appBackground)
            }
        }
        .navigationTitle("Previous Medications")
        .navigationBarTitleDisplayMode(.inline)
    }
}
