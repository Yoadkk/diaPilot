import SwiftUI

struct LogUseView: View {
    @Environment(\.dismiss) private var dismiss
    let medicationID: UUID
    let store: MedicationStore
    @State private var amountText: String
    @State private var timestamp = Date.now
    @State private var notes = ""
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var amountIsFocused: Bool

    init(medicationID: UUID, store: MedicationStore) {
        self.medicationID = medicationID
        self.store = store
        let amount = store.medication(id: medicationID)?.medication.defaultDose ?? 1
        _amountText = State(initialValue: amount.formatted(.number.precision(.fractionLength(0...2))))
    }

    var body: some View {
        NavigationStack {
            Form {
                if let item = store.medication(id: medicationID) {
                    Section {
                        MedicationDeviceImage(visual: store.visual(for: item.medication))
                            .frame(height: 96)
                            .frame(maxWidth: .infinity)
                        LabeledContent("Medication", value: item.medication.name)
                        LabeledContent("Unit", value: item.medication.doseUnit.displayName)
                        if let remaining = item.currentInstance?.remainingQuantity {
                            LabeledContent(
                                "Remaining",
                                value: "\(remaining.formatted(.number.precision(.fractionLength(0...2)))) \(item.medication.doseUnit.displayName)"
                            )
                        }
                    }

                    Section {
                        HStack {
                            TextField("Amount", text: $amountText)
                                .keyboardType(.decimalPad)
                                .focused($amountIsFocused)
                                .font(.title2.weight(.semibold))
                                .multilineTextAlignment(.trailing)
                                .accessibilityIdentifier("log-amount")
                            Text(item.medication.doseUnit.displayName)
                                .foregroundStyle(.secondary)
                        }
                        DatePicker("When", selection: $timestamp, in: ...Date.now)
                        TextField("Notes (optional)", text: $notes, axis: .vertical)
                            .lineLimit(2...4)
                    } header: {
                        Text("What you used")
                    } footer: {
                        Text("Record the amount you actually used. diaPilot does not recommend an amount.")
                    }
                } else {
                    ContentUnavailableView("Medication unavailable", systemImage: "exclamationmark.triangle")
                }
            }
            .scrollContentBackground(.hidden)
            .background(DiaPilotStyle.appBackground)
            .navigationTitle("Log Use")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .fontWeight(.semibold)
                        .disabled(isSaving || store.medication(id: medicationID) == nil)
                        .accessibilityIdentifier("log-save")
                }
            }
            .disabled(isSaving)
            .overlay { if isSaving { ProgressView("Saving log") } }
        }
        .tint(DiaPilotStyle.appPrimary)
        .presentationDetents([.medium, .large])
        .alert("Log wasn’t saved", isPresented: errorIsPresented) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(
                errorMessage
                    ?? String(localized: "Please review the amount and try again.", locale: AppPreferences.localizationLocale)
            )
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    private func save() async {
        guard let amount = Double(amountText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")) else {
            errorMessage = MedicationActionError.invalidAmount.errorDescription
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try await store.logUse(
                medicationID: medicationID,
                amount: amount,
                timestamp: timestamp,
                notes: notes
            )
            dismiss()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription
                ?? String(localized: "The log could not be saved.", locale: AppPreferences.localizationLocale)
        }
    }
}
