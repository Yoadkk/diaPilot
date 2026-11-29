import Foundation
import Observation

struct AddMedicationInput: Sendable {
    let product: CatalogMedicationPresentation
    let deliveryMethod: DeliveryMethod
    let defaultAmount: Double
    let usageType: MedicationUsageType
    let openedAt: Date
    let printedExpirationDate: Date?
    let afterOpeningLifetimeDays: Int?
    let initialQuantity: Double?
    let schedule: MedicationSchedule?
    let reminderEnabled: Bool
    let alarm: MedicationAlarm?
    let notes: String?
}

struct MedicationConfigurationInput: Sendable {
    let defaultAmount: Double
    let usageType: MedicationUsageType
    let schedule: MedicationSchedule?
    let reminderEnabled: Bool
    let alarm: MedicationAlarm?
    let printedExpirationDate: Date?
    let afterOpeningLifetimeDays: Int?
    let notes: String?
}

struct StartReplacementInput: Sendable {
    let openedAt: Date
    let printedExpirationDate: Date?
    let afterOpeningLifetimeDays: Int?
    let initialQuantity: Double?
}

enum MedicationActionError: LocalizedError, Equatable {
    case notAuthenticated
    case invalidAmount
    case invalidLifetime
    case invalidQuantity
    case futureStartDate
    case insufficientRemainingQuantity
    case medicationNotActive
    case invalidSchedule
    case invalidAlarm
    case futureLogTime

    var errorDescription: String? {
        switch self {
        case .notAuthenticated: String(localized: "Sign in to access medication data.", locale: AppPreferences.localizationLocale)
        case .invalidAmount: String(localized: "Enter an amount greater than zero.", locale: AppPreferences.localizationLocale)
        case .invalidLifetime: String(localized: "In-use lifetime must be zero days or more.", locale: AppPreferences.localizationLocale)
        case .invalidQuantity: String(localized: "Starting quantity must be greater than zero.", locale: AppPreferences.localizationLocale)
        case .futureStartDate: String(localized: "The start date cannot be in the future.", locale: AppPreferences.localizationLocale)
        case .insufficientRemainingQuantity: String(localized: "That amount is greater than the remaining quantity.", locale: AppPreferences.localizationLocale)
        case .medicationNotActive: String(localized: "This medication is no longer active.", locale: AppPreferences.localizationLocale)
        case .invalidSchedule: String(localized: "Choose a valid schedule for this medication.", locale: AppPreferences.localizationLocale)
        case .invalidAlarm: String(localized: "Choose a valid daily or weekly priority reminder.", locale: AppPreferences.localizationLocale)
        case .futureLogTime: String(localized: "A log can’t be recorded for a time in the future.", locale: AppPreferences.localizationLocale)
        }
    }
}

@MainActor
@Observable
final class MedicationStore: AuthenticatedUserDataSession {
    private let repository: any MedicationRepository
    private let catalog: MedicationCatalog
    private let widgetSnapshotWriter: any MedicationWidgetSnapshotWriting
    private let reminderService: any MedicationReminderServicing
    private let alarmService: any MedicationAlarmServicing
    private var ownerID: UUID?
    private var sessionRevision = 0

    private(set) var activeMedications: [MedicationOverview] = []
    private(set) var previousMedications: [MedicationOverview] = []
    private(set) var medicationInstances: [MedicationInstanceOverview] = []
    private(set) var recentLogs: [DoseLog] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    init(
        repository: any MedicationRepository,
        catalog: MedicationCatalog,
        widgetSnapshotWriter: any MedicationWidgetSnapshotWriting = NoopMedicationWidgetSnapshotWriter(),
        reminderService: any MedicationReminderServicing = NoopMedicationReminderService(),
        alarmService: any MedicationAlarmServicing = NoopMedicationAlarmService()
    ) {
        self.repository = repository
        self.catalog = catalog
        self.widgetSnapshotWriter = widgetSnapshotWriter
        self.reminderService = reminderService
        self.alarmService = alarmService
    }

    func activate(userID: UUID) async throws {
        sessionRevision += 1
        let revision = sessionRevision
        widgetSnapshotWriter.clear()
        reminderService.deactivate()
        alarmService.deactivate()
        ownerID = userID
        clearVisibleData()
        isLoading = true
        defer {
            if sessionRevision == revision { isLoading = false }
        }

        do {
            try await reload(ownerID: userID, revision: revision)
        } catch {
            guard sessionRevision == revision, ownerID == userID else { return }
            errorMessage = String(
                localized: "Your medication data could not be loaded.",
                locale: AppPreferences.localizationLocale
            )
            throw error
        }
    }

