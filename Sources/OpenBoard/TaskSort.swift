import Foundation
import OpenBoardCore

/// What the cards in a column are sorted by. `manual` is the order they were dragged to.
enum SortKey: String, CaseIterable, Identifiable {
    case manual, priority, dueDate, created, title

    var id: Self { self }

    var title: String {
        switch self {
        case .manual: "Manual"
        case .priority: "Priority"
        case .dueDate: "Due date"
        case .created: "Created"
        case .title: "Title"
        }
    }
}

/// Sorting is only how the cards are shown: the stored order stays, so Manual brings it back.
enum TaskSort {
    /// Urgent first, soonest due first, newest first, A to Z. Tasks without a priority or a due date stay
    /// last in both directions, and equal ones keep the order they came in.
    static func sorted(_ tasks: [TaskItem], by key: SortKey, reversed: Bool) -> [TaskItem] {
        guard key != .manual, tasks.count > 1 else { return tasks }
        return tasks.enumerated().sorted { first, second in
            let result = compare(first.element, second.element, by: key, reversed: reversed)
            return result == .orderedSame ? first.offset < second.offset : result == .orderedAscending
        }.map(\.element)
    }

    private static func compare(_ a: TaskItem, _ b: TaskItem, by key: SortKey, reversed: Bool) -> ComparisonResult {
        switch key {
        case .manual: .orderedSame
        case .priority: order(rank(a.priority), rank(b.priority), ascending: false, reversed: reversed)
        case .dueDate: order(a.dueDate, b.dueDate, ascending: true, reversed: reversed)
        case .created: order(a.createdAt, b.createdAt, ascending: false, reversed: reversed)
        case .title:
            flip(a.title.localizedStandardCompare(b.title), reversed)
        }
    }

    private static func rank(_ priority: Priority) -> Int? {
        switch priority {
        case .urgent: 4
        case .high: 3
        case .medium: 2
        case .low: 1
        case .noPriority: nil
        }
    }

    private static func order<Value: Comparable>(_ a: Value?, _ b: Value?, ascending: Bool, reversed: Bool) -> ComparisonResult {
        switch (a, b) {
        case (nil, nil): return .orderedSame
        case (nil, _): return .orderedDescending
        case (_, nil): return .orderedAscending
        case let (a?, b?):
            if a == b { return .orderedSame }
            return flip(a < b ? .orderedAscending : .orderedDescending, ascending == reversed)
        }
    }

    private static func flip(_ result: ComparisonResult, _ shouldFlip: Bool) -> ComparisonResult {
        guard shouldFlip else { return result }
        return result == .orderedAscending ? .orderedDescending : result == .orderedDescending ? .orderedAscending : .orderedSame
    }
}
