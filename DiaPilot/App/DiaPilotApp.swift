import SwiftUI
import SwiftData

@main
struct DiaPilotApp: App {
    private let container: AppContainer

    init() {
        do {
            container = try AppContainer()
        } catch {
            fatalError("Unable to initialize local storage: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootTabView(
                store: container.medicationStore,
                accountStore: container.accountStore,
                deepLinkRouter: container.deepLinkRouter
            )
            #if DEBUG
            .preferredColorScheme(
                ProcessInfo.processInfo.arguments.contains("-ui-test-dark-mode") ? .dark : nil
            )
            #endif
            .onOpenURL { url in
                if !container.deepLinkRouter.handle(url) {
                    container.accountStore.handleIncomingURL(url)
                }
            }
        }
        .modelContainer(container.modelContainer)
    }
}
