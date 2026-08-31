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
            Group {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains(where: {
                $0 == "-device-visual-validation" || $0 == "-device-visual-validation-dark"
            }) {
                DeviceVisualValidationView(store: container.medicationStore)
            } else {
                RootTabView(
                    store: container.medicationStore,
                    accountStore: container.accountStore
                )
            }
            #else
            RootTabView(
                store: container.medicationStore,
                accountStore: container.accountStore
            )
            #endif
            }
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