    func deactivate() {
        sessionRevision += 1
        ownerID = nil
        isLoading = false
        clearVisibleData()
        widgetSnapshotWriter.clear()
        reminderService.deactivate()
        alarmService.deactivate()
    }

    func deleteLocalData(userID: UUID) async throws {
        sessionRevision += 1
        ownerID = nil
        isLoading = false
        clearVisibleData()
        widgetSnapshotWriter.clear()
        reminderService.deactivate()
        alarmService.deactivate()
        try await repository.deleteAllData(ownerID: userID)
    }

    func catalogResults(matching query: String) -> [CatalogMedicationPresentation] {
        catalog.search(query)
    }

    func medication(id: UUID) -> MedicationOverview? {
        activeMedications.first { $0.id == id }
            ?? previousMedications.first { $0.id == id }
    }

    func instance(id: UUID) -> MedicationInstanceOverview? {
        medicationInstances.first { $0.id == id }
    }

    func log(id: UUID) -> DoseLog? {
        recentLogs.first { $0.id == id }
    }

    func load() async {
        guard let ownerID else {
            clearVisibleData()
            return
        }
        let revision = sessionRevision
        isLoading = true
        defer {
            if sessionRevision == revision { isLoading = false }
        }
        do {
            try await reload(ownerID: ownerID, revision: revision)
        } catch {
            guard sessionRevision == revision, self.ownerID == ownerID else { return }
            errorMessage = String(
                localized: "Your medication data could not be loaded.",
                locale: AppPreferences.localizationLocale
            )
        }
    }

    func clearError() {
        errorMessage = nil
    }

    func requestReminderAuthorization() async -> Bool {
        await reminderService.requestAuthorization()
    }

    func requestAlarmAuthorization() async -> MedicationAlarmAuthorizationResult {
        await alarmService.requestAuthorization()
    }

    func refreshNotificationSchedules(now: Date = .now) async {
        guard let ownerID else { return }
        await reminderService.reconcile(
            ownerID: ownerID,
            medications: activeMedications,
            now: now
        )
        let result = await alarmService.reconcile(
            ownerID: ownerID,
            medications: activeMedications
        )
        if !result.isSuccess {
            errorMessage = result.message
        }
    }

    func visual(for presentation: CatalogMedicationPresentation) -> MedicationVisual {
        catalog.visualResolver.visual(for: presentation)
    }

    func visual(for medication: Medication) -> MedicationVisual {
        catalog.visualResolver.visual(for: medication)
    }

    func visual(for instance: Pen) -> MedicationVisual {
        catalog.visualResolver.resolve(
            presentationID: instance.presentationID,
            fallbackCategory: MedicationVisualCategory(deliveryMethod: instance.deliveryMethod)
        )
    }

    func visual(
        presentationID: String?,
        fallbackCategory: MedicationVisualCategory = .medication
    ) -> MedicationVisual {
        catalog.visualResolver.resolve(
            presentationID: presentationID,
            fallbackCategory: fallbackCategory
        )
    }

    func addMedication(_ input: AddMedicationInput, now: Date = .now) async throws {
        let ownerID = try authenticatedOwnerID()
        guard input.defaultAmount.isFinite, input.defaultAmount > 0 else {
            throw MedicationActionError.invalidAmount
        }
        guard input.afterOpeningLifetimeDays.map({ $0 >= 0 }) != false else {
            throw MedicationActionError.invalidLifetime
        }
        guard input.initialQuantity.map({ $0.isFinite && $0 > 0 }) != false else {
            throw MedicationActionError.invalidQuantity
        }
        guard input.openedAt <= now else {
            throw MedicationActionError.futureStartDate
        }
        guard input.schedule?.isValid != false,
              input.usageType != .scheduled || input.schedule != nil,
              input.usageType != .asNeeded || input.schedule == nil,
              !input.reminderEnabled || input.schedule != nil else {
            throw MedicationActionError.invalidSchedule
        }
        guard input.alarm?.isValid != false,
              input.usageType != .asNeeded || input.alarm == nil else {
            throw MedicationActionError.invalidAlarm
        }

        let medicationID = UUID()
        let medication = Medication(
            id: medicationID,
            ownerID: ownerID,
            name: input.product.name,
            usageType: input.usageType,
            deliveryMethod: input.deliveryMethod,
            defaultDose: input.defaultAmount,
            doseUnit: input.product.logUnit,
            schedule: input.schedule,
            reminderEnabled: input.reminderEnabled,
            alarm: input.alarm,
            startedAt: input.openedAt,
            createdAt: now,
            updatedAt: now,
            catalogID: input.product.catalogID,
            presentationID: input.product.presentationID,
            presentationName: input.product.presentation,
            strength: input.product.strength,
            notes: input.notes?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        )

        if input.deliveryMethod.supportsPhysicalInstances {
            let pen = Pen(
                id: UUID(),
                ownerID: ownerID,
                medicationID: medicationID,
                medicationName: medication.name,
                openedAt: input.openedAt,
                printedExpirationDate: input.printedExpirationDate,
                afterOpeningLifetimeDays: input.afterOpeningLifetimeDays,
                defaultDose: medication.defaultDose,
                doseUnit: medication.doseUnit,
                schedule: medication.schedule,
                usageType: medication.usageType,
                lifecycleState: .active,
                endedAt: nil,
                archivedAt: nil,
                createdAt: now,
                updatedAt: now,
                initialQuantity: input.initialQuantity,
                remainingQuantity: input.initialQuantity,
                catalogID: medication.catalogID,
                presentationID: medication.presentationID,
                presentationName: medication.presentationName,
                strength: medication.strength,
                deliveryMethod: medication.deliveryMethod
            )
            try await repository.createMedicationWithFirstPen(
                medication: medication,
                pen: pen,
                ownerID: ownerID
            )
        } else {
            try await repository.createMedication(medication, ownerID: ownerID)
        }
        await load()
    }

