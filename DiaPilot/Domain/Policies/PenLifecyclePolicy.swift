import Foundation

enum PenLifecycleError: Error, Equatable {
    case ownerMismatch
    case medicationMismatch
    case replacementIsNotActive
    case activePenAlreadyExists
    case invalidTransition(from: PenLifecycleState, to: PenLifecycleState)
}

enum PenLifecyclePolicy {
    static func markingFinished(_ pen: Pen, at date: Date) throws -> Pen {
        guard pen.lifecycleState == .active else {
            throw PenLifecycleError.invalidTransition(
                from: pen.lifecycleState,
                to: .finished
            )
        }

        var updated = pen
        updated.lifecycleState = .finished
        updated.endedAt = date
        updated.updatedAt = date
        return updated
    }

    /// Applies the atomic domain transition used when a user opens a replacement.
    /// Existing finished or active-but-derived-expired pens for the medication are archived.
    static func startingReplacement(
        _ replacement: Pen,
        among existingPens: [Pen],
        at date: Date,
        calendar: Calendar = .current
    ) throws -> [Pen] {
        guard replacement.lifecycleState == .active else {
            throw PenLifecycleError.replacementIsNotActive
        }

        for pen in existingPens where pen.medicationID == replacement.medicationID {
            guard pen.ownerID == replacement.ownerID else {
                throw PenLifecycleError.ownerMismatch
            }
            if
                pen.lifecycleState == .active,
                !ExpirationPolicy.isExpired(for: pen, on: date, calendar: calendar)
            {
                throw PenLifecycleError.activePenAlreadyExists
            }
        }

        let transitioned = existingPens.map { pen -> Pen in
            let isDerivedExpired = pen.lifecycleState == .active
                && ExpirationPolicy.isExpired(for: pen, on: date, calendar: calendar)
            guard
                pen.ownerID == replacement.ownerID,
                pen.medicationID == replacement.medicationID,
                pen.lifecycleState == .finished || isDerivedExpired
            else {
                return pen
            }

            var archived = pen
            archived.lifecycleState = .archived
            archived.archivedAt = date
            archived.updatedAt = date
            return archived
        }

        return transitioned + [replacement]
    }
}
