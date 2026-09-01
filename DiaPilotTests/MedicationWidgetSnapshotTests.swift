import XCTest
@testable import DiaPilot

final class MedicationWidgetSnapshotTests: XCTestCase {
    private let ownerID = UUID(uuidString: "A11CE000-0000-0000-0000-000000000001")!
    private let otherOwnerID = UUID(uuidString: "B00B0000-0000-0000-0000-000000000002")!
    private let generatedAt = Date(timeIntervalSince1970: 1_788_336_000)

    func testSnapshotFiltersOwnerAndUsesDeterministicRelevanceOrdering() throws {
        let resolver = try MedicationCatalog.bundled().visualResolver
        let soonDate = generatedAt.addingTimeInterval(2 * 24 * 60 * 60)
        let laterDate = generatedAt.addingTimeInterval(8 * 24 * 60 * 60)
        let finished = makeOverview(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000004")!,
            ownerID: ownerID,
            name: "Zulu",
            expirationDate: laterDate,
            instanceState: .finished
        )
        let alphabeticalFirst = makeOverview(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000002")!,
            ownerID: ownerID,
            name: "Alpha",
            expirationDate: soonDate
        )
        let alphabeticalSecond = makeOverview(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000003")!,
            ownerID: ownerID,
            name: "Beta",
            expirationDate: soonDate
        )
        let unknown = makeOverview(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000005")!,
            ownerID: ownerID,
            name: "Unknown",
            expirationDate: nil
        )
        let anotherUsersMedication = makeOverview(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000006")!,
            ownerID: otherOwnerID,
            name: "Private",
            expirationDate: generatedAt
        )

        let snapshot = MedicationWidgetSnapshotBuilder.makeSnapshot(
            ownerID: ownerID,
            medications: [unknown, alphabeticalSecond, anotherUsersMedication, finished, alphabeticalFirst],
            visualResolver: resolver,
            generatedAt: generatedAt,
            calendar: utcCalendar
        )

        XCTAssertEqual(snapshot.ownerID, ownerID)
        XCTAssertEqual(snapshot.medications.map(\.displayName), ["Zulu", "Alpha", "Beta", "Unknown"])
        XCTAssertFalse(snapshot.medications.contains { $0.displayName == "Private" })
        XCTAssertFalse(snapshot.medications[0].isLoggable)
    }

    func testExpirationTimelineUsesExistingDomainPolicyForNaturalDayTransitions() throws {
        let resolver = try MedicationCatalog.bundled().visualResolver
        let openedAt = date(year: 2026, month: 9, day: 1, hour: 8)
        let snapshotDate = date(year: 2026, month: 9, day: 2, hour: 12)
        let overview = makeOverview(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000007")!,
            ownerID: ownerID,
            name: "Tresiba",
            expirationDate: nil,
            openedAt: openedAt,
            afterOpeningLifetimeDays: 2,
            presentationID: "MED-0023::tresiba_u100_flextouch"
        )

        let snapshot = MedicationWidgetSnapshotBuilder.makeSnapshot(
            ownerID: ownerID,
            medications: [overview],
            visualResolver: resolver,
            generatedAt: snapshotDate,
            calendar: utcCalendar
        )
        let item = try XCTUnwrap(snapshot.medications.first)

        XCTAssertEqual(item.expiration(at: snapshotDate), .daysRemaining(1))
        XCTAssertEqual(item.expiration(at: date(year: 2026, month: 9, day: 3)), .expiresToday)
        XCTAssertEqual(item.expiration(at: date(year: 2026, month: 9, day: 4)), .expired)
    }

    func testApprovedPresentationIdentityExportsAssetAndUnknownIdentityUsesSafeFallback() throws {
        let resolver = try MedicationCatalog.bundled().visualResolver
        let approved = makeOverview(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000008")!,
            ownerID: ownerID,
            name: "NovoRapid",
            expirationDate: nil,
            presentationID: "MED-0095::novorapid_flexpen"
        )
        let missing = makeOverview(
            id: UUID(uuidString: "10000000-0000-0000-0000-000000000009")!,
            ownerID: ownerID,
            name: "Unknown tablet",
            expirationDate: nil,
            presentationID: "not-a-real-presentation",
            deliveryMethod: .oral
        )

        let snapshot = MedicationWidgetSnapshotBuilder.makeSnapshot(
            ownerID: ownerID,
            medications: [approved, missing],
            visualResolver: resolver,
            generatedAt: generatedAt,
            calendar: utcCalendar
        )
        let itemsByName = Dictionary(uniqueKeysWithValues: snapshot.medications.map { ($0.displayName, $0) })

        XCTAssertEqual(itemsByName["NovoRapid"]?.assetName, "novorapid_flexpen")
        XCTAssertEqual(itemsByName["NovoRapid"]?.presentationID, "MED-0095::novorapid_flexpen")
        XCTAssertNil(itemsByName["Unknown tablet"]?.assetName)
        XCTAssertEqual(itemsByName["Unknown tablet"]?.fallbackCategory, .oral)
    }

