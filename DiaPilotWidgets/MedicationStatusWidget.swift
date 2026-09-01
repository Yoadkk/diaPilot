import SwiftUI
import WidgetKit

struct MedicationStatusWidget: Widget {
    let kind = MedicationWidgetConstants.widgetKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MedicationTimelineProvider()) { entry in
            MedicationWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("diaPilot Medication")
        .description("See up to three medications and open Quick Log for the most relevant one.")
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryInline
        ])
    }
}
