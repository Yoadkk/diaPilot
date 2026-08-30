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
                                .foregroundStyle(DiaPilotStyle.teal)
                                .frame(width: 38, height: 38)
                                .background(DiaPilotStyle.tealSoft, in: .circle)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Previous medications")
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text("\(store.previousMedications.count) finished")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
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
            .background(DiaPilotStyle.canvas)
            .navigationDestination(for: UUID.self) { id in
                MedicationDetailView(medicationID: id, store: store)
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
            store.recentLogs.filter { store.activeMedications.map(\.id).contains($0.medicationID) }
        case .previous:
            store.recentLogs.filter { store.previousMedications.map(\.id).contains($0.medicationID) }
        }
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

private enum LogFilter: String, CaseIterable, Identifiable {
    case all
    case active
    case previous

    var id: String { rawValue }
    var title: String {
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
        if calendar.isDateInToday(group.date) { return "Today" }
        if calendar.isDateInYesterday(group.date) { return "Yesterday" }
        return group.date.formatted(.dateTime.month(.abbreviated).day().year())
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
                .fill(DiaPilotStyle.teal)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            NavigationLink(value: log.medicationID) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(log.medicationName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(2)
                        Text("\(log.amount, format: .number.precision(.fractionLength(0...2))) \(log.unit.displayName)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.right")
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
}

private struct PreviousMedicationsList: View {
    let store: MedicationStore

    var body: some View {
        Group {
            if store.previousMedications.isEmpty {
                ContentUnavailableView(
                    "No previous medications",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Medications you finish will remain here with their logs.")
                )
            } else {
                List(store.previousMedications) { item in
                    NavigationLink(value: item.id) {
                        HStack(spacing: 12) {
                            MedicationDeviceImage(visual: store.visual(for: item.medication))
                                .frame(width: 72, height: 58)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(item.medication.name)
                                    .font(.headline)
                                    .lineLimit(2)
                                Text(item.medication.presentationName ?? item.medication.deliveryMethod.displayName)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                HStack {
                                    if let endedAt = item.medication.endedAt {
                                        Text("Finished \(endedAt, format: .dateTime.month(.abbreviated).day().year())")
                                    }
                                    Spacer(minLength: 8)
                                    Text("\(item.logs.count) log\(item.logs.count == 1 ? "" : "s")")
                                }
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                            }
                        }
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .combine)
                    }
                }
                .scrollContentBackground(.hidden)
                .background(DiaPilotStyle.canvas)
            }
        }
        .navigationTitle("Previous Medications")
        .navigationBarTitleDisplayMode(.inline)
    }
}