    func logUse(
        medicationID: UUID,
        amount: Double,
        timestamp: Date,
        notes: String?
    ) async throws {
        let ownerID = try authenticatedOwnerID()
        guard amount.isFinite, amount > 0 else {
            throw MedicationActionError.invalidAmount
        }
        let now = Date.now
        // A one-minute tolerance absorbs the gap between opening the sheet and saving.
        guard timestamp <= now.addingTimeInterval(60) else {
            throw MedicationActionError.futureLogTime
        }
        guard let overview = activeMedications.first(where: { $0.id == medicationID }) else {
            throw MedicationActionError.medicationNotActive
        }
        let log = DoseLog(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medicationID,
            medicationName: overview.medication.name,
            penID: overview.currentInstance?.id,
            timestamp: timestamp,
            amount: amount,
            unit: overview.medication.doseUnit,
            notes: notes?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
            createdAt: now,
            updatedAt: now
        )
        do {
            try await repository.createDoseLog(log, ownerID: ownerID)
        } catch RepositoryError.insufficientRemainingQuantity {
            throw MedicationActionError.insufficientRemainingQuantity
        } catch RepositoryError.medicationNotActive {
            throw MedicationActionError.medicationNotActive
        }
        await load()
    }

    func updateDoseLog(
        id: UUID,
        timestamp: Date,
        notes: String?,
        now: Date = .now
    ) async throws {
        let ownerID = try authenticatedOwnerID()
        guard timestamp <= now.addingTimeInterval(60) else {
            throw MedicationActionError.futureLogTime
        }
        guard var log = log(id: id), log.ownerID == ownerID else {
            throw RepositoryError.doseLogNotFound
        }
        log.timestamp = timestamp
        log.notes = notes?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        log.updatedAt = now
        try await repository.updateDoseLog(log, ownerID: ownerID)
        await load()
    }

    func finishMedication(id: UUID, at date: Date = .now) async throws {
        let ownerID = try authenticatedOwnerID()
        try await repository.finishMedication(id: id, ownerID: ownerID, at: date)
        await load()
    }

    func finishCurrentInstance(medicationID: UUID, at date: Date = .now) async throws {
        let ownerID = try authenticatedOwnerID()
        guard let overview = activeMedications.first(where: { $0.id == medicationID }) else {
            throw MedicationActionError.medicationNotActive
        }
        if let instance = overview.currentInstance {
            try await repository.markPenFinished(id: instance.id, ownerID: ownerID, at: date)
        } else {
            try await repository.finishMedication(id: medicationID, ownerID: ownerID, at: date)
        }
        await load()
    }

    func deleteArchivedInstance(id: UUID, at date: Date = .now) async throws {
        let ownerID = try authenticatedOwnerID()
        guard instance(id: id)?.instance.lifecycleState == .archived else {
            throw RepositoryError.penNotArchived
        }
        try await repository.deleteArchivedPen(id: id, ownerID: ownerID, at: date)
        await load()
    }

