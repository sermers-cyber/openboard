#if TEST_TOOLS
// Sorting cards: the order each key gives, reversing, missing values, ties, and what is remembered.
import Foundation
import OpenBoardCore

enum SortChecks {
    static func run(model: AppModel) {
        func task(_ id: String, priority: Priority = .noPriority, due: String? = nil, created: Int64 = 0,
                  title: String? = nil) -> TaskItem {
            TaskItem(id: id, projectId: "p", laneId: "l", number: 1, title: title ?? id, notes: "", status: .todo,
                     priority: priority, dueDate: due, sortOrder: 0, createdAt: created, completedAt: nil,
                     labelIds: [], kind: .task, cycleId: nil, moduleId: nil, archivedAt: nil)
        }
        func ids(_ tasks: [TaskItem], _ key: SortKey, reversed: Bool = false) -> [String] {
            TaskSort.sorted(tasks, by: key, reversed: reversed).map(\.id)
        }

        let byPriority = [task("none"), task("low", priority: .low), task("urgent", priority: .urgent),
                          task("medium", priority: .medium), task("high", priority: .high), task("urgent2", priority: .urgent)]
        report("priority puts Urgent first", ids(byPriority, .priority) == ["urgent", "urgent2", "high", "medium", "low", "none"],
               "\(ids(byPriority, .priority))")
        report("reversed priority starts with Low, no priority stays last",
               ids(byPriority, .priority, reversed: true) == ["low", "medium", "high", "urgent", "urgent2", "none"],
               "\(ids(byPriority, .priority, reversed: true))")

        let byDue = [task("none"), task("late", due: "2026-12-30"), task("soon", due: "2026-12-10")]
        report("due date: soonest first, none last", ids(byDue, .dueDate) == ["soon", "late", "none"], "\(ids(byDue, .dueDate))")
        report("reversed due date: latest first, none last", ids(byDue, .dueDate, reversed: true) == ["late", "soon", "none"],
               "\(ids(byDue, .dueDate, reversed: true))")

        let byCreated = [task("old", created: 1), task("new", created: 9), task("mid", created: 5)]
        report("created: newest first", ids(byCreated, .created) == ["new", "mid", "old"], "\(ids(byCreated, .created))")
        report("reversed created: oldest first", ids(byCreated, .created, reversed: true) == ["old", "mid", "new"], "")

        let byTitle = [task("1", title: "beta"), task("2", title: "Alpha"), task("3", title: "Ёлка"), task("4", title: "task 10"),
                       task("5", title: "task 9"), task("6", title: "Альфа")]
        // Where Cyrillic sits against Latin follows the Mac's language, so the two scripts are checked apart.
        let sortedTitles = TaskSort.sorted(byTitle, by: .title, reversed: false).map(\.title)
        func within(_ titles: [String]) -> [String] { sortedTitles.filter(titles.contains) }
        report("title: A to Z, numbers by value", within(["Alpha", "beta", "task 9", "task 10"]) == ["Alpha", "beta", "task 9", "task 10"]
               && within(["Альфа", "Ёлка"]) == ["Альфа", "Ёлка"], "\(sortedTitles)")

        report("manual keeps the order it is given", ids(byPriority, .manual) == byPriority.map(\.id)
               && ids(byPriority, .manual, reversed: true) == byPriority.map(\.id), "")
        let ties = [task("a", priority: .high), task("b", priority: .high), task("c", priority: .high)]
        report("equal values keep the manual order", ids(ties, .priority) == ["a", "b", "c"]
               && ids(ties, .priority, reversed: true) == ["a", "b", "c"], "\(ids(ties, .priority, reversed: true))")
        report("sorting an empty lane is fine", ids([], .priority).isEmpty, "")

        model.sortKey = .priority
        model.sortReversed = true
        report("choice is kept in settings", model.defaults.string(forKey: SettingKey.sortKey) == "priority"
               && model.defaults.bool(forKey: SettingKey.sortReversed), "")
        model.sortKey = .manual
        model.sortReversed = false
    }

    private static func report(_ name: String, _ passed: Bool, _ seen: @autoclosure () -> String = "") {
        ImprovementChecks.report("SORT", name, passed, seen())
    }
}
#endif
