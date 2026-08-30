import Foundation
import SwiftData

@MainActor
final class AppContainer {
    let modelContainer: ModelContainer
    let medicationRepository: any MedicationRepository
    let medicationStore: MedicationStore

    /// Temporary local identity until Supabase Auth is connected.
    /// The next authentication task must replace this with the authenticated user ID
    /// and define local-store behavior during account switching/sign-out.
    let localDevelopmentOwnerID = UUID(
        uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1)
    )

    init(inMemory: Bool = false) throws {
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
    }
}
