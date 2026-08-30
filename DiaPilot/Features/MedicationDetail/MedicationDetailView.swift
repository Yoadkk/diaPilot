import SwiftUI

struct MedicationDetailView: View {
    let medicationID: UUID
    let store: MedicationStore
    @State private var presentsLog = false
    @State private var confirmsFinish = false
    @State private var isFinishing = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let item = store.medication(id: medicationID) {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        MedicationDetailHero(
                            item: item,
                            visual: store.visual(for: item.medication)
                        )
                        MedicationLifetimeCard(item: item)
                        MedicationSecondaryFacts(item: item)
                        MedicationLogHistory(logs: item.logs)
                        if item.medication.lifecycleState == .active {
                            Button(role: .destructive) {
                                confirmsFinish = true
                            } label: {
                                Text("Finish Medication")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .tint(.red)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 3)
                            .accessibilityIdentifier("finish-medication")
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 24)
                }
                .background(DiaPilotStyle.canvas)
                .navigationTitle(item.medication.name)
                .navigationBarTitleDisplayMode(.inline)
                .overlay { if isFinishing { ProgressView("Finishing medication") } }
                .safeAreaInset(edge: .bottom) {
                    if item.medication.lifecycleState == .active {
                        Button { presentsLog = true } label: {
                            Text("Log dose")
                                .frame(maxWidth: .infinity)
                        }
                            .buttonStyle(.borderedProminent)
                            .tint(DiaPilotStyle.teal)
                            .controlSize(.large)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 18)
                            .padding(.top, 10)
                            .padding(.bottom, 6)
                            .background(.ultraThinMaterial)
                            .accessibilityIdentifier("detail-log-use")
                    }
                }
                .sheet(isPresented: $presentsLog) {
                    LogUseView(medicationID: medicationID, store: store)
                }
                .confirmationDialog(
                    "Finish this medication?",
                    isPresented: $confirmsFinish,
                    titleVisibility: .visible
                ) {
                    Button("Finish Medication", role: .destructive) {
                        Task { await finish() }
                    }
                    Button("Cancel", role: .cancel) { }
                } message: {
                    Text("It will move to Previous Medications. Its dates and logs will be preserved.")
                }
            } else {
                ContentUnavailableView(
                    "Medication unavailable",
                    systemImage: "cross.case",
                    description: Text("This medication could not be loaded.")
                )
            }
        }
        .alert("Action failed", isPresented: errorIsPresented) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "Please try again.")
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    private func finish() async {
        isFinishing = true
        defer { isFinishing = false }
        do {
            try await store.finishMedication(id: medicationID)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription
                ?? "The medication could not be finished."
        }
    }
}

private struct MedicationDetailHero: View {
    let item: MedicationOverview
    let visual: MedicationVisual

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.medication.name)
                    .font(.title.bold())
                    .lineLimit(3)
                Text(item.medication.presentationName ?? item.medication.deliveryMethod.displayName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                if let strength = item.medication.strength, !strength.isEmpty {
                    Text(strength)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            MedicationDeviceImage(visual: visual)
                .frame(height: 112)
            if item.medication.lifecycleState == .finished {
                Label("Finished", systemImage: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            } else {
                ScheduleCompletionLabel(completion: item.completion)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MedicationLifetimeCard: View {
    let item: MedicationOverview

    var body: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 0) {
                LifetimeMetric(title: startTitle, value: startValue, icon: "calendar")
                Divider().frame(height: 60)
                LifetimeMetric(
                    title: "Days left",
                    value: item.expirationPresentation.conciseText,
                    icon: "hourglass",
                    accent: item.expirationPresentation.statusColor
                )
                Divider().frame(height: 60)
                LifetimeMetric(title: "Expires on", value: expirationValue, icon: "calendar.badge.clock")
            }
            if let progress = item.expirationProgress {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: progress)
                        .tint(item.expirationPresentation.statusColor)
                    Text("\(progress, format: .percent.precision(.fractionLength(0))) of the tracked in-use window")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(14)
        .diaPilotCard(cornerRadius: 18)
        .accessibilityElement(children: .contain)
    }

    private var startTitle: String { item.currentInstance == nil ? "Started" : "Opened on" }
    private var startValue: String {
        let date = item.currentInstance?.openedAt ?? item.medication.startedAt ?? item.medication.createdAt
        return date.formatted(.dateTime.month(.abbreviated).day().year())
    }
    private var expirationValue: String {
        item.effectiveExpirationDate?.formatted(.dateTime.month(.abbreviated).day().year()) ?? "Unknown"
    }
}

private struct LifetimeMetric: View {
    let title: String
    let value: String
    let icon: String
    var accent: Color = .primary

    var body: some View {
        VStack(spacing: 5) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(accent)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.72)
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct MedicationSecondaryFacts: View {
    let item: MedicationOverview

    var body: some View {
        VStack(spacing: 0) {
            DetailFactRow(label: "Method", value: item.medication.deliveryMethod.displayName)
            if let remaining = item.currentInstance?.remainingQuantity {
                Divider()
                DetailFactRow(
                    label: "Remaining",
                    value: "\(remaining.formatted(.number.precision(.fractionLength(0...2)))) \(item.medication.doseUnit.displayName)"
                )
            }
            if let endedAt = item.medication.endedAt {
                Divider()
                DetailFactRow(label: "Finished", date: endedAt)
            }
        }
        .padding(.horizontal, 15)
        .diaPilotCard(cornerRadius: 18)
    }
}

private struct DetailFactRow: View {
    let label: String
    let value: String?
    let date: Date?

    init(label: String, value: String) {
        self.label = label
        self.value = value
        date = nil
    }

    init(label: String, date: Date) {
        self.label = label
        value = nil
        self.date = date
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
            Spacer(minLength: 12)
            if let value {
                Text(value)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            } else if let date {
                Text(date, format: .dateTime.month(.abbreviated).day().year())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 13)
        .accessibilityElement(children: .combine)
    }
}

private struct MedicationLogHistory: View {
    let logs: [DoseLog]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Dose log")
                    .font(.title3.bold())
                Spacer()
                Text("\(logs.count) log\(logs.count == 1 ? "" : "s")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if logs.isEmpty {
                ContentUnavailableView(
                    "No logs yet",
                    systemImage: "list.bullet.clipboard",
                    description: Text("Recorded use will appear here.")
                )
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .diaPilotCard(cornerRadius: 18)
            } else {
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
}
