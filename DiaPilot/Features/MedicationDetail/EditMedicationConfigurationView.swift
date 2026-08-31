import Observation
import SwiftUI

@MainActor
@Observable
private final class EditMedicationConfigurationModel {
    var amountText: String
    var usageType: MedicationUsageType
    var tracksSchedule: Bool
    var frequency: ScheduleFrequency
    var weekday: Int
    var scheduleTime: Date
    var lifetimeText: String
    var hasPrintedExpiration: Bool
    var printedExpiration: Date
    var notes: String
    var isSaving = false
    var errorMessage: String?

    init(item: MedicationOverview, calendar: Calendar = .current) {
        amountText = item.medication.defaultDose.formatted(.number.precision(.fractionLength(0...2)))
        usageType = item.medication.usageType
        tracksSchedule = item.medication.schedule != nil
        frequency = item.medication.schedule?.frequency ?? .daily
        weekday = item.medication.schedule?.weekday ?? calendar.component(.weekday, from: .now)
        let minutes = item.medication.schedule?.minutesOfDay.first ?? 8 * 60
        scheduleTime = calendar.date(from: DateComponents(hour: minutes / 60, minute: minutes % 60)) ?? .now
        lifetimeText = item.currentInstance?.afterOpeningLifetimeDays.map(String.init) ?? ""
        hasPrintedExpiration = item.currentInstance?.printedExpirationDate != nil
        printedExpiration = item.currentInstance?.printedExpirationDate
            ?? calendar.date(byAdding: .year, value: 1, to: .now)
            ?? .now
        notes = item.medication.notes ?? ""
    }

    func input(calendar: Calendar = .current) throws -> MedicationConfigurationInput {
        guard let amount = Double(amountText.replacingOccurrences(of: ",", with: ".")), amount > 0 else {
            throw MedicationActionError.invalidAmount
        }
        let lifetime: Int?
        if lifetimeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lifetime = nil
        } else if let days = Int(lifetimeText), days >= 0 {
            lifetime = days
        } else {
            throw MedicationActionError.invalidLifetime
        }
        let schedule: MedicationSchedule?
        if tracksSchedule && usageType != .asNeeded {
            let components = calendar.dateComponents([.hour, .minute], from: scheduleTime)
            let minutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)
            schedule = MedicationSchedule(
                frequency: frequency,
                minutesOfDay: [minutes],
                weekday: frequency == .weekly ? weekday : nil
            )
        } else {
            schedule = nil
        }
        return MedicationConfigurationInput(
            defaultAmount: amount,
            usageType: schedule == nil ? usageType : .scheduled,
            schedule: schedule,
            printedExpirationDate: hasPrintedExpiration ? printedExpiration : nil,
            afterOpeningLifetimeDays: lifetime,
            notes: notes
        )
    }
}

struct EditMedicationConfigurationView: View {
    @Environment(\.dismiss) private var dismiss
    let medicationID: UUID
    let store: MedicationStore
    @State private var model: EditMedicationConfigurationModel

    init(item: MedicationOverview, store: MedicationStore) {
        medicationID = item.id
        self.store = store
        _model = State(initialValue: EditMedicationConfigurationModel(item: item))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Usual Log Amount") {
                    HStack {
                        TextField("Amount", text: $model.amountText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .accessibilityIdentifier("edit-default-amount")
                        Text(store.medication(id: medicationID)?.medication.doseUnit.displayName ?? "")
                            .foregroundStyle(.secondary)
                    }
                }
                Section("Tracking Pattern") {
                    Picker("Pattern", selection: $model.usageType) {
                        Text("Flexible").tag(MedicationUsageType.other)
                        Text("Planned").tag(MedicationUsageType.scheduled)
                        Text("As needed").tag(MedicationUsageType.asNeeded)
                    }
                    if model.usageType != .asNeeded {
                        Toggle("Regular time", isOn: $model.tracksSchedule)
                    }
                    if model.tracksSchedule && model.usageType != .asNeeded {
                        Picker("Repeats", selection: $model.frequency) {
                            Text("Daily").tag(ScheduleFrequency.daily)
                            Text("Weekly").tag(ScheduleFrequency.weekly)
                        }
                        if model.frequency == .weekly {
                            Picker("Day", selection: $model.weekday) {
                                ForEach(Self.weekdays) { Text($0.name).tag($0.id) }
                            }
                        }
                        DatePicker("Time", selection: $model.scheduleTime, displayedComponents: .hourAndMinute)
                    }
                }
                if store.medication(id: medicationID)?.currentInstance?.lifecycleState == .active {
                    Section("Current Device or Package") {
                        TextField("In-use lifetime in days (optional)", text: $model.lifetimeText)
                            .keyboardType(.numberPad)
                            .accessibilityIdentifier("edit-lifetime-days")
                        Toggle("Printed expiration", isOn: $model.hasPrintedExpiration)
                        if model.hasPrintedExpiration {
                            DatePicker("Date", selection: $model.printedExpiration, displayedComponents: .date)
                        }
                    }
                }
                Section("Notes") {
                    TextField("Optional notes", text: $model.notes, axis: .vertical)
                        .lineLimit(2...5)
                }
                Section {
                    Text("Product and presentation are fixed for historical accuracy. To use a different presentation, add it as a new medication.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Edit Configuration")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .fontWeight(.semibold)
                        .disabled(model.isSaving)
                        .accessibilityIdentifier("edit-save")
                }
            }
            .disabled(model.isSaving)
            .overlay { if model.isSaving { ProgressView("Saving changes") } }
        }
        .tint(DiaPilotStyle.teal)
        .alert("Changes weren’t saved", isPresented: errorIsPresented) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "Please review the configuration.")
        }
        .onChange(of: model.usageType) {
            if model.usageType == .asNeeded { model.tracksSchedule = false }
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )
    }

    private func save() async {
        model.isSaving = true
        defer { model.isSaving = false }
        do {
            try await store.updateConfiguration(medicationID: medicationID, input: model.input())
            dismiss()
        } catch {
            model.errorMessage = (error as? LocalizedError)?.errorDescription ?? "The configuration could not be saved."
        }
    }

    private struct Weekday: Identifiable {
        let id: Int
        let name: String
    }

    private static let weekdays = Calendar.current.weekdaySymbols.enumerated().map {
        Weekday(id: $0.offset + 1, name: $0.element)
    }
}
