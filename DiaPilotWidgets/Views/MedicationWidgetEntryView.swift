import SwiftUI
import UIKit
import WidgetKit

enum WidgetPalette {
    static let teal = Color(red: 0.00, green: 0.56, blue: 0.49)
    static let orange = Color(red: 0.95, green: 0.52, blue: 0.12)
    static let canvas = Color(
        light: Color(red: 0.975, green: 0.968, blue: 0.946),
        dark: Color(red: 0.055, green: 0.055, blue: 0.052)
    )
}

struct MedicationWidgetEntryView: View {
    @Environment(\.widgetFamily) private var environmentFamily
    let entry: MedicationTimelineEntry
    private let previewFamily: WidgetFamily?

    init(entry: MedicationTimelineEntry, previewFamily: WidgetFamily? = nil) {
        self.entry = entry
        self.previewFamily = previewFamily
    }

    private var family: WidgetFamily {
        previewFamily ?? environmentFamily
    }

    var body: some View {
        Group {
            if let snapshot = entry.snapshot, snapshot.isValid(at: entry.date) {
                if snapshot.medications.isEmpty {
                    EmptyMedicationWidgetView(family: family)
                } else {
                    medicationContent(snapshot)
                        .privacySensitive()
                }
            } else {
                OpenDiaPilotWidgetView(family: family)
            }
        }
        .containerBackground(for: .widget) {
            if family == .systemSmall || family == .systemMedium {
                WidgetPalette.canvas
            } else {
                Color.clear
            }
        }
    }

    @ViewBuilder
    private func medicationContent(_ snapshot: MedicationWidgetSnapshot) -> some View {
        switch family {
        case .systemSmall:
            SmallMedicationWidgetView(item: snapshot.medications[0], date: entry.date)
        case .systemMedium:
            MediumMedicationWidgetView(items: Array(snapshot.medications.prefix(3)), date: entry.date)
        case .accessoryCircular:
            AccessoryCircularMedicationView(item: snapshot.medications[0])
        case .accessoryRectangular:
            AccessoryRectangularMedicationView(item: snapshot.medications[0], date: entry.date)
        case .accessoryInline:
            AccessoryInlineMedicationView(item: snapshot.medications[0], date: entry.date)
        default:
            SmallMedicationWidgetView(item: snapshot.medications[0], date: entry.date)
        }
    }
}

private struct SmallMedicationWidgetView: View {
    let item: MedicationWidgetItem
    let date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            BrandHeader()
            MedicationWidgetArtworkView(item: item)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
            Text(item.displayName)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(statusText)
                .font(.caption.weight(.semibold))
                .foregroundStyle(statusColor)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Link(destination: item.primaryDeepLink.url) {
                HStack(spacing: 4) {
                    Image(systemName: item.isLoggable ? "plus.circle.fill" : "arrow.right.circle.fill")
                    Text(item.isLoggable ? "Log Dose" : "View Medication")
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(WidgetPalette.teal)
            }
            .accessibilityLabel(item.isLoggable ? "Log \(item.displayName) dose" : "View \(item.displayName)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(item.displayName), \(statusText)")
    }

    private var statusText: String {
        item.currentItemFinished ? "Current item finished" : item.expiration(at: date).fullText
    }

    private var statusColor: Color {
        item.currentItemFinished ? .secondary : item.expiration(at: date).statusColor
    }
}

private struct MediumMedicationWidgetView: View {
    let items: [MedicationWidgetItem]
    let date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                BrandHeader()
                Spacer(minLength: 8)
                if let firstLoggable = items.first(where: \.isLoggable) {
                    Link(destination: DiaPilotDeepLink.quickLog(firstLoggable.medicationID).url) {
                        Label("Log", systemImage: "plus.circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(WidgetPalette.teal)
                    }
                    .accessibilityLabel("Log \(firstLoggable.displayName) dose")
                }
            }

