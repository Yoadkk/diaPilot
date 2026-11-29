import SwiftUI
import SwiftData
import UserNotifications

@main
struct DiaPilotApp: App {
    private let container: AppContainer
    @AppStorage(
        AppPreferences.appearanceKey,
        store: AppPreferences.sharedDefaults
    ) private var appearanceRaw = AppAppearance.system.rawValue
    @AppStorage(
        AppPreferences.languageKey,
        store: AppPreferences.sharedDefaults
    ) private var languageRaw = AppLanguage.system.rawValue

    init() {
        do {
            container = try AppContainer()
        } catch {
            fatalError("Unable to initialize local storage: \(error)")
        }
        // Must be set before launch completes so taps and actions that launched the app
        // are delivered. The container keeps the handler alive (the delegate is weak).
        UNUserNotificationCenter.current().delegate = container.notificationResponseHandler
    }

    var body: some Scene {
        WindowGroup {
            localizedRoot
            .onOpenURL { url in
                if !container.deepLinkRouter.handle(url) {
                    container.accountStore.handleIncomingURL(url)
                }
            }
        }
        .modelContainer(container.modelContainer)
    }

    @ViewBuilder
    private var localizedRoot: some View {
        let language = resolvedLanguage
        if let locale = language.locale, let direction = language.layoutDirection {
            root
                .environment(\.locale, locale)
                .environment(\.layoutDirection, direction)
        } else {
            root
        }
    }

    private var root: some View {
        RootTabView(
            store: container.medicationStore,
            accountStore: container.accountStore,
            deepLinkRouter: container.deepLinkRouter
        )
        .preferredColorScheme(resolvedColorScheme)
    }

    private var resolvedColorScheme: ColorScheme? {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-test-dark-mode") { return .dark }
        #endif
        return (AppAppearance(rawValue: appearanceRaw) ?? .system).colorScheme
    }

    private var resolvedLanguage: AppLanguage {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-test-hebrew") { return .hebrew }
        if ProcessInfo.processInfo.arguments.contains("-ui-test-english") { return .english }
        #endif
        return AppLanguage(rawValue: languageRaw) ?? .system
    }
}
