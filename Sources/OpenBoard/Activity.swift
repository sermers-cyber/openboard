import Foundation
import OpenBoardCore

/// The Home calendar's arithmetic: what was finished each day, how bright that makes a day, the weeks
/// of a month, and runs of days with something finished.
enum Activity {
    /// Finished tasks by the day they were done, the latest first within a day.
    static func days(_ tasks: [TaskItem], calendar: Calendar = .current) -> [Date: [TaskItem]] {
        let finished = tasks.filter { $0.status == .done && $0.completedAt != nil }
            .sorted { ($0.completedAt ?? 0) > ($1.completedAt ?? 0) }
        return Dictionary(grouping: finished) { task in
            calendar.startOfDay(for: Date(timeIntervalSince1970: Double(task.completedAt ?? 0) / 1000))
        }
    }

    /// 0 for nothing done, then 1 to 4 for one or two, three or four, five or six, and seven or more.
    static func level(_ count: Int) -> Int {
        count <= 0 ? 0 : min(4, (count + 1) / 2)
    }

    /// The month of `date` laid out in weeks from Monday: `nil` before its first day.
    static func grid(month date: Date, calendar: Calendar = .current) -> [Date?] {
        guard let month = calendar.dateInterval(of: .month, for: date),
              let count = calendar.range(of: .day, in: .month, for: date)?.count
        else { return [] }
        // `weekday` counts from Sunday, 1.
        let before = (calendar.component(.weekday, from: month.start) + 5) % 7
        let days = (0..<count).map { calendar.date(byAdding: .day, value: $0, to: month.start) }
        return Array(repeating: nil, count: before) + days
    }

    /// How many months of `monthWidth` go side by side in `width`: at least one, at most four.
    static func monthsThatFit(_ width: Double, monthWidth: Double, spacing: Double) -> Int {
        max(1, min(4, Int((width + spacing) / (monthWidth + spacing))))
    }

    /// Days in a row with something finished, up to now and the longest ever. A weekend with nothing
    /// done neither counts nor breaks a run, and today does not break one while it lasts.
    static func streaks(_ active: Set<Date>, now: Date = .now, calendar: Calendar = .current) -> (current: Int, best: Int) {
        guard let first = active.min() else { return (0, 0) }
        let today = calendar.startOfDay(for: now)
        var run = 0, best = 0
        var day = first
        // Walking forward, the run left at the end is the current one.
        while day <= today {
            if active.contains(day) {
                run += 1
                best = max(best, run)
            } else if day != today && !calendar.isDateInWeekend(day) {
                run = 0
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return (run, best)
    }
}
