import Foundation
import Observation

@MainActor
@Observable
final class AddMedicationFormModel {
    var query = ""
    var selectedProduct: CatalogMedicationPresentation?
    var deliveryMethod: DeliveryMethod = .other
    var usageType: MedicationUsageType = .scheduled
    var amountText = "1"
    var startDate = Date.now
    var hasPrintedExpiration = false
    var printedExpirationDate = Calendar.current.date(byAdding: .year, value: 1, to: .now) ?? .now
    var afterOpeningDaysText = ""
    var initialQuantityText = ""
    var reminderEnabled = false
    var scheduleFrequency: ScheduleFrequency = .daily
    var scheduleWeekday = Calendar.current.component(.weekday, from: .now)
    var scheduleTime = Calendar.current.date(from: DateComponents(hour: 8)) ?? .now
    var alarmEnabled = false
    var alarmFrequency: ScheduleFrequency = .daily
    var alarmWeekday = Calendar.current.component(.weekday, from: .now)
    var alarmTime = Calendar.current.date(from: DateComponents(hour: 8)) ?? .now
    var isSaving = false
    var errorMessage: String?
    var alarmPermissionMessage: String?
    var notes = ""

    func select(_ product: CatalogMedicationPresentation) {
        selectedProduct = product
        deliveryMethod = product.availableDeliveryMethods.first ?? .other
        usageType = .scheduled
        reminderEnabled = false
        alarmEnabled = false
        errorMessage = nil
        alarmPermissionMessage = nil
    }

    func returnToSearch() {
        selectedProduct = nil
        errorMessage = nil
    }

    func makeInput(calendar: Calendar = .current) throws -> AddMedicationInput {
        guard let product = selectedProduct else {
            throw MedicationActionError.invalidAmount
        }
        guard let amount = Self.number(from: amountText), amount > 0 else {
            throw MedicationActionError.invalidAmount
        }

        let lifetime: Int?
        if afterOpeningDaysText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lifetime = nil
        } else if let days = Int(afterOpeningDaysText.trimmingCharacters(in: .whitespacesAndNewlines)), days >= 0 {
            lifetime = days
        } else {
            throw MedicationActionError.invalidLifetime
        }

        let quantity: Double?
        if initialQuantityText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            quantity = nil
        } else if let parsed = Self.number(from: initialQuantityText), parsed > 0 {
            quantity = parsed
        } else {
            throw MedicationActionError.invalidQuantity
        }

        let schedule: MedicationSchedule?
        if usageType == .scheduled {
            let components = calendar.dateComponents([.hour, .minute], from: scheduleTime)
            let minutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)
            schedule = MedicationSchedule(
                frequency: scheduleFrequency,
                minutesOfDay: [minutes],
                weekday: scheduleFrequency == .weekly ? scheduleWeekday : nil
            )
        } else {
            schedule = nil
        }

        let alarm: MedicationAlarm?
        if alarmEnabled && usageType != .asNeeded {
            let components = calendar.dateComponents([.hour, .minute], from: alarmTime)
            let minutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)
            alarm = MedicationAlarm(
                isEnabled: true,
                schedule: MedicationSchedule(
                    frequency: alarmFrequency,
                    minutesOfDay: [minutes],
                    weekday: alarmFrequency == .weekly ? alarmWeekday : nil
                )
            )
        } else {
            alarm = nil
        }

        return AddMedicationInput(
            product: product,
            deliveryMethod: deliveryMethod,
            defaultAmount: amount,
            usageType: usageType,
            openedAt: startDate,
            printedExpirationDate: deliveryMethod.supportsPhysicalInstances && hasPrintedExpiration ? printedExpirationDate : nil,
            afterOpeningLifetimeDays: deliveryMethod.supportsPhysicalInstances ? lifetime : nil,
            initialQuantity: deliveryMethod.supportsPhysicalInstances ? quantity : nil,
            schedule: schedule,
            reminderEnabled: reminderEnabled && schedule != nil,
            alarm: alarm,
            notes: notes
        )
    }

    private static func number(from value: String) -> Double? {
        Double(
            value
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: ",", with: ".")
        )
    }
}