    func testDeepLinksRoundTripAndRejectAuthenticationCallbacks() {
        let medicationID = UUID(uuidString: "10000000-0000-0000-0000-000000000010")!
        let links: [DiaPilotDeepLink] = [
            .home,
            .medication(medicationID),
            .quickLog(medicationID),
            .addMedication
        ]

        for link in links {
            XCTAssertEqual(DiaPilotDeepLink(url: link.url), link)
        }
        XCTAssertNil(DiaPilotDeepLink(url: URL(string: "diapilot://login-callback?code=secret")!))
        XCTAssertNil(DiaPilotDeepLink(url: URL(string: "https://example.com/medication/\(medicationID)")!))
    }

    func testSnapshotStorageRoundTripsClearsAndFailsSafelyForCorruption() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("DiaPilotWidgetTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = MedicationWidgetSnapshotStore(directoryURL: directory)
        let snapshot = MedicationWidgetSnapshot(
            ownerID: ownerID,
            generatedAt: generatedAt,
            validUntil: generatedAt.addingTimeInterval(7 * 24 * 60 * 60),
            medications: []
        )

        try store.write(snapshot)
        XCTAssertEqual(store.read(), snapshot)
        store.clear()
        XCTAssertNil(store.read())

        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("not-json".utf8).write(
            to: directory.appendingPathComponent(MedicationWidgetConstants.snapshotFilename)
        )
        XCTAssertNil(store.read())
    }

    func testExpiredSnapshotFailsClosed() {
        let snapshot = MedicationWidgetSnapshot(
            ownerID: ownerID,
            generatedAt: generatedAt,
            validUntil: generatedAt.addingTimeInterval(60),
            medications: []
        )

        XCTAssertTrue(snapshot.isValid(at: generatedAt))
        XCTAssertFalse(snapshot.isValid(at: generatedAt.addingTimeInterval(60)))
    }

    func testSnapshotExportsMinimalRoutineAndSupportsThreeMedicationRows() throws {
        let resolver = try MedicationCatalog.bundled().visualResolver
        let schedule = MedicationSchedule(
            frequency: .weekly,
            minutesOfDay: [20 * 60],
            weekday: 5
        )
        let medications = (1...4).map { index in
            makeOverview(
                id: UUID(),
                ownerID: ownerID,
                name: "Medication \(index)",
                expirationDate: nil,
                deliveryMethod: .oral,
                schedule: index == 1 ? schedule : nil
            )
        }

        let snapshot = MedicationWidgetSnapshotBuilder.makeSnapshot(
            ownerID: ownerID,
            medications: medications,
            visualResolver: resolver,
            generatedAt: generatedAt,
            calendar: utcCalendar
        )

        XCTAssertEqual(snapshot.medications.count, 4)
        let routine = try XCTUnwrap(snapshot.medications.first { $0.displayName == "Medication 1" }?.routine)
        XCTAssertEqual(routine.frequency, .weekly)
        XCTAssertEqual(routine.weekday, 5)
        XCTAssertEqual(routine.minutesOfDay, 20 * 60)
        XCTAssertEqual(Array(snapshot.medications.prefix(3)).count, 3)
    }

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(
        year: Int,
        month: Int,
        day: Int,
        hour: Int = 0
    ) -> Date {
        utcCalendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func makeOverview(
        id: UUID,
        ownerID: UUID,
        name: String,
        expirationDate: Date?,
        instanceState: PenLifecycleState = .active,
        openedAt: Date? = nil,
        afterOpeningLifetimeDays: Int? = nil,
        presentationID: String? = nil,
        deliveryMethod: DeliveryMethod = .pen,
        schedule: MedicationSchedule? = nil
    ) -> MedicationOverview {
        let start = openedAt ?? generatedAt.addingTimeInterval(-24 * 60 * 60)
        let medication = Medication(
            id: id,
            ownerID: ownerID,
            name: name,
            usageType: schedule == nil ? .asNeeded : .scheduled,
            deliveryMethod: deliveryMethod,
            defaultDose: 1,
            doseUnit: deliveryMethod == .oral ? .tablets : .units,
            schedule: schedule,
            startedAt: start,
            createdAt: start,
            updatedAt: generatedAt,
            presentationID: presentationID
        )
        let instance: Pen? = deliveryMethod.supportsPhysicalInstances ? Pen(
            id: UUID(),
            ownerID: ownerID,
            medicationID: id,
            medicationName: name,
            openedAt: start,
            printedExpirationDate: expirationDate,
            afterOpeningLifetimeDays: afterOpeningLifetimeDays,
            defaultDose: 1,
            doseUnit: .units,
            schedule: schedule,
            usageType: schedule == nil ? .asNeeded : .scheduled,
            lifecycleState: instanceState,
            endedAt: instanceState == .finished ? generatedAt : nil,
            archivedAt: nil,
            createdAt: start,
            updatedAt: generatedAt,
            presentationID: presentationID,
            deliveryMethod: deliveryMethod
        ) : nil
        return MedicationOverview(
            medication: medication,
            currentInstance: instance,
            expirationPresentation: instance.map {
                ExpirationPolicy.presentation(for: $0, on: generatedAt, calendar: utcCalendar)
            } ?? .noKnownExpiration,
            effectiveExpirationDate: instance.flatMap {
                ExpirationPolicy.effectiveExpiration(for: $0, calendar: utcCalendar)
            },
            expirationProgress: nil,
            completion: .notConfigured,
            logs: []
        )
    }
}