    func updateConfiguration(
        medicationID: UUID,
        input: MedicationConfigurationInput,
        now: Date = .now
    ) async throws {
        let ownerID = try authenticatedOwnerID()
        guard input.defaultAmount.isFinite, input.defaultAmount > 0 else {
            throw MedicationActionError.invalidAmount
        }
        guard input.afterOpeningLifetimeDays.map({ $0 >= 0 }) != false else {
            throw MedicationActionError.invalidLifetime
        }
        guard input.schedule?.isValid != false,
              input.usageType != .scheduled || input.schedule != nil,
              input.usageType != .asNeeded || input.schedule == nil,
              !input.reminderEnabled || input.schedule != nil else {
            throw MedicationActionError.invalidSchedule
        }
        guard input.alarm?.isValid != false,
              input.usageType != .asNeeded || input.alarm == nil else {
            throw MedicationActionError.invalidAlarm
        }
        guard let overview = medication(id: medicationID) else {
            throw MedicationActionError.medicationNotActive
        }

        var medication = overview.medication
        medication.defaultDose = input.defaultAmount
        medication.usageType = input.usageType
        medication.schedule = input.schedule
        medication.reminderEnabled = input.reminderEnabled
        medication.alarm = input.alarm
        medication.notes = input.notes?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        medication.updatedAt = now

        var instance = overview.currentInstance?.lifecycleState == .active
            ? overview.currentInstance
            : nil
        if instance != nil {
            instance?.defaultDose = input.defaultAmount
            instance?.usageType = input.usageType
            instance?.schedule = input.schedule
            instance?.printedExpirationDate = input.printedExpirationDate
            instance?.afterOpeningLifetimeDays = input.afterOpeningLifetimeDays
            instance?.updatedAt = now
        }
        try await repository.updateMedicationConfiguration(
            medication: medication,
            currentInstance: instance,
            ownerID: ownerID
        )
        await load()
    }

    func startReplacement(
        medicationID: UUID,
        input: StartReplacementInput,
        now: Date = .now
    ) async throws {
        let ownerID = try authenticatedOwnerID()
        guard input.openedAt <= now else { throw MedicationActionError.futureStartDate }
        guard input.afterOpeningLifetimeDays.map({ $0 >= 0 }) != false else {
            throw MedicationActionError.invalidLifetime
        }
        guard input.initialQuantity.map({ $0.isFinite && $0 > 0 }) != false else {
            throw MedicationActionError.invalidQuantity
        }
        guard
            let overview = activeMedications.first(where: { $0.id == medicationID }),
            let previous = overview.currentInstance
        else {
            throw MedicationActionError.medicationNotActive
        }
        let medication = overview.medication
        let replacement = Pen(
            id: UUID(),
            ownerID: ownerID,
            medicationID: medication.id,
            medicationName: medication.name,
            openedAt: input.openedAt,
            printedExpirationDate: input.printedExpirationDate,
            afterOpeningLifetimeDays: input.afterOpeningLifetimeDays,
            defaultDose: medication.defaultDose,
            doseUnit: medication.doseUnit,
            schedule: medication.schedule,
            usageType: medication.usageType,
            lifecycleState: .active,
            endedAt: nil,
            archivedAt: nil,
            createdAt: now,
            updatedAt: now,
            initialQuantity: input.initialQuantity,
            remainingQuantity: input.initialQuantity,
            catalogID: previous.catalogID ?? medication.catalogID,
            presentationID: previous.presentationID ?? medication.presentationID,
            presentationName: previous.presentationName ?? medication.presentationName,
            strength: previous.strength ?? medication.strength,
            deliveryMethod: previous.deliveryMethod
        )
        try await repository.startReplacement(replacement, ownerID: ownerID, at: now)
        await load()
    }

    private func authenticatedOwnerID() throws -> UUID {
        guard let ownerID else { throw MedicationActionError.notAuthenticated }
        return ownerID
    }

    private func reload(ownerID: UUID, revision: Int) async throws {
        let overviews = try await repository.medicationOverviews(ownerID: ownerID, asOf: .now)
        let instances = try await repository.medicationInstanceOverviews(ownerID: ownerID, asOf: .now)
        guard sessionRevision == revision, self.ownerID == ownerID else { return }
        activeMedications = overviews.filter { $0.medication.lifecycleState == .active }
        previousMedications = overviews.filter { $0.medication.lifecycleState != .active }
        medicationInstances = instances
        recentLogs = overviews
            .flatMap(\.logs)
            .sorted { $0.timestamp > $1.timestamp }
        errorMessage = nil
        widgetSnapshotWriter.publish(
            MedicationWidgetSnapshotBuilder.makeSnapshot(
                ownerID: ownerID,
                medications: activeMedications,
                visualResolver: catalog.visualResolver
            )
        )
        await reminderService.reconcile(
            ownerID: ownerID,
            medications: activeMedications,
            now: .now
        )
        let alarmResult = await alarmService.reconcile(
            ownerID: ownerID,
            medications: activeMedications
        )
        if !alarmResult.isSuccess {
            errorMessage = alarmResult.message
        }
    }

    private func clearVisibleData() {
        activeMedications = []
        previousMedications = []
        medicationInstances = []
        recentLogs = []
        errorMessage = nil
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
