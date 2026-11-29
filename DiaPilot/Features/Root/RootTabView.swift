import SwiftUI
import UIKit

struct RootTabView: View {
    let store: MedicationStore
    let accountStore: AccountStore
    let deepLinkRouter: DiaPilotDeepLinkRouter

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
            case .error:
                AuthenticationSessionErrorView(accountStore: accountStore)
            }
        }
        .tint(DiaPilotStyle.appPrimary)
        .task { await accountStore.start() }
        .sheet(isPresented: $accountStore.isPasswordRecoveryPresented) {
            PasswordRecoveryView(accountStore: accountStore)
        }
        .alert(
            accountStore.notice?.title
                ?? String(localized: "Account request failed", locale: AppPreferences.localizationLocale),
            isPresented: noticeIsPresented
        ) {
            Button("OK", role: .cancel) { accountStore.dismissNotice() }
        } message: {
            Text(
                accountStore.notice?.message
                    ?? String(localized: "Please try again.", locale: AppPreferences.localizationLocale)
            )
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
            ProtectedTabView(
                store: store,
                accountStore: accountStore,
                deepLinkRouter: deepLinkRouter
            )
        }
        #else
        ProtectedTabView(
            store: store,
            accountStore: accountStore,
            deepLinkRouter: deepLinkRouter
        )
        #endif
    }

    private var noticeIsPresented: Binding<Bool> {
        Binding(
            get: { accountStore.notice != nil },
            set: { if !$0 { accountStore.dismissNotice() } }
        )
    }
}

private struct AuthenticationSessionErrorView: View {
    let accountStore: AccountStore

    var body: some View {
        VStack(spacing: 18) {
            DiaPilotBrandMark()
            Text("Unable to prepare your account")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text("Your medication data remains hidden. Retry the secure account setup or sign out.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Retry") {
                Task { await accountStore.retrySessionPreparation() }
            }
            .buttonStyle(.borderedProminent)
            Button("Sign Out", role: .destructive) {
                Task { await accountStore.signOut() }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DiaPilotStyle.appBackground)
        .accessibilityIdentifier("auth-session-error")
    }
}

private struct ProtectedTabView: View {
    let store: MedicationStore
    let accountStore: AccountStore
    let deepLinkRouter: DiaPilotDeepLinkRouter
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab = AppTab.home
    @State private var presentedDeepLink: DiaPilotDeepLink?

    var body: some View {
        Group {
            if #available(iOS 18.0, *) {
                TabView(selection: $selectedTab) {
                    Tab("Today", systemImage: "sun.horizon.fill", value: .home) { HomeView(store: store) }
                    Tab("History", systemImage: "list.bullet.rectangle.portrait.fill", value: .log) {
                        MedicationLogView(store: store)
                    }
                    Tab("Analytics", systemImage: "chart.bar.xaxis", value: .analytics) {
                        AnalyticsView(store: store)
                    }
                    Tab("Settings", systemImage: "gearshape.fill", value: .settings) {
                        SettingsView(accountStore: accountStore, store: store)
                    }
                }
            } else {
                TabView(selection: $selectedTab) {
                    HomeView(store: store)
                        .tabItem { Label("Today", systemImage: "sun.horizon.fill") }
                        .tag(AppTab.home)
                    MedicationLogView(store: store)
                        .tabItem { Label("History", systemImage: "list.bullet.rectangle.portrait.fill") }
                        .tag(AppTab.log)
                    AnalyticsView(store: store)
                        .tabItem { Label("Analytics", systemImage: "chart.bar.xaxis") }
                        .tag(AppTab.analytics)
                    SettingsView(accountStore: accountStore, store: store)
                        .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                        .tag(AppTab.settings)
                }
            }
        }
        .onChange(of: deepLinkRouter.pendingDeepLink, initial: true) {
            presentPendingDeepLink()
        }
        // Expiration, today's progress, and the missed-dose check-in window are all
        // derived from the current date. Re-derive them (and reconcile reminders) when
        // the app returns to the foreground or the calendar day rolls over.
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await store.load() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
            Task { await store.load() }
        }
        // Clock-time reminders are re-planned in the new time zone, and a manual clock
        // change re-derives which occurrences are past, due, or upcoming.
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange).receive(on: DispatchQueue.main)) { _ in
            Task { await store.load() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification).receive(on: DispatchQueue.main)) { _ in
            Task { await store.load() }
        }
        .storeFeedbackToast(store)
        .tint(DPColor.primary)
        .sheet(item: $presentedDeepLink) { deepLink in
            switch deepLink {
            case .home:
                EmptyView()
            case let .medication(id):
                NavigationStack {
                    MedicationDetailView(medicationID: id, store: store)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Done") { presentedDeepLink = nil }
                            }
                        }
                }
            case let .quickLog(id):
                LogUseView(medicationID: id, store: store)
            case .addMedication:
                AddMedicationFlow(store: store)
            }
        }
    }

    private func presentPendingDeepLink() {
        guard let deepLink = deepLinkRouter.consumePendingDeepLink() else { return }
        selectedTab = .home
        if deepLink != .home {
            presentedDeepLink = deepLink
        }
    }
}

enum AppTab: Hashable, CaseIterable {
    case home
    case log
    case analytics
    case settings
}

private struct AuthenticationResolvingView: View {
    var body: some View {
        VStack(spacing: 18) {
            DiaPilotBrandMark()
            Text(AppBrand.name)
                .font(.largeTitle.bold())
            ProgressView("Checking your account")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DiaPilotStyle.appBackground)
        .accessibilityIdentifier("auth-resolving")
    }
}
