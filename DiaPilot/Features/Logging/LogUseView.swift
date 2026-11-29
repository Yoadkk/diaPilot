import SwiftUI

/// Records one dose. The medication, unit, amount, and time are always visible, the usual
/// amount is pre-filled (never recommended), and nothing is saved until the user taps Save.
struct LogUseView: View {
    @Environment(\.dismiss) private var dismiss
    let medicationID: UUID
    let store: MedicationStore
    @State private var amountText: String
    @State private var timestamp: Date
    @State private var notes = ""
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var amountIsFocused: Bool

    init(medicationID: UUID, store: MedicationStore, initialTimestamp: Date? = nil) {
        self.medicationID = medicationID
        self.store = store
        let amount = store.medication(id: medicationID)?.medication.defaultDose ?? 1
        _amountText = State(initialValue: amount.formatted(.number.precision(.fractionLength(0...2))))
        _timestamp = State(initialValue: min(initialTimestamp ?? .now, .now))
    }

    var body: some View {
        NavigationStack {
            Form {
                if let item = store.medication(id: medicationID) {
                    Section {
                        HStack(spacing: DPSpacing.m) {
                            MedicationDeviceImage(visual: store.visual(for: item.medication))
                                .frame(width: 76, height: 58)
                            VStack(alignment: .leading, spacing: DPSpacing.xxs) {
                                Text(item.medication.name)
                                    .font(DPFont.cardTitle)
                                    .foregroundStyle(DPColor.textPrimary)
                                    .lineLimit(3)
                                Text(item.medication.presentationName ?? item.medication.deliveryMethod.displayName)
                                    .font(DPFont.caption)
                                    .foregroundStyle(DPColor.textSecondary)
                                if let remaining = item.currentInstance?.remainingQuantity {
                                    Text("Remaining: \(remaining.formatted(.number.precision(.fractionLength(0...2)))) \(item.medication.doseUnit.displayName)")
                                        .font(DPFont.micro)
                                        .foregroundStyle(DPColor.textSecondary)
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }

                    Section {
                        HStack(alignment: .firstTextBaseline, spacing: DPSpacing.s) {
                            Text("Amount")
                                .foregroundStyle(DPColor.textSecondary)
                            Spacer(minLength: DPSpacing.s)
                            TextField("Amount", text: $amountText)
                                .keyboardType(.decimalPad)
                                .focused($amountIsFocused)
                                .font(DPFont.doseValue)
                                .multilineTextAlignment(.trailing)
                                .accessibilityIdentifier("log-amount")
                            Text(item.medication.doseUnit.displayName)
                                .font(DPFont.bodyEmphasis)
                                .foregroundStyle(DPColor.textSecondary)
                        }
                        DatePicker("When", selection: $timestamp, in: ...Date.now)
                        if !Calendar.autoupdatingCurrent.isDate(timestamp, equalTo: .now, toGranularity: .minute) {
                            Button("Use Current Time", systemImage: "clock.arrow.circlepath") {
                                timestamp = .now
                            }
                            .font(DPFont.caption)
                        }
                        TextField("Notes (optional)", text: $notes, axis: .vertical)
                            .lineLimit(2...4)
                    } header: {
                        Text("What you used")
                    } footer: {
                        Text("The amount starts at your usual amount. Record what you actually used — diaPilot does not recommend doses.")
                    }
                } else {
                    ContentUnavailableView("Medication unavailable", systemImage: "exclamationmark.triangle")
                }
            }
            .scrollContentBackground(.hidden)
            .background(DPColor.background)
            .navigationTitle("Log Dose")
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
            .safeAreaInset(edge: .bottom) {
                if store.medication(id: medicationID) != nil {
                    Button { Task { await save() } } label: {
                        Text(saveSummary)
                    }
                    .buttonStyle(.dpPrimary)
                    .disabled(isSaving)
                    .padding(.horizontal, DPSpacing.screen)
                    .padding(.vertical, DPSpacing.s)
                    .background(DPColor.background)
                    .accessibilityIdentifier("log-save-primary")
                }
            }
            .disabled(isSaving)
            .overlay { if isSaving { ProgressView("Saving log") } }
        }
        .tint(DPColor.primary)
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

    /// "Save 12 units at 08:05": the confirmation button repeats what will be recorded.
    private var saveSummary: String {
        let locale = AppPreferences.localizationLocale
        let unit = store.medication(id: medicationID)?.medication.doseUnit.displayName ?? ""
        let amount = parsedAmount.map { $0.formatted(.number.precision(.fractionLength(0...2)).locale(locale)) } ?? "—"
        let time = timestamp.formatted(.dateTime.hour().minute().locale(locale))
        return String(localized: "Save \(amount) \(unit) at \(time)", locale: locale)
    }

    private var parsedAmount: Double? {
        Double(amountText.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: "."))
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    private func save() async {
        guard !isSaving else { return }
        guard let amount = parsedAmount else {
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
