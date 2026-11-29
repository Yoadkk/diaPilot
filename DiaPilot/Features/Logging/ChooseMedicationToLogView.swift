import SwiftUI

struct ChooseMedicationToLogView: View {
    @Environment(\.dismiss) private var dismiss
    let store: MedicationStore
    @State private var selection: LogSelection?

    private var medications: [MedicationOverview] {
        store.activeMedications.filter { $0.currentInstance?.lifecycleState != .finished }
    }

    var body: some View {
        NavigationStack {
            List(medications) { item in
                Button {
                    selection = LogSelection(id: item.id)
                } label: {
                    HStack(spacing: 12) {
                        MedicationDeviceImage(visual: store.visual(for: item.medication))
                            .frame(width: 72, height: 58)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.medication.name)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text(item.medication.presentationName ?? item.medication.deliveryMethod.displayName)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("quick-log-medication-\(item.id)")
            }
            .navigationTitle("Choose Medication")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .sheet(item: $selection) { selection in
                LogUseView(medicationID: selection.id, store: store)
            }
        }
        .tint(DiaPilotStyle.appPrimary)
    }
}

private struct LogSelection: Identifiable {
    let id: UUID
}
