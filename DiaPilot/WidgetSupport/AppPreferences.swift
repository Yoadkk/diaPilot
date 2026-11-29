import Foundation
import SwiftUI

enum AppPreferences {
    static let appGroupIdentifier = MedicationWidgetConstants.appGroupIdentifier
    static let appearanceKey = "diaPilot.appearance"
    static let languageKey = "diaPilot.language"
    static let reminderSoundKey = "diaPilot.reminderSound"
    static let glucoseUnitKey = "diaPilot.glucoseUnit"

    static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: appGroupIdentifier) ?? .standard
    }

    static var language: AppLanguage {
        AppLanguage(rawValue: sharedDefaults.string(forKey: languageKey) ?? "") ?? .system
    }

    static var localizationLocale: Locale {
        language.locale ?? .autoupdatingCurrent
    }
}

enum AppAppearance: String, CaseIterable, Identifiable, Sendable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    static func load(from defaults: UserDefaults = AppPreferences.sharedDefaults) -> Self {
        Self(rawValue: defaults.string(forKey: AppPreferences.appearanceKey) ?? "") ?? .system
    }
}

enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case english
    case hebrew

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .system: "System"
        case .english: "English"
        case .hebrew: "עברית"
        }
    }

    var locale: Locale? {
        switch self {
        case .system: nil
        case .english: Locale(identifier: "en")
        case .hebrew: Locale(identifier: "he")
        }
    }

    var layoutDirection: LayoutDirection? {
        switch self {
        case .system: nil
        case .english: .leftToRight
        case .hebrew: .rightToLeft
        }
    }

    static func load(from defaults: UserDefaults = AppPreferences.sharedDefaults) -> Self {
        Self(rawValue: defaults.string(forKey: AppPreferences.languageKey) ?? "") ?? .system
    }
}

enum ReminderSound: String, CaseIterable, Identifiable, Sendable {
    case `default`
    case gentle
    case pulse

    var id: String { rawValue }

    var title: LocalizedStringResource {
        switch self {
        case .default: "Default"
        case .gentle: "diaPilot Gentle"
        case .pulse: "diaPilot Pulse"
        }
    }

    var bundledFilename: String? {
        switch self {
        case .default: nil
        case .gentle: "DiaPilotGentle.caf"
        case .pulse: "DiaPilotPulse.caf"
        }
    }

    static func load(from defaults: UserDefaults = AppPreferences.sharedDefaults) -> Self {
        Self(rawValue: defaults.string(forKey: AppPreferences.reminderSoundKey) ?? "") ?? .default
    }
}

/// Display preference for glucose values. diaPilot does not record glucose yet; the
/// preference is kept so analytics and future readings use the user's unit.
enum GlucoseUnit: String, CaseIterable, Identifiable, Sendable {
    case milligramsPerDeciliter
    case millimolesPerLiter

    static let `default` = GlucoseUnit.milligramsPerDeciliter

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .milligramsPerDeciliter: "mg/dL"
        case .millimolesPerLiter: "mmol/L"
        }
    }
}
