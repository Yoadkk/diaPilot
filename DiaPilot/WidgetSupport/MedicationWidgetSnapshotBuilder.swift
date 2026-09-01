import Foundation

enum MedicationWidgetSnapshotBuilder {
    static func makeSnapshot(
        ownerID: UUID,
        medications: [MedicationOverview],
        visualResolver: MedicationVisualResolver,
        generatedAt: Date = .now,
        calendar: Calendar = .current
    ) -> MedicationWidgetSnapshot {
        let orderedMedications = ordered(medications.filter {
            $0.medication.lifecycleState == .active && $0.medication.ownerID == ownerID
        })
        let validUntil = generatedAt.addingTimeInterval(7 * 24 * 60 * 60)
        let items = orderedMedications.map { overview in
            let visual = visualResolver.visual(for: overview.medication)
            return MedicationWidgetItem(
                medicationID: overview.id,
                displayName: overview.medication.name,
                presentationID: overview.medication.presentationID,
                assetName: visual.usesApprovedAsset ? visual.assetName : nil,
                fallbackCategory: widgetCategory(for: visual.category),
                currentItemFinished: overview.currentInstance?.lifecycleState == .finished,
                isLoggable: overview.currentInstance?.lifecycleState != .finished,
                expirationTimeline: expirationTimeline(
                    for: overview,
                    generatedAt: generatedAt,
                    calendar: calendar
                ),
                routine: overview.medication.schedule.flatMap(widgetRoutine(from:))
            )
        }
        return MedicationWidgetSnapshot(
            ownerID: ownerID,
            generatedAt: generatedAt,
            validUntil: validUntil,
            medications: items
        )
    }

    /// Existing home data is alphabetical. Widgets first surface an active medication
    /// whose current physical item is finished, then the soonest existing expiration,
    /// then use name and UUID as stable tie-breakers.
    static func ordered(_ medications: [MedicationOverview]) -> [MedicationOverview] {
        medications.sorted { lhs, rhs in
            let lhsFinished = lhs.currentInstance?.lifecycleState == .finished
            let rhsFinished = rhs.currentInstance?.lifecycleState == .finished
            if lhsFinished != rhsFinished { return lhsFinished }

            switch (lhs.effectiveExpirationDate, rhs.effectiveExpirationDate) {
            case let (lhsDate?, rhsDate?) where lhsDate != rhsDate:
                return lhsDate < rhsDate
            case (_?, nil):
                return true
            case (nil, _?):
                return false
            default:
                let comparison = lhs.medication.name.localizedCaseInsensitiveCompare(rhs.medication.name)
                if comparison != .orderedSame { return comparison == .orderedAscending }
                return lhs.id.uuidString < rhs.id.uuidString
            }
        }
    }

    private static func expirationTimeline(
        for overview: MedicationOverview,
        generatedAt: Date,
        calendar: Calendar
    ) -> [MedicationWidgetExpirationPoint] {
        guard let instance = overview.currentInstance else {
            return [
                MedicationWidgetExpirationPoint(
                    effectiveFrom: generatedAt,
                    presentation: map(overview.expirationPresentation)
                )
            ]
        }

        let firstDay = calendar.startOfDay(for: generatedAt)
        var points: [MedicationWidgetExpirationPoint] = []
        for offset in 0...8 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: firstDay) else { continue }
            let effectiveFrom = offset == 0 ? generatedAt : day
            let presentation = map(
                ExpirationPolicy.presentation(for: instance, on: day, calendar: calendar)
            )
            if points.last?.presentation != presentation {
                points.append(
                    MedicationWidgetExpirationPoint(
                        effectiveFrom: effectiveFrom,
                        presentation: presentation
                    )
                )
            }
        }
        return points
    }

    private static func map(_ presentation: ExpirationPresentation) -> MedicationWidgetExpiration {
        switch presentation {
        case .noKnownExpiration: .unknown
        case let .daysRemaining(days): .daysRemaining(days)
        case .expiresToday: .expiresToday
        case .expired: .expired
        }
    }

    private static func widgetCategory(
        for category: MedicationVisualCategory
    ) -> MedicationWidgetArtworkCategory {
        switch category {
        case .pen: .pen
        case .injectable: .injectable
        case .inhaled: .inhaled
        case .infusion: .infusion
        case .pump: .pump
        case .oral: .oral
        case .medication: .medication
        }
    }

    private static func widgetRoutine(from schedule: MedicationSchedule) -> MedicationWidgetRoutine? {
        guard let minutes = schedule.minutesOfDay.sorted().first else { return nil }
        return MedicationWidgetRoutine(
            frequency: schedule.frequency == .daily ? .daily : .weekly,
            minutesOfDay: minutes,
            weekday: schedule.weekday
        )
    }
}
