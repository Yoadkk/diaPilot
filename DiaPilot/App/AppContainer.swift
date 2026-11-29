import Foundation
import SwiftData

@MainActor
final class AppContainer {
    let modelContainer: ModelContainer
    let medicationRepository: any MedicationRepository
    let medicationStore: MedicationStore
    let accountRepository: any AccountRepository
    let accountStore: AccountStore
    let deepLinkRouter: DiaPilotDeepLinkRouter
    let reminderService: any MedicationReminderServicing
    let notificationResponseHandler: NotificationResponseHandler

    init(
        inMemory: Bool = false,
        accountRepository injectedAccountRepository: (any AccountRepository)? = nil,
        widgetSnapshotWriter injectedWidgetSnapshotWriter: (any MedicationWidgetSnapshotWriting)? = nil,
        reminderService injectedReminderService: (any MedicationReminderServicing)? = nil,
        alarmService injectedAlarmService: (any MedicationAlarmServicing)? = nil
    ) throws {
        let schema = Schema([
            MedicationRecord.self,
            PenRecord.self,
            DoseLogRecord.self,
            OccurrenceActionRecord.self
        ])
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory
        )
        let container = try ModelContainer(for: schema, configurations: [configuration])
        if ProcessInfo.processInfo.arguments.contains("-reset-ui-test-store") {
            try container.mainContext.delete(model: OccurrenceActionRecord.self)
            try container.mainContext.delete(model: DoseLogRecord.self)
            try container.mainContext.delete(model: PenRecord.self)
            try container.mainContext.delete(model: MedicationRecord.self)
            try container.mainContext.save()
        }
        modelContainer = container
        let repository = SwiftDataMedicationRepository(modelContainer: container)
        medicationRepository = repository
        let widgetSnapshotWriter = injectedWidgetSnapshotWriter
            ?? (inMemory
                ? NoopMedicationWidgetSnapshotWriter()
                : SharedMedicationWidgetSnapshotWriter())
        let resolvedReminderService: any MedicationReminderServicing = injectedReminderService
            ?? (inMemory ? NoopMedicationReminderService() : LocalMedicationReminderService())
        reminderService = resolvedReminderService
        let store = MedicationStore(
            repository: repository,
            catalog: try MedicationCatalog.bundled(),
            widgetSnapshotWriter: widgetSnapshotWriter,
            reminderService: resolvedReminderService,
            alarmService: injectedAlarmService
                ?? (inMemory ? NoopMedicationAlarmService() : LocalMedicationAlarmService())
        )
        medicationStore = store
        let router = DiaPilotDeepLinkRouter()
        deepLinkRouter = router
        let handler = NotificationResponseHandler(
            repository: repository,
            reminderService: resolvedReminderService,
            deepLinkRouter: router
        )
        handler.onDataChanged = { [weak store] in
            await store?.load()
        }
        notificationResponseHandler = handler

        let resolvedAccountRepository: any AccountRepository
        if let injectedAccountRepository {
            resolvedAccountRepository = injectedAccountRepository
        } else {
            if let configuration = SupabaseConfiguration.load() {
                resolvedAccountRepository = SupabaseAccountRepository(configuration: configuration)
            } else {
                // No cloud account service in this build: keep the app fully usable with a
                // private, device-only profile instead of leaving it stuck at the sign-in gate.
                resolvedAccountRepository = DeviceAccountRepository()
            }
        }
        accountRepository = resolvedAccountRepository
        accountStore = AccountStore(
            repository: resolvedAccountRepository,
            userDataSession: medicationStore
        )
    }
}
