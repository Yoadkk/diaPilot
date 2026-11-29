import Foundation

struct Medication: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let ownerID: UUID
    var name: String
    var usageType: MedicationUsageType
    var deliveryMethod: DeliveryMethod
    var defaultDose: Double
    var doseUnit: DoseUnit
    var schedule: MedicationSchedule?
    /// The user explicitly opted in to local notifications for this routine.
    /// Existing scheduled medications default to off so an upgrade never enables alerts silently.
    var reminderEnabled: Bool = false
    /// Optional high-priority delivery for a medication reminder. The UI presents this under Notifications.
    var alarm: MedicationAlarm? = nil
    /// User-entered start date. Pens additionally retain their precise opening date on `Pen`.
    var startedAt: Date? = nil
    let createdAt: Date
    var updatedAt: Date
    /// Optional catalog reference. Catalog metadata remains separate from the user's record.
    var catalogID: String? = nil
    /// Stable commercial-presentation identity resolved through the bundled Phase 3 manifest.
    var presentationID: String? = nil
    /// Human-facing presentation snapshot, for example "SoloStar pen".
    var presentationName: String? = nil
    /// Human-facing strength/concentration snapshot, for example "U-100".
    var strength: String? = nil
    /// User-owned organizational notes. Catalog identity never depends on this value.
    var notes: String? = nil
    var lifecycleState: MedicationLifecycleState = .active
    var endedAt: Date? = nil
}

enum MedicationLifecycleState: String, Codable, CaseIterable, Sendable {
    case active
    case finished
    case archived
}

enum MedicationUsageType: String, Codable, CaseIterable, Sendable {
    case scheduled
    case asNeeded
    /// Retained only so stores created before Tracking Mode can be migrated safely.
    case other
}

extension MedicationUsageType {
    static let trackingModeCases: [Self] = [.scheduled, .asNeeded]

    func migratedTrackingMode(hasSchedule: Bool) -> Self {
        guard self == .other else { return self }
        return hasSchedule ? .scheduled : .asNeeded
    }

    var displayName: String {
        switch self {
        case .scheduled: String(localized: "Planned", locale: AppPreferences.localizationLocale)
        case .asNeeded: String(localized: "As Needed", locale: AppPreferences.localizationLocale)
        case .other: String(localized: "As Needed", locale: AppPreferences.localizationLocale)
        }
    }
}

enum DeliveryMethod: String, Codable, CaseIterable, Sendable {
    case pen
    case injection
    case oral
    case inhaled
    /// Classifies medication delivered by a pump. A future Pump remains a separate domain entity.
    case pump
    case other
}

extension DeliveryMethod {
    /// Existing local storage names physical instances `Pen`, but V1 also uses the
    /// same historical snapshot model for injectable packages and inhaled devices.
    var supportsPhysicalInstances: Bool {
        switch self {
        case .pen, .injection, .inhaled: true
        case .oral, .pump, .other: false
        }
    }

    var displayName: String {
        switch self {
        case .pen: String(localized: "Pen", locale: AppPreferences.localizationLocale)
        case .injection: String(localized: "Injection", locale: AppPreferences.localizationLocale)
        case .oral: String(localized: "Oral", locale: AppPreferences.localizationLocale)
        case .inhaled: String(localized: "Inhaled", locale: AppPreferences.localizationLocale)
        case .pump: String(localized: "Pump", locale: AppPreferences.localizationLocale)
        case .other: String(localized: "Other", locale: AppPreferences.localizationLocale)
        }
    }

    var systemImage: String {
        switch self {
        case .pen, .injection: "syringe"
        case .oral: "pills"
        case .inhaled: "lungs"
        case .pump: "waveform.path.ecg.rectangle"
        case .other: "cross.case"
        }
    }
}

struct DoseUnit: RawRepresentable, Codable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    static let units = Self(rawValue: "units")
    static let milligrams = Self(rawValue: "mg")
    static let micrograms = Self(rawValue: "mcg")
    static let milliliters = Self(rawValue: "mL")
    static let tablets = Self(rawValue: "tablets")
    static let doseSteps = Self(rawValue: "dose steps")
    static let inhaledUnits = Self(rawValue: "inhaled units")

    var displayName: String {
        switch self {
        case .units: String(localized: "units", locale: AppPreferences.localizationLocale)
        case .tablets: String(localized: "tablets", locale: AppPreferences.localizationLocale)
        case .doseSteps: String(localized: "dose steps", locale: AppPreferences.localizationLocale)
        case .inhaledUnits: String(localized: "inhaled units", locale: AppPreferences.localizationLocale)
        default: rawValue
        }
    }
}

struct MedicationSchedule: Codable, Equatable, Sendable {
    var frequency: ScheduleFrequency
    /// One or more user-local minutes after midnight (0...1439).
    /// Multiple values represent real twice-daily and other fixed multi-time schedules.
    var minutesOfDay: [Int]
    /// Calendar weekday (1...7) for weekly schedules; nil for daily schedules.
    var weekday: Int?

    var isValid: Bool {
        guard
            !minutesOfDay.isEmpty,
            minutesOfDay.allSatisfy({ (0...1439).contains($0) }),
            Set(minutesOfDay).count == minutesOfDay.count
        else {
            return false
        }

        return switch frequency {
        case .daily: weekday == nil
        case .weekly: weekday.map { (1...7).contains($0) } == true
        }
    }
}

struct MedicationAlarm: Codable, Equatable, Sendable {
    /// Disabled alarms retain their schedule so the user can turn them back on without re-entering it.
    var isEnabled: Bool
    var schedule: MedicationSchedule

    var isValid: Bool { schedule.isValid && schedule.minutesOfDay.count == 1 }
}

extension MedicationSchedule {
    func isExpected(on date: Date, calendar: Calendar = .current) -> Bool {
        switch frequency {
        case .daily:
            true
        case .weekly:
            weekday == calendar.component(.weekday, from: date)
        }
    }
}

enum ScheduleFrequency: String, Codable, CaseIterable, Sendable {
    case daily
    case weekly
}
