import Foundation
import SwiftData

@MainActor
final class AppContainer {
    let modelContainer: ModelContainer
    let medicationRepository: any MedicationRepository
    let medicationStore: MedicationStore
    let accountRepository: any AccountRepository
    let accountStore: AccountStore

    /// Device-local ownership is intentionally independent from authentication.
    /// Login and logout never migrate, merge, upload, or delete these SwiftData records.
    let localDevelopmentOwnerID = UUID(
        uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)
    )

    init(
        inMemory: Bool = false,
        accountRepository injectedAccountRepository: (any AccountRepository)? = nil
    ) throws {
        let schema = Schema([
            MedicationRecord.self,
            PenRecord.self,
            DoseLogRecord.self
        ])
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory
        )
        let container = try ModelContainer(for: schema, configurations: [configuration])
        if ProcessInfo.processInfo.arguments.contains("-reset-ui-test-store") {
            try container.mainContext.delete(model: DoseLogRecord.self)
            try container.mainContext.delete(model: PenRecord.self)
            try container.mainContext.delete(model: MedicationRecord.self)
            try container.mainContext.save()
        }
        modelContainer = container
        let repository = SwiftDataMedicationRepository(modelContainer: container)
        medicationRepository = repository
        medicationStore = MedicationStore(
            repository: repository,
            ownerID: localDevelopmentOwnerID,
            catalog: try MedicationCatalog.bundled()
        )

        let resolvedAccountRepository: any AccountRepository
        if let injectedAccountRepository {
            resolvedAccountRepository = injectedAccountRepository
        } else {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-ui-test-authentication") {
                resolvedAccountRepository = UITestAccountRepository()
            } else if let configuration = SupabaseConfiguration.load() {
                resolvedAccountRepository = SupabaseAccountRepository(configuration: configuration)
            } else {
                resolvedAccountRepository = UnavailableAccountRepository()
            }
            #else
            if let configuration = SupabaseConfiguration.load() {
                resolvedAccountRepository = SupabaseAccountRepository(configuration: configuration)
            } else {
                resolvedAccountRepository = UnavailableAccountRepository()
            }
            #endif
        }
        accountRepository = resolvedAccountRepository
        accountStore = AccountStore(repository: resolvedAccountRepository)
    }
}
