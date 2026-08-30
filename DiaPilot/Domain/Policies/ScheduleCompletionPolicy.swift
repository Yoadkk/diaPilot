import Foundation

enum ScheduleCompletionPolicy {
    static func completion(
        schedule: MedicationSchedule?,
        logs: [DoseLog],
        on date: Date,
        calendar: Calendar = .current
    ) -> ScheduleCompletion {
        guard let schedule else { return .notConfigured }

        let expected: Int
        switch schedule.frequency {
        case .daily:
            expected = schedule.minutesOfDay.count
        case .weekly:
            guard schedule.weekday == calendar.component(.weekday, from: date) else {
                return .notExpectedToday
            }
            expected = schedule.minutesOfDay.count
        }

        let completed = logs.lazy.filter { calendar.isDate($0.timestamp, inSameDayAs: date) }.count
        return .progress(completed: min(completed, expected), expected: expected)
    }
}
