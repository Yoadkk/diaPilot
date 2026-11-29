#if DEBUG
import SwiftUI

struct DeviceVisualValidationView: View {
    let store: MedicationStore
    @State private var usesDarkAppearance: Bool

    init(store: MedicationStore) {
        self.store = store
        _usesDarkAppearance = State(
            initialValue: ProcessInfo.processInfo.arguments.contains("-device-visual-validation-dark")
        )
    }

    private let samples: [ValidationSample] = [
        .init(name: "NovoRapid FlexPen", presentationID: "MED-0095::novorapid_flexpen", category: .pen),
        .init(name: "Garzulys (reused)", presentationID: "MED-0007::garzulys_prefilled_pen", category: .pen),
        .init(name: "Mounjaro 7.5 mg", presentationID: "MED-0035::mounjaro_autoinjector_7_5mg", category: .pen),
        .init(name: "Afrezza inhaler", presentationID: "MED-0010::afrezza_inhaler", category: .inhaled),
        .init(name: "NovoLog FlexPen (reused)", presentationID: "MED-0005::novolog_flexpen", category: .pen),
        .init(name: "Mounjaro KwikPen (held)", presentationID: "MED-0035::mounjaro_kwikpen_10mg", category: .pen),
        .init(name: "Oral deferred", presentationID: "MED-0044::deferred-oral", category: .oral)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    Toggle("Dark appearance", isOn: $usesDarkAppearance)

                    ForEach(samples) { sample in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(sample.name).font(.headline)
                            MedicationDeviceImage(
                                visual: store.visual(
                                    presentationID: sample.presentationID,
                                    fallbackCategory: sample.category
                                ),
                                accessibilityLabel: "\(sample.name) device image"
                            )
                            .frame(height: 128)
                        }
                    }

                    Text("Representative sizes").font(.title2.bold())
                    ForEach([64, 96, 128, 192, 256], id: \.self) { size in
                        HStack {
                            Text("\(size) px").frame(width: 60, alignment: .leading)
                            MedicationDeviceImage(
                                visual: store.visual(
                                    presentationID: "MED-0095::novorapid_flexpen",
                                    fallbackCategory: .pen
                                )
                            )
                            .frame(width: CGFloat(size), height: CGFloat(size))
                        }
                    }
                }
                .padding()
            }
            .background(Color(uiColor: .systemBackground))
            .navigationTitle("Device Visual QA")
            .preferredColorScheme(usesDarkAppearance ? .dark : .light)
        }
    }
}

private struct ValidationSample: Identifiable {
    let name: String
    let presentationID: String
    let category: MedicationVisualCategory

    var id: String { presentationID }
}
#endif
