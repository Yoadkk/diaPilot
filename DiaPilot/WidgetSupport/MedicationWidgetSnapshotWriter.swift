import Foundation
import WidgetKit

@MainActor
protocol MedicationWidgetSnapshotWriting: AnyObject {
    func publish(_ snapshot: MedicationWidgetSnapshot)
    func clear()
}

@MainActor
final class SharedMedicationWidgetSnapshotWriter: MedicationWidgetSnapshotWriting {
    private let store: MedicationWidgetSnapshotStore

    init(store: MedicationWidgetSnapshotStore = .shared) {
        self.store = store
    }

    func publish(_ snapshot: MedicationWidgetSnapshot) {
        do {
            try store.write(snapshot)
        } catch {
            store.clear()
        }
        WidgetCenter.shared.reloadTimelines(ofKind: MedicationWidgetConstants.widgetKind)
    }

    func clear() {
        store.clear()
        WidgetCenter.shared.reloadTimelines(ofKind: MedicationWidgetConstants.widgetKind)
    }
}

@MainActor
final class NoopMedicationWidgetSnapshotWriter: MedicationWidgetSnapshotWriting {
    func publish(_ snapshot: MedicationWidgetSnapshot) { }
    func clear() { }
}
