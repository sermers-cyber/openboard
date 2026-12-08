#if TEST_TOOLS
// The Home calendar: what counts for a day, its brightness, the month grid, and streaks.
import Foundation
import OpenBoardCore

enum ActivityChecks {
    static func run(model: AppModel) async {
        checkArithmetic()
        await checkHome(model: model)
    }

    private static func checkHome(model: AppModel) async {
        let website = model.projects[0]
        func settle() async { await ImprovementChecks.pause(300) }
        model.destination = .project(website.id)
        await settle()
        guard let done = model.lanes.first(where: { $0.status == .done }) else { return report("home setup", false, "no lane") }
        model.addTask(titled: "ACT kept", in: done, module: nil)
        model.addTask(titled: "ACT archived", in: done, module: nil)
        guard let kept = model.tasks.first(where: { $0.title == "ACT kept" }),
              let archived = model.tasks.first(where: { $0.title == "ACT archived" })
        else { return report("home setup", false, "not created") }
        model.archiveTask(archived)
        model.destination = .home
        await settle()
        let today = Activity.days(model.finished)[Calendar.current.startOfDay(for: .now)] ?? []
        report("today lists done and archived", Set(today.map(\.id)).isSuperset(of: [kept.id, archived.id]), "\(today.count)")
        report("Home's own lists keep out the archive", !model.tasks.contains { $0.id == archived.id }, "archived in tasks")

        model.completedFilter.projectID = website.id
        model.openCompleted(day: .now, task: archived.id)
        await settle()
        report("a task of a day opens on Completed",
               model.destination == .completed && model.completedFilter.span == .day
               && model.completedFilter.projectID == nil && model.selectedTaskID == archived.id && model.showsInspector,
               "\(String(describing: model.destination)) \(model.selectedTaskID ?? "-")")

        model.archiveProject(website)
        model.destination = .home
        await settle()
        report("an archived project is not counted", !model.finished.contains { $0.projectId == website.id }, "counted")
        model.restoreProject(website)
        model.destination = .home
        await settle()
        model.deleteTask(kept)
        model.deleteTask(archived)

        let palette = ActivityPalette.colors(.blueYellow, low: "#000000", high: "#FFFFFF")
        report("four steps of the default palette", palette.count == 4 && palette.first == "#1F2A7A" && palette.last == "#FFD60A",
               "\(palette)")
        let own = ActivityPalette.colors(.custom, low: "#000000", high: "#FFFFFF")
        report("own palette runs from low to high", own == ["#000000", "#555555", "#AAAAAA", "#FFFFFF"], "\(own)")
        let broken = ActivityPalette.colors(.custom, low: "nonsense", high: "#FFFFFF")
        report("a broken stored color falls back", broken.count == 4, "\(broken)")
    }

    private static func report(_ name: String, _ passed: Bool, _ seen: @autoclosure () -> String = "") {
        ImprovementChecks.report("ACTIVITY", name, passed, seen())
    }

    private static func checkArithmetic() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Kyiv") ?? .current
        func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0, month: Int = 12) -> Date {
            calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
        }
        func task(_ id: String, _ done: Date?, status: TaskStatus = .done) -> TaskItem {
            TaskItem(id: id, projectId: "p", laneId: "l", number: 1, title: id, notes: "", status: status,
                     priority: .noPriority, dueDate: nil, sortOrder: 0, createdAt: 0,
                     completedAt: done.map { Int64($0.timeIntervalSince1970 * 1000) }, labelIds: [],
                     kind: .task, cycleId: nil, moduleId: nil, archivedAt: nil)
        }
        let days = Activity.days([task("early", date(7, 0, 0)), task("late", date(7, 23, 59)),
                                  task("next", date(8, 0, 1)), task("open", nil, status: .todo)], calendar: calendar)
        report("counted by the day done", days.count == 2 && days[date(7)]?.map(\.id) == ["late", "early"]
               && days[date(8)]?.map(\.id) == ["next"], "\(days.mapValues { $0.map(\.id) })")

        let levels = [0, 1, 2, 3, 4, 5, 6, 7, 40].map(Activity.level)
        report("brightness steps", levels == [0, 1, 1, 2, 2, 3, 3, 4, 4], "\(levels)")

        // December 2026 begins on a Tuesday; February 2027 on a Monday.
        let december = Activity.grid(month: date(15, 12), calendar: calendar)
        report("weeks start on Monday", december.count == 32 && december[0] == nil && december[1] == date(1)
               && december.last! == date(31), "\(december.count)")
        let february = Activity.grid(month: calendar.date(from: DateComponents(year: 2027, month: 2, day: 5))!, calendar: calendar)
        report("a month starting on Monday has no gap", february.count == 28 && february[0] != nil, "\(february.count)")

        let fit = [0, 214, 447, 448, 682, 915, 916, 2000].map {
            Activity.monthsThatFit($0, monthWidth: 214, spacing: 20)
        }
        report("one to four months by width", fit == [1, 1, 1, 2, 3, 3, 4, 4], "\(fit)")

        // 4 Dec 2026 is a Friday, 5–6 the weekend, 7 Monday, 8 Tuesday.
        func streaks(_ active: [Date], now: Date) -> String {
            let result = Activity.streaks(Set(active), now: now, calendar: calendar)
            return "\(result.current)/\(result.best)"
        }
        func expect(_ name: String, _ got: String, _ wanted: String) { report(name, got == wanted, got) }
        expect("nothing yet", streaks([], now: date(8, 12)), "0/0")
        expect("days in a row", streaks([date(2), date(3), date(4)], now: date(4, 18)), "3/3")
        expect("today still open", streaks([date(2), date(3)], now: date(4, 9)), "2/2")
        expect("an empty weekend is passed over", streaks([date(4), date(7), date(8)], now: date(8, 12)), "3/3")
        expect("weekend work counts", streaks([date(4), date(5), date(7)], now: date(7, 12)), "3/3")
        expect("a missed weekday breaks it", streaks([date(1), date(2), date(3), date(7), date(8)], now: date(8, 12)), "2/3")
        expect("best is kept after a break", streaks([date(1), date(2)], now: date(8, 12)), "0/2")
    }
}
#endif
