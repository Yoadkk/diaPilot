import Foundation

enum ExpirationPresentation: Equatable, Sendable {
    case noKnownExpiration
    case daysRemaining(Int)
    case expiresToday
    case expired
}

enum ExpirationPolicy {
    static func effectiveExpiration(
        openedAt: Date,
        printedExpirationDate: Date?,
        afterOpeningLifetimeDays: Int?,
        calendar: Calendar = .current
    ) -> Date? {
        let openedDay = calendar.startOfDay(for: openedAt)
        let afterOpeningDate: Date? = afterOpeningLifetimeDays.flatMap { days -> Date? in
            guard days >= 0 else { return nil }
            return calendar.date(byAdding: .day, value: days, to: openedDay)
        }
        let printedDate = printedExpirationDate.map { calendar.startOfDay(for: $0) }

        return switch (afterOpeningDate, printedDate) {
        case let (afterOpening?, printed?): min(afterOpening, printed)
        case let (afterOpening?, nil): afterOpening
        case let (nil, printed?): printed
        case (nil, nil): nil
        }
    }

    static func effectiveExpiration(for pen: Pen, calendar: Calendar = .current) -> Date? {
        effectiveExpiration(
            openedAt: pen.openedAt,
            printedExpirationDate: pen.printedExpirationDate,
            afterOpeningLifetimeDays: pen.afterOpeningLifetimeDays,
            calendar: calendar
        )
    }

    static func daysRemaining(
        until expirationDate: Date,
        from date: Date,
        calendar: Calendar = .current
    ) -> Int {
        let start = calendar.startOfDay(for: date)
        let expiration = calendar.startOfDay(for: expirationDate)
        return calendar.dateComponents([.day], from: start, to: expiration).day ?? 0
    }

    static func isExpired(
        expirationDate: Date,
        on date: Date,
        calendar: Calendar = .current
    ) -> Bool {
        daysRemaining(until: expirationDate, from: date, calendar: calendar) < 0
    }

    static func isExpired(
        for pen: Pen,
        on date: Date,
        calendar: Calendar = .current
    ) -> Bool {
        guard let expirationDate = effectiveExpiration(for: pen, calendar: calendar) else {
            return false
        }
        return isExpired(expirationDate: expirationDate, on: date, calendar: calendar)
    }

    static func presentation(
        for pen: Pen,
        on date: Date,
        calendar: Calendar = .current
    ) -> ExpirationPresentation {
        guard let expirationDate = effectiveExpiration(for: pen, calendar: calendar) else {
            return .noKnownExpiration
        }

        let remaining = daysRemaining(
            until: expirationDate,
            from: date,
            calendar: calendar
        )
        return switch remaining {
        case ..<0: .expired
        case 0: .expiresToday
        default: .daysRemaining(remaining)
        }
    }

    static func progress(
        for pen: Pen,
        on date: Date,
        calendar: Calendar = .current
    ) -> Double? {
        guard let expirationDate = effectiveExpiration(for: pen, calendar: calendar) else {
            return nil
        }
        let openedDay = calendar.startOfDay(for: pen.openedAt)
        let currentDay = calendar.startOfDay(for: date)
        let expirationDay = calendar.startOfDay(for: expirationDate)
        let totalDays = calendar.dateComponents([.day], from: openedDay, to: expirationDay).day ?? 0
        guard totalDays > 0 else { return currentDay >= expirationDay ? 1 : 0 }
        let elapsedDays = calendar.dateComponents([.day], from: openedDay, to: currentDay).day ?? 0
        return min(max(Double(elapsedDays) / Double(totalDays), 0), 1)
    }
}
