import SwiftUI

struct MedicationHistoryView: View {
    let store: MedicationStore

    private var currentInstances: [MedicationInstanceOverview] {
        store.medicationInstances.filter { $0.instance.lifecycleState == .active }
    }

    private var previousInstances: [MedicationInstanceOverview] {
        store.medicationInstances.filter { $0.instance.lifecycleState != .active }
    }

    var body: some View {
        NavigationStack {
            Group {
                if currentInstances.isEmpty && previousInstances.isEmpty && store.previousMedications.isEmpty {
                    ContentUnavailableView(
                        "No medication history",
                        systemImage: "clock.arrow.circlepath",
                        description: Text("Finished and replacement devices will remain here with their logs.")
                    )
                } else {
                    List {
                        if !currentInstances.isEmpty {
                            Section("Active") {
                                ForEach(currentInstances) { item in instanceLink(item) }
                            }
                        }
                        if !previousInstances.isEmpty {
                            Section("Previous Devices and Packages") {
                                ForEach(previousInstances) { item in instanceLink(item) }
                            }
                        }
                        if !store.previousMedications.isEmpty {
                            Section("Previous Medications") {
                                ForEach(store.previousMedications) { item in
                                    NavigationLink(value: HistoryDestination.medication(item.id)) {
                                        PreviousMedicationRow(item: item, visual: store.visual(for: item.medication))
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(DiaPilotStyle.appBackground)
                }
            }
            .navigationTitle("History")
            .navigationDestination(for: HistoryDestination.self) { destination in
                switch destination {
                case let .medication(id): MedicationDetailView(medicationID: id, store: store)
                case let .instance(id): MedicationInstanceDetailView(instanceID: id, store: store)
                }
            }
            .refreshable { await store.load() }
            .task { await store.load() }
        }
    }

    private func instanceLink(_ item: MedicationInstanceOverview) -> some View {
        NavigationLink(value: HistoryDestination.instance(item.id)) {
            MedicationInstanceHistoryRow(item: item, visual: store.visual(for: item.instance))
        }
    }
}

private enum HistoryDestination: Hashable {
    case medication(UUID)
    case instance(UUID)
}

struct MedicationInstanceHistoryRow: View {
    let item: MedicationInstanceOverview
    let visual: MedicationVisual

    var body: some View {
        HStack(spacing: 12) {
            MedicationDeviceImage(visual: visual)
                .frame(width: 72, height: 58)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.instance.medicationName)
                    .font(.headline)
                    .lineLimit(2)
                Text(item.instance.presentationName ?? item.instance.deliveryMethod.displayName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                HStack(spacing: 7) {
                    Text(lifecycleTitle).fontWeight(.semibold)
                    Text(item.instance.openedAt, format: .dateTime.month(.abbreviated).day().year())
                    Text("· \(item.logs.count) log\(item.logs.count == 1 ? "" : "s")")
                }
                .font(.caption)
                .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("history-instance-\(item.id)")
    }

    private var lifecycleTitle: String {
        switch item.instance.lifecycleState {
        case .active:
            if item.instance.homePresentationState(on: .now) == .expired {
                String(localized: "Active · Expired", locale: AppPreferences.localizationLocale)
            } else {
                String(localized: "Active", locale: AppPreferences.localizationLocale)
            }
        case .finished: String(localized: "Finished", locale: AppPreferences.localizationLocale)
        case .archived: String(localized: "Archived", locale: AppPreferences.localizationLocale)
        }
    }
}

private struct PreviousMedicationRow: View {
    let item: MedicationOverview
    let visual: MedicationVisual

    var body: some View {
        HStack(spacing: 12) {
            MedicationDeviceImage(visual: visual)
                .frame(width: 72, height: 58)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.medication.name).font(.headline)
                Text(item.medication.presentationName ?? item.medication.deliveryMethod.displayName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("Finished · \(item.logs.count) log\(item.logs.count == 1 ? "" : "s")")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
