import SwiftUI
import UIKit
import XCTest
@testable import DiaPilot

final class ReleasePreferencesTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUpWithError() throws {
        suiteName = "DiaPilot.ReleasePreferencesTests.\(UUID().uuidString)"
        defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    override func tearDownWithError() throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
    }

    func testTrackingModeExposesOnlyPlannedAndAsNeeded() {
        XCTAssertEqual(MedicationUsageType.trackingModeCases, [.scheduled, .asNeeded])
        XCTAssertEqual(MedicationUsageType.other.migratedTrackingMode(hasSchedule: true), .scheduled)
        XCTAssertEqual(MedicationUsageType.other.migratedTrackingMode(hasSchedule: false), .asNeeded)
    }

    func testReminderSoundPersistsAndChangesFallbackSchedulingFingerprint() {
        defaults.set(ReminderSound.gentle.rawValue, forKey: AppPreferences.reminderSoundKey)
        XCTAssertEqual(ReminderSound.load(from: defaults), .gentle)

        let request = MedicationAlarmRequest(
            id: UUID(),
            ownerID: UUID(),
            medicationID: UUID(),
            medicationName: "Tresiba",
            schedule: MedicationSchedule(frequency: .daily, minutesOfDay: [20 * 60], weekday: nil)
        )
        XCTAssertNotEqual(
            request.fallbackFingerprint(sound: .gentle),
            request.fallbackFingerprint(sound: .pulse)
        )
    }

    func testAppearanceAndLanguagePreferencesPersistWithSystemDefaults() {
        XCTAssertEqual(AppAppearance.load(from: defaults), .system)
        XCTAssertEqual(AppLanguage.load(from: defaults), .system)

        defaults.set(AppAppearance.dark.rawValue, forKey: AppPreferences.appearanceKey)
        defaults.set(AppLanguage.hebrew.rawValue, forKey: AppPreferences.languageKey)

        XCTAssertEqual(AppAppearance.load(from: defaults), .dark)
        XCTAssertEqual(AppAppearance.load(from: defaults).colorScheme, .dark)
        XCTAssertEqual(AppLanguage.load(from: defaults), .hebrew)
        XCTAssertEqual(AppLanguage.load(from: defaults).layoutDirection, .rightToLeft)
        XCTAssertEqual(AppLanguage.load(from: defaults).locale?.language.languageCode?.identifier, "he")
    }

    func testSettingsTabReplacesProfileWhileProfileRemainsASettingsSection() {
        XCTAssertEqual(AppTab.allCases, [.home, .log, .settings])
    }

    func testEnglishAndHebrewStringCatalogsLoad() throws {
        let appBundle = Bundle(identifier: "com.diapilot.app") ?? .main
        let hebrewResources = try XCTUnwrap(
            appBundle.url(forResource: "he", withExtension: "lproj")
        )
        let hebrewBundle = try XCTUnwrap(Bundle(url: hebrewResources))
        let english = appBundle.localizedString(forKey: "Settings", value: "Settings", table: nil)
        let hebrew = hebrewBundle.localizedString(forKey: "Settings", value: nil, table: nil)

        XCTAssertEqual(english, "Settings")
        XCTAssertEqual(hebrew, "הגדרות")
    }

    func testWidgetLogoAssetSupportsOriginalAndTintedRendering() throws {
        let logo = try XCTUnwrap(UIImage(named: "diaPilot Icon"))
        XCTAssertGreaterThan(logo.size.width, 0)
        XCTAssertGreaterThan(logo.size.height, 0)
        XCTAssertEqual(logo.withRenderingMode(.alwaysOriginal).renderingMode, .alwaysOriginal)
        XCTAssertEqual(logo.withRenderingMode(.alwaysTemplate).renderingMode, .alwaysTemplate)
    }

    func testDoseLogNotesSurviveCloudBatchAndCodableBoundaries() throws {
        let timestamp = Date(timeIntervalSince1970: 1_813_000_000)
        let log = DoseLog(
            id: UUID(),
            ownerID: UUID(),
            medicationID: UUID(),
            medicationName: "NovoRapid",
            penID: nil,
            timestamp: timestamp,
            amount: 12,
            unit: .units,
            notes: "Lunch correction\nBefore a meeting",
            createdAt: timestamp,
            updatedAt: timestamp
        )
        let batch = CloudChangeBatch(
            medications: [],
            pens: [],
            doseLogs: [log],
            cursor: SyncCursor(serverTimestamp: timestamp)
        )

        XCTAssertEqual(batch.doseLogs.first?.notes, log.notes)
        let decoded = try JSONDecoder().decode(DoseLog.self, from: JSONEncoder().encode(log))
        XCTAssertEqual(decoded.notes, log.notes)
    }
}
