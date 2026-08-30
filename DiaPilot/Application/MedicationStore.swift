import Foundation
import Observation

struct AddMedicationInput: Sendable {
    let product: CatalogMedicationPresentation
    let deliveryMethod: DeliveryMethod
    let defaultAmount: Double
    let openedAt: Date
    let printedExpirationDate: Date?
    let afterOpeningLifetimeDays: Int?
    let initialQuantity: Double?
    let schedule: MedicationSchedule?
}

enum MedicationActionError: LocalizedError, Equatable {
    case invalidAmount
    case invalidLifetime
    case invalidQuantity
    case futureStartDate
    case insufficientRemainingQuantity
    case medicationNotActive

    var errorDescription: String? {
        switch self {
        case .invalidAmount: "Enter an amount greater than zero."
        case .invalidLifetime: "In-use lifetime must be zero days or more."
        case .invalidQuantity: "Starting quantity must be greater than zero."
        case .futureStartDate: "The start date cannot be in the future."
        case .insufficientRemainingQuantity: "That amount is greater than the remaining quantity."
        case .medicationNotActive: "This medication is no longer active."
        }
    }
}

@MainActor
@Observable
final class MedicationStore {
    private let repository: any MedicationRepository
    private let ownerID: UUID
    private let catalog: MedicationCatalog

    private(set) var activeMedications: [MedicationOverview] = []
    private(set) var previousMedications: [MedicationOverview] = []
    private(set) var recentLogs: [DoseLog] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?

    init(
        repository: any MedicationRepository,
        ownerID: UUID,
        catalog: MedicationCatalog
    ) {
        self.repository = repository
        self.ownerID = ownerID
        self.catalog = catalog
    }

    func catalogResults(matching query: String) -> [CatalogMedicationPresentation] {
        catalog.search(query)
    }

    func medication(id: UUID) -> MedicationOverview? {
        activeMedications.first { $0.id == id }
            ?? previousMedications.first { $0.id == id }
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let overviews = try await repository.medicationOverviews(ownerID: ownerID, asOf: .now)
            activeMedications = overviews.filter { $0.medication.lifecycleState == .active }
            previousMedications = overviews.filter { $0.medication.lifecycleState == .finished }
            recentLogs = overviews
                .flatMap(\.logs)
                .sorted { $0.timestamp > $1.timestamp }
            errorMessage = nil
        } catch {
            errorMessage = "Your medication data could not be loaded."
        }
    }

    func clearError() {
        errorMessage = nil
    }

    func visual(for presentation: CatalogMedicationPresentation) -> MedicationVisual {
        catalog.visualResolver.visual(for: presentation)
    }

    func visual(for medication: Medication) -> MedicationVisual {
        catalog.visualResolver.visual(for: medication)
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

        let medicationID = UUID()
        let medication = Medication(
            id: medicationID,
            ownerID: ownerID,
            name: input.product.name,
            usageType: input.schedule == nil ? .other : .scheduled,
            deliveryMethod: input.deliveryMethod,
            defaultDose: input.defaultAmount,
            doseUnit: input.product.logUnit,
            schedule: input.schedule,
            startedAt: input.openedAt,
            createdAt: now,
            updatedAt: now,
            catalogID: input.product.catalogID,
            presentationID: input.product.presentationID,
            presentationName: input.product.presentation,
            strength: input.product.strength
        )

        if input.deliveryMethod == .pen {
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
                remainingQuantity: input.initialQuantity
            )
            try await repository.createMedicationWithFirstPen(medication: medication, pen: pen)
        } else {
            try await repository.createMedication(medication)
        }
        await load()
    }

    func logUse(
        medicationID: UUID,
        amount: Double,
        timestamp: Date,
        notes: String?
    ) async throws {
        guard amount.isFinite, amount > 0 else {
            throw MedicationActionError.invalidAmount
        }
        guard let overview = activeMedications.first(where: { $0.id == medicationID }) else {
            throw RepositoryError.medicationNotActive
        }
        let now = Date.now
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
            try await repository.createDoseLog(log)
        } catch RepositoryError.insufficientRemainingQuantity {
            throw MedicationActionError.insufficientRemainingQuantity
        } catch RepositoryError.medicationNotActive {
            throw MedicationActionError.medicationNotActive
        }
        await load()
    }

    func finishMedication(id: UUID, at date: Date = .now) async throws {
        try await repository.finishMedication(id: id, ownerID: ownerID, at: date)
        await load()
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
