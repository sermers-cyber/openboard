#if TEST_TOOLS
// The Completed page: which tasks it lists, for which days.
import Foundation
import OpenBoardCore

enum CompletedChecks {
    static func run(model: AppModel) async {
        checkFiltering()
        await checkPage(model: model)
    }

    private static func checkPage(model: AppModel) async {
        let website = model.projects[0], reading = model.projects[1]
        func listed() -> [TaskItem] {
            var filter = model.completedFilter
            filter.span = .all
            return Completed.groups(model.tasks, filter: filter).flatMap(\.tasks)
        }
        func settle() async { await ImprovementChecks.pause(300) }

        model.destination = .project(website.id)
        await settle()
        guard let done = model.lanes.first(where: { $0.status == .done }),
              let todo = model.lanes.first(where: { $0.status == .todo })
        else { return report("page setup", false, "no lanes") }
        model.addTask(titled: "CMP one", in: done, module: nil)
        model.addTask(titled: "CMP kept", in: done, module: nil)
        guard let one = model.tasks.first(where: { $0.title == "CMP one" }),
              let kept = model.tasks.first(where: { $0.title == "CMP kept" })
        else { return report("page setup", false, "not created") }
        report("a task made in Done has both dates", one.createdAt > 0 && one.completedAt != nil, "\(one.completedAt as Any)")

        model.openCompleted()
        await settle()
        let projects = Set(listed().map(\.projectId))
        report("opens on every project", model.destination == .completed && model.completedFilter.projectID == nil
               && projects.contains(website.id) && projects.contains(reading.id), "\(projects.count) projects")
        model.openCompleted(project: reading.id)
        await settle()
        report("from a project, filtered to it", Set(listed().map(\.projectId)) == [reading.id],
               "\(Set(listed().map(\.projectId)).count) projects")

        model.openCompleted()
        await settle()
        model.selectedTaskID = one.id
        await settle()
        report("a click shows the task panel", model.showsInspector, "no panel")
        report("the panel knows the project's lanes", model.lanes(forProject: website.id).contains { $0.id == done.id }, "no lanes")
        model.selectedTaskID = nil

        model.archiveTask(one)
        await settle()
        report("an archived done task stays listed", listed().contains { $0.id == one.id && $0.archivedAt != nil }, "gone")
        model.restoreTask(one)
        await settle()
        report("restored into Done keeps its date", listed().first { $0.id == one.id }?.completedAt == one.completedAt, "date changed")

        model.moveTask(one.id, to: todo, at: 0)
        model.reloadTasks()
        await settle()
        let moved = model.tasks.first { $0.id == one.id }
        report("moved out of Done: date cleared and off the list",
               moved != nil && moved?.completedAt == nil && !listed().contains { $0.id == one.id },
               "\(moved?.completedAt as Any)")

        // Done, archived, restored, then dragged on: the same rule.
        model.archiveTask(kept)
        model.restoreTask(kept)
        model.moveTask(kept.id, to: todo, at: 0)
        model.reloadTasks()
        report("from the archive to another column", model.tasks.first { $0.id == kept.id }?.completedAt == nil, "date kept")

        model.moveTask(kept.id, to: done, at: 0)
        model.reloadTasks()
        model.destination = .project(reading.id)
        await settle()
        report("leaving the page shows only the project", model.tasks.allSatisfy { $0.projectId == reading.id }, "others left")
        model.archiveProject(website)
        model.openCompleted()
        await settle()
        report("an archived project is left out", !listed().contains { $0.projectId == website.id }, "listed")
        model.restoreProject(website)
        model.openCompleted()
        await settle()
        report("and back again", listed().contains { $0.id == kept.id }, "missing")
        model.deleteTask(one)
        model.deleteTask(kept)
    }

    private static func report(_ name: String, _ passed: Bool, _ seen: @autoclosure () -> String = "") {
        ImprovementChecks.report("COMPLETED", name, passed, seen())
    }

    private static func checkFiltering() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Kyiv") ?? .current
        func date(_ day: Int, _ hour: Int = 12, _ minute: Int = 0, month: Int = 12) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
        }
        let now = date(8, 15)
        func task(_ id: String, _ done: Date?, project: String = "p", status: TaskStatus = .done) -> TaskItem {
            TaskItem(id: id, projectId: project, laneId: "l", number: 1, title: id, notes: "", status: status,
                     priority: .noPriority, dueDate: nil, sortOrder: 0, createdAt: 0,
                     completedAt: done.map { Int64($0.timeIntervalSince1970 * 1000) }, labelIds: [],
                     kind: .task, cycleId: nil, moduleId: nil, archivedAt: nil)
        }
        let tasks = [
            task("today", date(8, 0, 0)), task("lastNight", date(7, 23, 59)), task("six", date(2)),
            task("seven", date(1)), task("nov", date(30, month: 11)), task("old", date(1, month: 10)),
            task("open", nil, status: .todo), task("other", date(8, 9), project: "q"),
        ]
        func ids(_ change: (inout CompletedFilter) -> Void) -> [String] {
            var filter = CompletedFilter(now: now)
            change(&filter)
            return Completed.groups(tasks, filter: filter, now: now, calendar: calendar).flatMap { $0.tasks.map(\.id) }
        }
        func expect(_ name: String, _ got: [String], _ wanted: [String]) {
            report(name, got == wanted, "\(got)")
        }
        expect("today", ids { $0.span = .today }, ["other", "today"])
        expect("yesterday", ids { $0.span = .yesterday }, ["lastNight"])
        expect("last 7 days", ids { $0.span = .week }, ["other", "today", "lastNight", "six"])
        expect("last 30 days", ids { $0.span = .month }, ["other", "today", "lastNight", "six", "seven", "nov"])
        expect("this month", ids { $0.span = .thisMonth }, ["other", "today", "lastNight", "six", "seven"])
        expect("all time, open work left out", ids { $0.span = .all },
               ["other", "today", "lastNight", "six", "seven", "nov", "old"])
        expect("one day", ids { $0.span = .day; $0.day = date(7, 1) }, ["lastNight"])
        expect("period, both ends included", ids { $0.span = .period; $0.from = date(1, 18); $0.to = date(7, 1) },
               ["lastNight", "six", "seven"])
        expect("period picked backwards", ids { $0.span = .period; $0.from = date(7); $0.to = date(1) },
               ["lastNight", "six", "seven"])
        expect("one project", ids { $0.span = .today; $0.projectID = "q" }, ["other"])
        expect("oldest first", ids { $0.span = .week; $0.newestFirst = false }, ["six", "lastNight", "today", "other"])
        var filter = CompletedFilter(now: now)
        filter.span = .week
        let days = Completed.groups(tasks, filter: filter, now: now, calendar: calendar)
            .map { calendar.component(.day, from: $0.day) }
        report("grouped by day", days == [8, 7, 2], "\(days)")
    }
}
#endif
