import SwiftUI
import WidgetKit

struct MedicationStatusWidget: Widget {
    let kind = MedicationWidgetConstants.widgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MedicationTimelineProvider()) { entry in
            MedicationWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Medication Status")
        .description("See active medication and expiration status, then jump straight to logging.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}
