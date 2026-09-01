import Foundation

enum MedicationWidgetSnapshotStoreError: Error, Equatable {
    case sharedContainerUnavailable
    case invalidSnapshot
}

struct MedicationWidgetSnapshotStore: Sendable {
    static let shared = MedicationWidgetSnapshotStore(
        appGroupIdentifier: MedicationWidgetConstants.appGroupIdentifier
    )

    private let directoryURL: URL?

    init(appGroupIdentifier: String) {
        directoryURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupIdentifier
        )
    }

    init(directoryURL: URL) {
        self.directoryURL = directoryURL
    }

    func read() -> MedicationWidgetSnapshot? {
        guard let fileURL else { return nil }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let snapshot = try decoder.decode(MedicationWidgetSnapshot.self, from: data)
            guard snapshot.isValid(at: snapshot.generatedAt) else { return nil }
            return snapshot
        } catch {
            return nil
        }
    }

    func write(_ snapshot: MedicationWidgetSnapshot) throws {
        guard snapshot.isValid(at: snapshot.generatedAt) else {
            throw MedicationWidgetSnapshotStoreError.invalidSnapshot
        }
        guard let directoryURL, let fileURL else {
            throw MedicationWidgetSnapshotStoreError.sharedContainerUnavailable
        }

        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(snapshot).write(to: fileURL, options: [.atomic])
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: fileURL.path
        )
    }

    func clear() {
        guard let fileURL else { return }
        try? FileManager.default.removeItem(at: fileURL)
    }

    private var fileURL: URL? {
        directoryURL?.appendingPathComponent(
            MedicationWidgetConstants.snapshotFilename,
            isDirectory: false
        )
    }
}
