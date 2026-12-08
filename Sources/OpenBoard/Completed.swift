import Foundation
import OpenBoardCore

/// What the Completed page shows: a stretch of days, one project or all, and which end comes first.
struct CompletedFilter {
    enum Span: CaseIterable {
        case today, yesterday, week, month, thisMonth, all, day, period

        var title: String {
            switch self {
            case .today: "Today"
            case .yesterday: "Yesterday"
            case .week: "Last 7 days"
            case .month: "Last 30 days"
            case .thisMonth: "This month"
            case .all: "All time"
            case .day: "Day"
            case .period: "Period"
            }
        }
    }

    var span = Span.week
    var day: Date
    var from: Date
    var to: Date
    var projectID: String?
    var newestFirst = true

    init(now: Date = .now) {
        day = now
        from = Calendar.current.date(byAdding: .day, value: -6, to: now) ?? now
        to = now
    }
}

enum Completed {
    /// The finished tasks of the filter's days and project, a group for each day something was finished.
    static func groups(_ tasks: [TaskItem], filter: CompletedFilter, now: Date = .now,
                       calendar: Calendar = .current) -> [(day: Date, tasks: [TaskItem])] {
        let days = range(of: filter, now: now, calendar: calendar)
        let finished = tasks.compactMap { task -> (task: TaskItem, at: Date)? in
            guard task.status == .done, let completedAt = task.completedAt,
                  filter.projectID == nil || task.projectId == filter.projectID
            else { return nil }
            let at = Date(timeIntervalSince1970: Double(completedAt) / 1000)
            return days?.contains(calendar.startOfDay(for: at)) == false ? nil : (task, at)
        }
        let ordered = finished.sorted { filter.newestFirst ? $0.at > $1.at : $0.at < $1.at }
        var groups: [(day: Date, tasks: [TaskItem])] = []
        for entry in ordered {
            let day = calendar.startOfDay(for: entry.at)
            if groups.last?.day == day {
                groups[groups.count - 1].tasks.append(entry.task)
            } else {
                groups.append((day, [entry.task]))
            }
        }
        return groups
    }

    /// The first and last day the filter takes in, each at its start; `nil` takes in every day.
    private static func range(of filter: CompletedFilter, now: Date, calendar: Calendar) -> ClosedRange<Date>? {
        let today = calendar.startOfDay(for: now)
        func daysAgo(_ count: Int) -> Date {
            calendar.date(byAdding: .day, value: -count, to: today) ?? today
        }
        switch filter.span {
        case .today: return today...today
        case .yesterday: return daysAgo(1)...daysAgo(1)
        case .week: return daysAgo(6)...today
        case .month: return daysAgo(29)...today
        case .thisMonth: return (calendar.dateInterval(of: .month, for: now)?.start ?? today)...today
        case .all: return nil
        case .day:
            let day = calendar.startOfDay(for: filter.day)
            return day...day
        case .period:
            let ends = [calendar.startOfDay(for: filter.from), calendar.startOfDay(for: filter.to)].sorted()
            return ends[0]...ends[1]
        }
    }
}
