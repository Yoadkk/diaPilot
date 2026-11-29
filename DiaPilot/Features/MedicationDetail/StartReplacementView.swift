import SwiftUI

struct StartReplacementView: View {
    @Environment(\.dismiss) private var dismiss
    let medicationID: UUID
    let store: MedicationStore
    @State private var openedAt = Date.now
    @State private var lifetimeText: String
    @State private var hasPrintedExpiration = false
    @State private var printedExpiration = Calendar.current.date(byAdding: .year, value: 1, to: .now) ?? .now
    @State private var quantityText: String
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(item: MedicationOverview, store: MedicationStore) {
        medicationID = item.id
        self.store = store
        _lifetimeText = State(initialValue: item.currentInstance?.afterOpeningLifetimeDays.map(String.init) ?? "")
        _quantityText = State(initialValue: item.currentInstance?.initialQuantity.map {
            $0.formatted(.number.precision(.fractionLength(0...2)))
        } ?? "")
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
                        LabeledContent("Presentation", value: item.medication.presentationName ?? item.medication.deliveryMethod.displayName)
                    }
                    Section("New Device or Package") {
                        DatePicker("Opened or started", selection: $openedAt, in: ...Date.now, displayedComponents: .date)
                            .accessibilityIdentifier("replacement-opened-date")
                        TextField("In-use lifetime in days (optional)", text: $lifetimeText)
                            .keyboardType(.numberPad)
                            .accessibilityIdentifier("replacement-lifetime-days")
                        Toggle("Add printed expiration", isOn: $hasPrintedExpiration)
                        if hasPrintedExpiration {
                            DatePicker("Printed expiration", selection: $printedExpiration, displayedComponents: .date)
                        }
                        HStack {
                            TextField("Starting quantity (optional)", text: $quantityText)
                                .keyboardType(.decimalPad)
                                .accessibilityIdentifier("replacement-quantity")
                            Text(item.medication.doseUnit.displayName)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Section {
                        Text("Usual amount, schedule, and exact presentation are reused. Dates and tracked quantity belong only to this new physical item.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Start Another")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") { Task { await start() } }
                        .fontWeight(.semibold)
                        .disabled(isSaving)
                        .accessibilityIdentifier("replacement-start")
                }
            }
            .disabled(isSaving)
            .overlay { if isSaving { ProgressView("Starting replacement") } }
        }
        .tint(DiaPilotStyle.appPrimary)
        .alert("Replacement wasn’t started", isPresented: errorIsPresented) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(
                errorMessage
                    ?? String(localized: "Please review the new item details.", locale: AppPreferences.localizationLocale)
            )
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
    }

    private func start() async {
        let lifetime: Int?
        if lifetimeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lifetime = nil
        } else if let days = Int(lifetimeText.trimmingCharacters(in: .whitespacesAndNewlines)), days >= 0 {
            lifetime = days
        } else {
            errorMessage = MedicationActionError.invalidLifetime.errorDescription
            return
        }
        let quantity: Double?
        if quantityText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            quantity = nil
        } else if let value = Double(quantityText.replacingOccurrences(of: ",", with: ".")), value > 0 {
            quantity = value
        } else {
            errorMessage = MedicationActionError.invalidQuantity.errorDescription
            return
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try await store.startReplacement(
                medicationID: medicationID,
                input: StartReplacementInput(
                    openedAt: openedAt,
                    printedExpirationDate: hasPrintedExpiration ? printedExpiration : nil,
                    afterOpeningLifetimeDays: lifetime,
                    initialQuantity: quantity
                )
            )
            dismiss()
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription
                ?? String(localized: "The replacement could not be started.", locale: AppPreferences.localizationLocale)
        }
    }
}
