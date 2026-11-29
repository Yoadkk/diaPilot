import SwiftUI

struct HomeView: View {
    let store: MedicationStore
    @State private var presentedSheet: HomeSheet?
    @State private var presentsQuickAdd = false
    @State private var pendingQuickAddSheet: HomeSheet?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 20) {
                    HomeHeader { presentsQuickAdd = true }

                    if store.activeMedications.isEmpty {
                        EmptyMedicationView { presentedSheet = .add }
                    } else {
                        ActiveMedicationSection(
                            medications: store.activeMedications,
                            visualForMedication: store.visual(for:),
                            logAction: { presentedSheet = .log($0) }
                        )
                        MedicationReadinessCard(medications: store.activeMedications)
                    }

                    if !store.recentLogs.isEmpty {
                        RecentActivitySection(logs: Array(store.recentLogs.prefix(3)))
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 32)
            }
            .background(DiaPilotStyle.appBackground)
            .navigationDestination(for: UUID.self) { id in
                MedicationDetailView(medicationID: id, store: store)
            }
            .overlay {
                if store.isLoading && store.activeMedications.isEmpty {
                    ProgressView("Loading medications")
                }
            }
            .refreshable { await store.load() }
            .task { await store.load() }
            .sheet(item: $presentedSheet) { sheet in
                switch sheet {
                case .add:
                    AddMedicationFlow(store: store)
                case let .log(id):
                    LogUseView(medicationID: id, store: store)
                case .chooseLog:
                    ChooseMedicationToLogView(store: store)
                }
            }
            .sheet(isPresented: $presentsQuickAdd, onDismiss: presentPendingQuickAddSheet) {
                QuickAddSheet(
                    canAddLog: !loggableMedications.isEmpty,
                    addMedication: {
                        pendingQuickAddSheet = .add
                        presentsQuickAdd = false
                    },
                    addLog: {
                        pendingQuickAddSheet = quickLogSheet
                        presentsQuickAdd = false
                    },
                    dismiss: { presentsQuickAdd = false }
                )
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
            }
            .alert("Medication attention needed", isPresented: loadErrorIsPresented) {
                Button("Try Again") { Task { await store.load() } }
                Button("Dismiss", role: .cancel) { store.clearError() }
            } message: {
                Text(
                    store.errorMessage
                        ?? String(localized: "Please try again.", locale: AppPreferences.localizationLocale)
                )
            }
        }
    }

    private var loggableMedications: [MedicationOverview] {
        store.activeMedications.filter { $0.currentInstance?.lifecycleState != .finished }
    }

    private var quickLogSheet: HomeSheet {
        loggableMedications.only.map { .log($0.id) } ?? .chooseLog
    }

    private func presentPendingQuickAddSheet() {
        guard let pendingQuickAddSheet else { return }
        self.pendingQuickAddSheet = nil
        presentedSheet = pendingQuickAddSheet
    }

    private var loadErrorIsPresented: Binding<Bool> {
        Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.clearError() } }
        )
    }
}

private struct QuickAddSheet: View {
    let canAddLog: Bool
    let addMedication: () -> Void
    let addLog: () -> Void
    let dismiss: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    quickAddButton(
                        title: "Add Medication or Device",
                        subtitle: "Set up a medication, pen, or package.",
                        systemImage: "cross.case.fill",
                        identifier: "quick-add-medication",
                        action: addMedication
                    )
                    quickAddButton(
                        title: "Add Medication Log",
                        subtitle: canAddLog
                            ? "Record a dose or medication use."
                            : "Add a medication before recording a log.",
                        systemImage: "list.clipboard.fill",
                        identifier: "quick-add-log",
                        action: addLog
                    )
                    .disabled(!canAddLog)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(DiaPilotStyle.appBackground)
            .navigationTitle("Quick Add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: dismiss)
                        .accessibilityIdentifier("quick-add-done")
                }
            }
        }
        .accessibilityIdentifier("quick-add-sheet")
    }

    private func quickAddButton(
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        systemImage: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(DiaPilotStyle.appPrimary, in: .rect(cornerRadius: 11))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 5)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

private enum HomeSheet: Identifiable {
    case add
    case log(UUID)
    case chooseLog

    var id: String {
        switch self {
        case .add: "add"
        case let .log(id): "log-\(id)"
        case .chooseLog: "choose-log"
        }
    }
}

