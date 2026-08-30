import SwiftUI

struct MedicationHistoryView: View {
    let store: MedicationStore

    var body: some View {
        NavigationStack {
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
                            MedicationHistoryRow(
                                item: item,
                                visual: store.visual(for: item.medication)
                            )
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(DiaPilotStyle.canvas)
                }
            }
            .navigationTitle("History")
            .navigationDestination(for: UUID.self) { id in
                MedicationDetailView(medicationID: id, store: store)
            }
            .refreshable { await store.load() }
            .task { await store.load() }
        }
    }
}

private struct MedicationHistoryRow: View {
    let item: MedicationOverview
    let visual: MedicationVisual

    var body: some View {
        HStack(spacing: 12) {
            MedicationDeviceImage(visual: visual)
                .frame(width: 72, height: 58)
            VStack(alignment: .leading, spacing: 6) {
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
