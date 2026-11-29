import SwiftUI

struct MedicationWidgetArtworkView: View {
    let item: MedicationWidgetItem

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.primary.opacity(0.045))

            if let assetName = item.assetName {
                Image(assetName)
                    .resizable()
                    .interpolation(.high)
                    .antialiased(true)
                    .scaledToFit()
                    .padding(3)
            } else {
                Image(systemName: item.fallbackCategory.systemImage)
                    .resizable()
                    .scaledToFit()
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(WidgetPalette.appPrimary)
                    .padding(10)
            }
        }
        .accessibilityHidden(true)
    }
}

private extension MedicationWidgetArtworkCategory {
    var systemImage: String {
        switch self {
        case .pen, .injectable: "syringe"
        case .inhaled: "lungs"
        case .infusion: "ivfluid.bag"
        case .pump: "waveform.path.ecg.rectangle"
        case .oral: "pills"
        case .medication: "cross.case"
        }
    }
}
