import SwiftUI

struct RootTabView: View {
    let store: MedicationStore
    let accountStore: AccountStore

    var body: some View {
        @Bindable var accountStore = accountStore

        Group {
            switch accountStore.state {
            case .resolving:
                AuthenticationResolvingView()
            case .signedOut:
                AuthenticationGateView(accountStore: accountStore)
            case .signedIn:
                protectedContent
            }
        }
        .tint(DiaPilotStyle.teal)
        .task { await accountStore.start() }
        .sheet(isPresented: $accountStore.isPasswordRecoveryPresented) {
            PasswordRecoveryView(accountStore: accountStore)
        }
        .alert(accountStore.notice?.title ?? "Account request failed", isPresented: noticeIsPresented) {
            Button("OK", role: .cancel) { accountStore.dismissNotice() }
        } message: {
            Text(accountStore.notice?.message ?? "Please try again.")
        }
    }

    @ViewBuilder
    private var protectedContent: some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains(where: {
            $0 == "-device-visual-validation" || $0 == "-device-visual-validation-dark"
        }) {
            DeviceVisualValidationView(store: store)
        } else {
            ProtectedTabView(store: store, accountStore: accountStore)
        }
        #else
        ProtectedTabView(store: store, accountStore: accountStore)
        #endif
    }

    private var noticeIsPresented: Binding<Bool> {
        Binding(
            get: { accountStore.notice != nil },
            set: { if !$0 { accountStore.dismissNotice() } }
        )
    }
}

private struct ProtectedTabView: View {
    let store: MedicationStore
    let accountStore: AccountStore

    var body: some View {
        Group {
            if #available(iOS 18.0, *) {
                TabView {
                    Tab("Home", systemImage: "house.fill") { HomeView(store: store) }
                    Tab("Log", systemImage: "list.clipboard.fill") { MedicationLogView(store: store) }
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
    }
}

private struct AuthenticationResolvingView: View {
    var body: some View {
        VStack(spacing: 18) {
            DiaPilotBrandMark()
            Text("DiaPilot")
                .font(.largeTitle.bold())
            ProgressView("Checking your account")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DiaPilotStyle.canvas)
        .accessibilityIdentifier("auth-resolving")
    }
}
