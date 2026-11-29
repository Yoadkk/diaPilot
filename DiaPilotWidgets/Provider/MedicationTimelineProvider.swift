import WidgetKit

struct MedicationTimelineEntry: TimelineEntry {
    let date: Date
    let snapshot: MedicationWidgetSnapshot?
}

struct MedicationTimelineProvider: TimelineProvider {
    private let snapshotStore = MedicationWidgetSnapshotStore.shared

    func placeholder(in context: Context) -> MedicationTimelineEntry {
        MedicationTimelineEntry(date: .now, snapshot: .previewSingle)
    }

    func getSnapshot(
        in context: Context,
        completion: @escaping (MedicationTimelineEntry) -> Void
    ) {
        completion(
            MedicationTimelineEntry(
                date: .now,
                snapshot: context.isPreview ? .previewSingle : snapshotStore.read()
            )
        )
    }

    func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<MedicationTimelineEntry>) -> Void
    ) {
        let now = Date.now
        let snapshot = snapshotStore.read()
        let dates = snapshot?.timelineRefreshDates(after: now) ?? []
        let entries = ([now] + dates).map {
            MedicationTimelineEntry(date: $0, snapshot: snapshot)
        }
        let nextRefresh = dates.last.map { $0.addingTimeInterval(60) }
            ?? now.addingTimeInterval(6 * 60 * 60)
        completion(Timeline(entries: entries, policy: .after(nextRefresh)))
    }
}
