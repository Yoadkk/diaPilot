import SwiftUI
import WidgetKit

extension MedicationWidgetSnapshot {
    static var previewSingle: MedicationWidgetSnapshot {
        previewSnapshot(items: [
            previewItem(
                id: UUID(uuidString: "10000000-0000-0000-0000-000000000001")!,
                name: "Tresiba",
                assetName: "tresiba_u100_flextouch",
                expiration: .daysRemaining(14)
            )
        ])
    }

    static var previewSeveral: MedicationWidgetSnapshot {
        previewSnapshot(items: [
            previewItem(
                id: UUID(uuidString: "10000000-0000-0000-0000-000000000001")!,
                name: "Tresiba",
                assetName: "tresiba_u100_flextouch",
                expiration: .daysRemaining(14)
            ),
            previewItem(
                id: UUID(uuidString: "10000000-0000-0000-0000-000000000002")!,
                name: "NovoRapid",
                assetName: "novorapid_flexpen",
                expiration: .daysRemaining(8)
            ),
            previewItem(
                id: UUID(uuidString: "10000000-0000-0000-0000-000000000003")!,
                name: "Ozempic",
                assetName: "ozempic_1mg_pen",
                expiration: .expiresToday
            )
        ])
    }

    static var previewExpired: MedicationWidgetSnapshot {
        previewSnapshot(items: [
            previewItem(
                id: UUID(uuidString: "10000000-0000-0000-0000-000000000004")!,
                name: "Medication",
                assetName: nil,
                expiration: .expired,
                fallbackCategory: .injectable
            )
        ])
    }

    static var previewUnknown: MedicationWidgetSnapshot {
        previewSnapshot(items: [
            previewItem(
                id: UUID(uuidString: "10000000-0000-0000-0000-000000000005")!,
                name: "Daily tablet",
                assetName: nil,
                expiration: .unknown,
                fallbackCategory: .oral
            )
        ])
    }

    static var previewEmpty: MedicationWidgetSnapshot {
        previewSnapshot(items: [])
    }

    private static func previewSnapshot(items: [MedicationWidgetItem]) -> MedicationWidgetSnapshot {
        let now = Date.now
        return MedicationWidgetSnapshot(
            ownerID: UUID(uuidString: "A11CE000-0000-0000-0000-000000000001")!,
            generatedAt: now,
            validUntil: now.addingTimeInterval(7 * 24 * 60 * 60),
            medications: items
        )
    }

    private static func previewItem(
        id: UUID,
        name: String,
        assetName: String?,
        expiration: MedicationWidgetExpiration,
        fallbackCategory: MedicationWidgetArtworkCategory = .pen
    ) -> MedicationWidgetItem {
        MedicationWidgetItem(
            medicationID: id,
            displayName: name,
            presentationID: "preview::\(name.lowercased())",
            assetName: assetName,
            fallbackCategory: fallbackCategory,
            currentItemFinished: false,
            isLoggable: true,
            expirationTimeline: [
                MedicationWidgetExpirationPoint(
                    effectiveFrom: .now.addingTimeInterval(-60),
                    presentation: expiration
                )
            ]
        )
    }
}

#Preview("Small · Active", as: .systemSmall) {
    MedicationStatusWidget()
} timeline: {
    MedicationTimelineEntry(date: .now, snapshot: .previewSingle)
}

#Preview("Small · Expired fallback", as: .systemSmall) {
    MedicationStatusWidget()
} timeline: {
    MedicationTimelineEntry(date: .now, snapshot: .previewExpired)
}

#Preview("Medium · Several", as: .systemMedium) {
    MedicationStatusWidget()
} timeline: {
    MedicationTimelineEntry(date: .now, snapshot: .previewSeveral)
}

#Preview("Medium · Empty", as: .systemMedium) {
    MedicationStatusWidget()
} timeline: {
    MedicationTimelineEntry(date: .now, snapshot: .previewEmpty)
}

#Preview("Small · Signed out", as: .systemSmall) {
    MedicationStatusWidget()
} timeline: {
    MedicationTimelineEntry(date: .now, snapshot: nil)
}

#Preview("Rectangular · Today", as: .accessoryRectangular) {
    MedicationStatusWidget()
} timeline: {
    MedicationTimelineEntry(date: .now, snapshot: .previewSeveral)
}

#Preview("Circular · Quick log", as: .accessoryCircular) {
    MedicationStatusWidget()
} timeline: {
    MedicationTimelineEntry(date: .now, snapshot: .previewSingle)
}

#Preview("Inline · Unknown", as: .accessoryInline) {
    MedicationStatusWidget()
} timeline: {
    MedicationTimelineEntry(date: .now, snapshot: .previewUnknown)
}

#Preview("Small view · Dark") {
    MedicationWidgetEntryView(
        entry: MedicationTimelineEntry(date: .now, snapshot: .previewSingle),
        previewFamily: .systemSmall
    )
    .environment(\.colorScheme, .dark)
    .frame(width: 170, height: 170)
}
