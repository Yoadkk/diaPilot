import SwiftUI

struct MedicationCard: View {
    let item: MedicationOverview
    let visual: MedicationVisual
    let logAction: (UUID) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 12) {
            NavigationLink(value: item.id) {
                Group {
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 12) {
                            MedicationDeviceImage(visual: visual, prominence: .homeCard)
                                .frame(maxWidth: .infinity)
                                .frame(height: 124)
                            HStack(alignment: .top, spacing: 12) {
                                medicationIdentity
                                Spacer(minLength: 4)
                                medicationStatus
                            }
                        }
                    } else {
                        HStack(alignment: .center, spacing: 12) {
                            MedicationDeviceImage(visual: visual, prominence: .homeCard)
                                .frame(width: 124, height: 94)
                            medicationIdentity
                            Spacer(minLength: 4)
                            medicationStatus
                        }
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("medication-card-\(item.id)")

            if let progress = item.expirationProgress {
                ProgressView(value: progress)
                    .tint(item.expirationPresentation.statusColor)
                    .accessibilityLabel("Medication lifetime used")
                    .accessibilityValue(Text(progress, format: .percent))
            }

            HStack(spacing: 10) {
                Text(expirationFooter)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Spacer(minLength: 4)
                if canLog {
                    Button {
                        logAction(item.id)
                    } label: {
                        Label("Log", systemImage: "plus.circle.fill")
                    }
                    .buttonStyle(.dp(.tertiary, size: .compact, fullWidth: false))
                    .frame(minHeight: 44)
                    .accessibilityHint("Records an amount for \(item.medication.name)")
                    .accessibilityIdentifier("log-use-button-\(item.id)")
                }
            }
            if canLog {
                ScheduleCompletionLabel(completion: item.completion)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Label("Ready to start another", systemImage: "arrow.clockwise")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(DPSpacing.l)
        .diaPilotCard(cornerRadius: DPRadius.l)
    }

    private var medicationIdentity: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.medication.name)
                .font(DPFont.cardTitle)
                .foregroundStyle(DPColor.textPrimary)
                .lineLimit(2)
            HStack(spacing: DPSpacing.xs) {
                DoseAmountText(amount: item.medication.defaultDose, unit: item.medication.doseUnit)
                if let schedule = item.medication.schedule, item.medication.usageType == .scheduled {
                    Text("· \(schedule.summary)")
                        .font(DPFont.micro)
                        .foregroundStyle(DPColor.textSecondary)
                        .lineLimit(1)
                }
            }
            Text(item.medication.presentationName ?? item.medication.deliveryMethod.displayName)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Text(startedText)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .layoutPriority(1)
    }

    @ViewBuilder
    private var medicationStatus: some View {
        if item.currentInstance?.lifecycleState == .finished {
            Text("Finished")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(.secondary.opacity(0.08), in: .capsule)
        } else {
            ExpirationBadge(presentation: item.expirationPresentation)
        }
    }

    private var startedText: String {
        if let openedAt = item.currentInstance?.openedAt {
            let date = openedAt.formatted(
                .dateTime.month(.abbreviated).day().year().locale(AppPreferences.localizationLocale)
            )
            return String(localized: "Opened \(date)", locale: AppPreferences.localizationLocale)
        }
        let date = item.medication.startedAt ?? item.medication.createdAt
        let formatted = date.formatted(
            .dateTime.month(.abbreviated).day().year().locale(AppPreferences.localizationLocale)
        )
        return String(localized: "Started \(formatted)", locale: AppPreferences.localizationLocale)
    }

    private var expirationFooter: String {
        if let endedAt = item.currentInstance?.endedAt, item.currentInstance?.lifecycleState == .finished {
            let date = endedAt.formatted(
                .dateTime.month(.abbreviated).day().year().locale(AppPreferences.localizationLocale)
            )
            return String(localized: "Finished \(date)", locale: AppPreferences.localizationLocale)
        }
        guard let date = item.effectiveExpirationDate else {
            return String(localized: "No expiration date entered", locale: AppPreferences.localizationLocale)
        }
        let formatted = date.formatted(
            .dateTime.month(.abbreviated).day().year().locale(AppPreferences.localizationLocale)
        )
        return String(localized: "Expires \(formatted)", locale: AppPreferences.localizationLocale)
    }

    private var canLog: Bool {
        item.medication.lifecycleState == .active
            && item.currentInstance?.lifecycleState != .finished
    }
}

private struct ExpirationBadge: View {
    let presentation: ExpirationPresentation

    var body: some View {
        VStack(spacing: 1) {
            Text(presentation.conciseText)
                .font(.title3.bold())
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            if case .daysRemaining = presentation {
                Text("days left")
                    .font(.caption2)
            }
        }
        .foregroundStyle(presentation.statusColor)
        .frame(minWidth: 50, minHeight: 48)
        .padding(.horizontal, 6)
        .background(presentation.statusColor.opacity(0.08), in: .rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .stroke(presentation.statusColor.opacity(0.18), lineWidth: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Expiration: \(presentation.fullText)")
    }
}

struct ScheduleCompletionLabel: View {
    let completion: ScheduleCompletion

    var body: some View {
        Group {
            switch completion {
            case .notConfigured:
                EmptyView()
            case .notExpectedToday:
                Label("No planned log today", systemImage: "calendar.badge.checkmark")
                    .foregroundStyle(.secondary)
            case let .progress(completed, expected):
                Label(
                    completed >= expected ? "Planned logs complete" : "\(completed) of \(expected) planned logs",
                    systemImage: completed >= expected ? "checkmark.circle.fill" : "circle.dotted"
                )
                .foregroundStyle(completed >= expected ? DiaPilotStyle.appPrimary : .secondary)
            }
        }
        .font(.caption.weight(.medium))
    }
}

struct ExpirationLabel: View {
    let presentation: ExpirationPresentation

    var body: some View {
        Label(presentation.fullText, systemImage: systemImage)
            .foregroundStyle(presentation.statusColor)
            .accessibilityLabel("Expiration: \(presentation.fullText)")
    }

    private var systemImage: String {
        switch presentation {
        case .noKnownExpiration: "questionmark.circle"
        case .daysRemaining: "hourglass"
        case .expiresToday: "exclamationmark.circle.fill"
        case .expired: "xmark.octagon.fill"
        }
    }
}

struct DoseLogRow: View {
    let log: DoseLog

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark")
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(DiaPilotStyle.appPrimary, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(log.medicationName)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(log.timestamp, format: .dateTime.month(.abbreviated).day().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let notes = log.notes, !notes.isEmpty {
                    Text("“\(notes)”")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            Text("\(log.amount, format: .number.precision(.fractionLength(0...2))) \(log.unit.displayName)")
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}
