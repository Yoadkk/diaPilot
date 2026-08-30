import SwiftUI

struct RootTabView: View {
    let store: MedicationStore

    var body: some View {
        Group {
            if #available(iOS 18.0, *) {
                TabView {
                    Tab("Home", systemImage: "house.fill") {
                        HomeView(store: store)
                    }
                    Tab("Log", systemImage: "list.clipboard.fill") {
                        MedicationLogView(store: store)
                    }
                }
            } else {
                TabView {
                    HomeView(store: store)
                        .tabItem { Label("Home", systemImage: "house.fill") }
                    MedicationLogView(store: store)
                        .tabItem { Label("Log", systemImage: "list.clipboard.fill") }
                }
            }
        }
        .tint(DiaPilotStyle.teal)
    }
}