            ForEach(items) { item in
                Link(destination: DiaPilotDeepLink.medication(item.medicationID).url) {
                    HStack(spacing: 10) {
                        MedicationWidgetArtworkView(item: item)
                            .frame(width: 54, height: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.displayName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(statusText(for: item))
                                .font(.caption2)
                                .foregroundStyle(statusColor(for: item))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.caption2.bold())
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .contentShape(.rect)
                }
                .accessibilityLabel("\(item.displayName), \(statusText(for: item))")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func statusText(for item: MedicationWidgetItem) -> String {
        item.currentItemFinished ? "Current item finished" : item.expiration(at: date).fullText
    }

    private func statusColor(for item: MedicationWidgetItem) -> Color {
        item.currentItemFinished ? .secondary : item.expiration(at: date).statusColor
    }
}

private struct AccessoryCircularMedicationView: View {
    let item: MedicationWidgetItem

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            Image(systemName: item.isLoggable ? "syringe.fill" : "cross.case.fill")
                .font(.title2.weight(.semibold))
                .widgetAccentable()
            Image(systemName: item.isLoggable ? "plus.circle.fill" : "arrow.right.circle.fill")
                .font(.caption2)
                .offset(x: 12, y: 12)
        }
        .widgetURL(item.primaryDeepLink.url)
        .accessibilityLabel(item.isLoggable ? "Log \(item.displayName) dose" : "View \(item.displayName)")
    }
}

private struct AccessoryRectangularMedicationView: View {
    let item: MedicationWidgetItem
    let date: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(item.displayName, systemImage: "cross.case.fill")
                .font(.headline)
                .lineLimit(1)
            Text(statusText)
                .font(.caption)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(item.primaryDeepLink.url)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.displayName), \(statusText)")
    }

    private var statusText: String {
        item.currentItemFinished ? "Current item finished" : item.expiration(at: date).fullText
    }
}

private struct AccessoryInlineMedicationView: View {
    let item: MedicationWidgetItem
    let date: Date

    var body: some View {
        Label("\(item.displayName) · \(statusText)", systemImage: "cross.case.fill")
            .widgetURL(item.primaryDeepLink.url)
            .accessibilityLabel("\(item.displayName), \(statusText)")
    }

    private var statusText: String {
        item.currentItemFinished ? "Finished" : item.expiration(at: date).conciseText
    }
}

private struct BrandHeader: View {
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "cross.case.fill")
                .foregroundStyle(WidgetPalette.teal)
            Text("DiaPilot")
                .font(.caption.weight(.bold))
                .foregroundStyle(.primary)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct OpenDiaPilotWidgetView: View {
    let family: WidgetFamily

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "cross.case.fill")
                        .font(.title2)
                        .widgetAccentable()
                }
            case .accessoryRectangular:
                VStack(alignment: .leading) {
                    Text("DiaPilot").font(.headline)
                    Text("Open to view medications").font(.caption)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label("DiaPilot · Open to view", systemImage: "cross.case.fill")
            default:
                VStack(alignment: .leading, spacing: 10) {
                    BrandHeader()
                    Spacer()
                    Image(systemName: "lock.shield.fill")
                        .font(.title)
                        .foregroundStyle(WidgetPalette.teal)
                    Text("Open DiaPilot")
                        .font(.headline)
                    Text("Sign in or refresh your medication status.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(family == .systemMedium ? 2 : 3)
                    Spacer()
                }
            }
        }
        .widgetURL(DiaPilotDeepLink.home.url)
        .accessibilityLabel("Open DiaPilot to view medications")
    }
}

private struct EmptyMedicationWidgetView: View {
    let family: WidgetFamily

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "plus")
                        .font(.title2.bold())
                        .widgetAccentable()
                }
            case .accessoryRectangular:
                VStack(alignment: .leading) {
                    Text("No active medications").font(.headline)
                    Text("Open DiaPilot to add one").font(.caption)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            case .accessoryInline:
                Label("DiaPilot · Add medication", systemImage: "plus.circle.fill")
            default:
                VStack(alignment: .leading, spacing: 9) {
                    BrandHeader()
                    Spacer()
                    Image(systemName: "plus.circle.fill")
                        .font(.title)
                        .foregroundStyle(WidgetPalette.teal)
                    Text("No active medications")
                        .font(.headline)
                    Text("Open DiaPilot to add one.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }
        }
        .widgetURL(DiaPilotDeepLink.addMedication.url)
        .accessibilityLabel("No active medications. Open DiaPilot to add one.")
    }
}

private extension MedicationWidgetExpiration {
    var statusColor: Color {
        switch kind {
        case .unknown: .secondary
        case .daysRemaining: (daysRemaining ?? 0) <= 7 ? WidgetPalette.orange : WidgetPalette.teal
        case .expiresToday: WidgetPalette.orange
        case .expired: .red
        }
    }
}

private extension Color {
    init(light: Color, dark: Color) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
    }
}
