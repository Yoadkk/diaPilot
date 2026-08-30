import SwiftUI
import UIKit

/// Renders a resolved medication visual. Structured catalog data supplies identity;
/// the bitmap is never inspected to determine which medication it represents.
struct MedicationDeviceImage: View {
    let visual: MedicationVisual
    var accessibilityLabel: String?

    init(visual: MedicationVisual, accessibilityLabel: String? = nil) {
        self.visual = visual
        self.accessibilityLabel = accessibilityLabel
    }

    var body: some View {
        Group {
            if let accessibilityLabel {
                artwork
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(accessibilityLabel)
            } else {
                artwork.accessibilityHidden(true)
            }
        }
    }

    private var artwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(uiColor: .secondarySystemBackground))
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.primary.opacity(0.07), lineWidth: 1)

            if let image {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .scaledToFit()
                    .padding(5)
            } else {
                MedicationFallbackArtwork(category: visual.category)
                    .padding(10)
            }
        }
        .clipped()
    }

    private var image: UIImage? {
        guard let assetName = visual.assetName else { return nil }
        return UIImage(named: assetName)
    }
}

struct MedicationFallbackArtwork: View {
    let category: MedicationVisualCategory

    var body: some View {
        Image(systemName: systemImage)
            .resizable()
            .scaledToFit()
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(accent)
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(accent.opacity(0.08), in: .rect(cornerRadius: 12))
    }

    private var systemImage: String {
        switch category {
        case .pen, .injectable: "syringe"
        case .inhaled: "lungs"
        case .infusion: "ivfluid.bag"
        case .pump: "waveform.path.ecg.rectangle"
        case .oral: "pills"
        case .medication: "cross.case"
        }
    }

    private var accent: Color {
        switch category {
        case .pen, .inhaled, .oral, .medication: DiaPilotStyle.teal
        case .injectable: DiaPilotStyle.purple
        case .infusion, .pump: DiaPilotStyle.orange
        }
    }
}
