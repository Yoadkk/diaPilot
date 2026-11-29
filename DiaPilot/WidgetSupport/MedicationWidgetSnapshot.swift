import Foundation

enum MedicationWidgetConstants {
    static let appGroupIdentifier = "group.com.diapilot.app"
    static let widgetKind = "MedicationStatusWidget"
    static let snapshotFilename = "medication-widget-snapshot.json"
    static let snapshotSchemaVersion = 2
}

struct MedicationWidgetSnapshot: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let ownerID: UUID
    let generatedAt: Date
    let validUntil: Date
    let medications: [MedicationWidgetItem]

    init(
        schemaVersion: Int = MedicationWidgetConstants.snapshotSchemaVersion,
        ownerID: UUID,
        generatedAt: Date,
        validUntil: Date,
        medications: [MedicationWidgetItem]
    ) {
        self.schemaVersion = schemaVersion
        self.ownerID = ownerID
        self.generatedAt = generatedAt
        self.validUntil = validUntil
        self.medications = medications
    }

    func isValid(at date: Date) -> Bool {
        schemaVersion == MedicationWidgetConstants.snapshotSchemaVersion
            && generatedAt <= validUntil
            && date < validUntil
            && Set(medications.map(\.medicationID)).count == medications.count
            && medications.allSatisfy(\.hasValidExpirationTimeline)
    }

    func timelineRefreshDates(after date: Date, limit: Int = 8) -> [Date] {
        let medicationDates = medications
            .flatMap(\.expirationTimeline)
            .map(\.effectiveFrom)
            .filter { $0 > date && $0 < validUntil }
        return Array(Set(medicationDates + [validUntil]).sorted().prefix(limit))
    }
}

struct MedicationWidgetItem: Codable, Equatable, Identifiable, Sendable {
    var id: UUID { medicationID }

    let medicationID: UUID
    let displayName: String
    let presentationID: String?
    let assetName: String?
    let fallbackCategory: MedicationWidgetArtworkCategory
    let currentItemFinished: Bool
    let isLoggable: Bool
    let expirationTimeline: [MedicationWidgetExpirationPoint]
    var routine: MedicationWidgetRoutine? = nil

    func expiration(at date: Date) -> MedicationWidgetExpiration {
        expirationTimeline.last(where: { $0.effectiveFrom <= date })?.presentation
            ?? expirationTimeline.first?.presentation
            ?? .unknown
    }

    var primaryDeepLink: DiaPilotDeepLink {
        isLoggable ? .quickLog(medicationID) : .medication(medicationID)
    }

    fileprivate var hasValidExpirationTimeline: Bool {
        !expirationTimeline.isEmpty
            && zip(expirationTimeline, expirationTimeline.dropFirst()).allSatisfy {
                $0.effectiveFrom < $1.effectiveFrom
            }
    }
}

struct MedicationWidgetRoutine: Codable, Equatable, Sendable {
    enum Frequency: String, Codable, Sendable {
        case daily
        case weekly
    }

    let frequency: Frequency
    let minutesOfDay: Int
    let weekday: Int?

    func conciseText(on date: Date, calendar: Calendar = .current) -> String {
        var localizedCalendar = calendar
        localizedCalendar.locale = AppPreferences.localizationLocale
        guard let time = localizedCalendar.date(
            bySettingHour: minutesOfDay / 60,
            minute: minutesOfDay % 60,
            second: 0,
            of: date
        ) else { return "" }
        let timeText = time.formatted(
            .dateTime.hour().minute().locale(AppPreferences.localizationLocale)
        )
        switch frequency {
        case .daily:
            return String(
                localized: "Daily · \(timeText)",
                locale: AppPreferences.localizationLocale
            )
        case .weekly:
            guard let weekday, (1...7).contains(weekday) else { return timeText }
            return "\(localizedCalendar.shortWeekdaySymbols[weekday - 1]) · \(timeText)"
        }
    }
}

struct MedicationWidgetExpirationPoint: Codable, Equatable, Hashable, Sendable {
    let effectiveFrom: Date
    let presentation: MedicationWidgetExpiration
}

struct MedicationWidgetExpiration: Codable, Equatable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable {
        case unknown
        case daysRemaining
        case expiresToday
        case expired
    }

    let kind: Kind
    let daysRemaining: Int?

    static let unknown = Self(kind: .unknown, daysRemaining: nil)
    static let expiresToday = Self(kind: .expiresToday, daysRemaining: nil)
    static let expired = Self(kind: .expired, daysRemaining: nil)

    static func daysRemaining(_ days: Int) -> Self {
        Self(kind: .daysRemaining, daysRemaining: max(days, 1))
    }

    var fullText: String {
        switch kind {
        case .unknown:
            String(localized: "Expiration unknown", locale: AppPreferences.localizationLocale)
        case .daysRemaining:
            if let daysRemaining {
                String(
                    localized: "\(daysRemaining) days left",
                    locale: AppPreferences.localizationLocale
                )
            } else {
                String(localized: "Expiration unknown", locale: AppPreferences.localizationLocale)
            }
        case .expiresToday:
            String(localized: "Expires today", locale: AppPreferences.localizationLocale)
        case .expired:
            String(localized: "Expired", locale: AppPreferences.localizationLocale)
        }
    }

    var conciseText: String {
        switch kind {
        case .unknown: String(localized: "Unknown", locale: AppPreferences.localizationLocale)
        case .daysRemaining:
            daysRemaining.map {
                String(localized: "\($0) days", locale: AppPreferences.localizationLocale)
            } ?? String(localized: "Unknown", locale: AppPreferences.localizationLocale)
        case .expiresToday: String(localized: "Today", locale: AppPreferences.localizationLocale)
        case .expired: String(localized: "Expired", locale: AppPreferences.localizationLocale)
        }
    }
}

enum MedicationWidgetArtworkCategory: String, Codable, Equatable, Sendable {
    case pen
    case injectable
    case inhaled
    case infusion
    case pump
    case oral
    case medication
}
