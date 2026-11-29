import SwiftUI

struct MedicationLogView: View {
    let store: MedicationStore
    @State private var filter: LogFilter = .all

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    Text("Log")
                        .font(.largeTitle.bold())
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Picker("Log filter", selection: $filter) {
                        ForEach(LogFilter.allCases) { option in
                            Text(option.title).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)

                    if groups.isEmpty {
                        ContentUnavailableView(
                            "No logged activity",
                            systemImage: "list.bullet.clipboard",
                            description: Text("Use Log from an active medication to record what you used.")
                        )
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 30)
                        .diaPilotCard(cornerRadius: 20)
                    } else {
                        ForEach(groups) { group in
                            LogDaySection(group: group)
                        }
                    }

                    NavigationLink(value: LogDestination.previousMedications) {
                        HStack(spacing: 12) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.title3)
                                .foregroundStyle(DiaPilotStyle.appPrimary)
                                .frame(width: 38, height: 38)
                                .background(DiaPilotStyle.appPrimarySoft, in: .circle)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Previous medications")
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text("\(previousCount) previous")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.forward")
                                .font(.caption.bold())
                                .foregroundStyle(.tertiary)
                        }
                        .padding(14)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .diaPilotCard(cornerRadius: 18)
                    .accessibilityIdentifier("previous-medications")
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 32)
            }
            .background(DiaPilotStyle.appBackground)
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
            .refreshable { await store.load() }
            .task { await store.load() }
        }
    }

    private var filteredLogs: [DoseLog] {
        switch filter {
        case .all:
            store.recentLogs
        case .active:
            store.recentLogs.filter(isActiveLog)
        case .previous:
            store.recentLogs.filter { !isActiveLog($0) }
        }
    }

    private var previousCount: Int {
        store.medicationInstances.filter { $0.instance.lifecycleState != .active }.count
            + store.previousMedications.filter { $0.currentInstance == nil }.count
    }

    private func isActiveLog(_ log: DoseLog) -> Bool {
        if let instanceID = log.penID {
            return store.instance(id: instanceID)?.instance.lifecycleState == .active
        }
        return store.activeMedications.contains { $0.id == log.medicationID }
    }

    private var groups: [LogDayGroup] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filteredLogs) { calendar.startOfDay(for: $0.timestamp) }
        return grouped
            .map { LogDayGroup(date: $0.key, logs: $0.value.sorted { $0.timestamp > $1.timestamp }) }
            .sorted { $0.date > $1.date }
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

private enum LogFilter: String, CaseIterable, Identifiable {
    case all
    case active
    case previous

    var id: String { rawValue }
    var title: LocalizedStringResource {
        switch self {
        case .all: "All"
        case .active: "Active"
        case .previous: "Previous"
        }
    }
}

private struct LogDayGroup: Identifiable {
    let date: Date
    let logs: [DoseLog]
    var id: Date { date }
}

private struct LogDaySection: View {
    let group: LogDayGroup

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(dayTitle)
                .font(.subheadline.bold())
            VStack(spacing: 0) {
                ForEach(group.logs) { log in
                    LogTimelineRow(log: log)
                    if log.id != group.logs.last?.id {
                        Divider().padding(.leading, 76)
                    }
                }
            }
        }
    }

    private var dayTitle: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(group.date) {
            return String(localized: "Today", locale: AppPreferences.localizationLocale)
        }
        if calendar.isDateInYesterday(group.date) {
            return String(localized: "Yesterday", locale: AppPreferences.localizationLocale)
        }
        return group.date.formatted(
            .dateTime.month(.abbreviated).day().year().locale(AppPreferences.localizationLocale)
        )
    }
}

private struct LogTimelineRow: View {
    let log: DoseLog

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(log.timestamp, format: .dateTime.hour().minute())
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 54, alignment: .trailing)
            Circle()
                .fill(DiaPilotStyle.appPrimary)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            NavigationLink(value: destination) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(log.medicationName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                        Text("\(log.amount, format: .number.precision(.fractionLength(0...2))) \(log.unit.displayName)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if let notes = log.notes, !notes.isEmpty {
                            Text("“\(notes)”")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.forward")
                        .font(.caption.bold())
                        .foregroundStyle(.tertiary)
                }
                .padding(13)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .diaPilotCard(cornerRadius: 14)
        }
        .padding(.vertical, 5)
        .accessibilityElement(children: .contain)
    }

    private var destination: LogItemDestination {
        .log(log.id)
    }
}

private struct DoseLogDetailView: View {
    let logID: UUID
    let store: MedicationStore
    @State private var isEditing = false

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
                }
                .scrollContentBackground(.hidden)
                .background(DiaPilotStyle.appBackground)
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