private struct HomeHeader: View {
    let addAction: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(AppBrand.name)
                    .font(.largeTitle.bold())
                Text("Stay on track. Live your life.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Button(action: addAction) {
                Image(systemName: "plus")
                    .font(.title2.weight(.medium))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(DiaPilotStyle.appPrimary, in: .circle)
                    .shadow(color: DiaPilotStyle.appPrimary.opacity(0.24), radius: 10, y: 5)
            }
            .accessibilityLabel("Quick Add")
            .accessibilityHint("Add a medication or medication log")
            .accessibilityIdentifier("home-quick-add")
        }
        .padding(.top, 4)
    }
}

private extension Collection {
    var only: Element? { count == 1 ? first : nil }
}

private struct ActiveMedicationSection: View {
    let medications: [MedicationOverview]
    let visualForMedication: (Medication) -> MedicationVisual
    let logAction: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("My Medications")
                .font(.title3.bold())
            ForEach(medications) { medication in
                MedicationCard(
                    item: medication,
                    visual: visualForMedication(medication.medication),
                    logAction: logAction
                )
            }
        }
    }
}

private struct EmptyMedicationView: View {
    let addAction: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            MedicationDeviceImage(
                visual: MedicationVisual(
                    presentationID: nil,
                    status: .unmapped,
                    assetName: nil,
                    category: .pen,
                    fallbackReason: .unmapped
                )
            )
                .frame(width: 142, height: 78)
            VStack(spacing: 5) {
                Text("Add your current medication")
                    .font(.title3.bold())
                Text("Choose it from the catalog, then logging takes only a few taps.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
            Button("Add Medication", systemImage: "plus", action: addAction)
                .buttonStyle(.borderedProminent)
                .tint(DiaPilotStyle.appPrimary)
                .controlSize(.large)
                .accessibilityIdentifier("empty-add-medication")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .padding(.horizontal, 22)
        .diaPilotCard(cornerRadius: 22)
        .accessibilityElement(children: .contain)
    }
}

private struct MedicationReadinessCard: View {
    let medications: [MedicationOverview]

    private var scheduled: [MedicationOverview] {
        medications.filter {
            if case .progress = $0.completion { return true }
            return false
        }
    }

    private var completedCount: Int {
        scheduled.filter { $0.completion.isComplete }.count
    }

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: statusIcon)
                .font(.title3.bold())
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(statusColor, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(15)
        .background(statusColor.opacity(0.07), in: .rect(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(statusColor.opacity(0.12), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private var allComplete: Bool { !scheduled.isEmpty && completedCount == scheduled.count }
    private var title: String {
        if scheduled.isEmpty {
            return String(localized: "Logging is ready", locale: AppPreferences.localizationLocale)
        }
        if allComplete {
            return String(localized: "All set!", locale: AppPreferences.localizationLocale)
        }
        return String(localized: "Today’s plan", locale: AppPreferences.localizationLocale)
    }
    private var message: String {
        if scheduled.isEmpty {
            return String(
                localized: "No tracking schedule configured. Log only what you report.",
                locale: AppPreferences.localizationLocale
            )
        }
        if allComplete {
            return String(
                localized: "All of today’s planned logs are recorded.",
                locale: AppPreferences.localizationLocale
            )
        }
        let remaining = scheduled.count - completedCount
        if remaining == 1 {
            return String(localized: "1 medication plan still in progress.", locale: AppPreferences.localizationLocale)
        }
        return String(
            localized: "\(remaining) medication plans still in progress.",
            locale: AppPreferences.localizationLocale
        )
    }
    private var statusIcon: String { allComplete ? "checkmark" : "list.clipboard.fill" }
    private var statusColor: Color { allComplete ? DiaPilotStyle.appPrimary : DiaPilotStyle.appAccent }
}

private struct RecentActivitySection: View {
    let logs: [DoseLog]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Recent Activity")
                .font(.title3.bold())
            VStack(spacing: 0) {
                ForEach(logs) { log in
                    DoseLogRow(log: log)
                    if log.id != logs.last?.id { Divider().padding(.leading, 44) }
                }
            }
            .padding(.horizontal, 14)
            .diaPilotCard(cornerRadius: 18)
        }
    }
}
