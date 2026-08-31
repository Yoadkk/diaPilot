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
                accountStore: container.accountStore
            )
            #if DEBUG
            .preferredColorScheme(
                ProcessInfo.processInfo.arguments.contains("-ui-test-dark-mode") ? .dark : nil
            )
            #endif
            .onOpenURL { container.accountStore.handleIncomingURL($0) }
        }
        .modelContainer(container.modelContainer)
    }
}
