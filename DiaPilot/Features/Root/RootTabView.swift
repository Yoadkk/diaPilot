import SwiftUI

struct RootTabView: View {
    let store: MedicationStore
    let accountStore: AccountStore

    var body: some View {
        @Bindable var accountStore = accountStore

        Group {
            if #available(iOS 18.0, *) {
                TabView {
                    Tab("Home", systemImage: "house.fill") {
                        HomeView(store: store)
                    }
                    Tab("Log", systemImage: "list.clipboard.fill") {
                        MedicationLogView(store: store)
                    }
                    Tab("Profile", systemImage: "person.crop.circle.fill") {
                        ProfileView(accountStore: accountStore)
                    }
                }
            } else {
                TabView {
                    HomeView(store: store)
                        .tabItem { Label("Home", systemImage: "house.fill") }
                    MedicationLogView(store: store)
                        .tabItem { Label("Log", systemImage: "list.clipboard.fill") }
                    ProfileView(accountStore: accountStore)
                        .tabItem { Label("Profile", systemImage: "person.crop.circle.fill") }
                }
            }
        }
        .tint(DiaPilotStyle.teal)
        .task { await accountStore.start() }
        .sheet(isPresented: $accountStore.isPasswordRecoveryPresented) {
            PasswordRecoveryView(accountStore: accountStore)
        }
    }
}
