#if TEST_TOOLS
// Checks for the All Tasks board. Run after the other checks, on the same seeded store in /tmp.
import AppKit
import OpenBoardCore

enum AllTasksChecks {
    static func run(model: AppModel, window: NSWindow, output: URL) async {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        model.defaults.set(WorkLayout.kanban.rawValue, forKey: SettingKey.workLayout)
        await checkPage(model: model, window: window, output: output)
    }

    private static func report(_ name: String, _ passed: Bool, _ seen: @autoclosure () -> String = "") {
        ImprovementChecks.report("ALLTASKS", name, passed, seen())
    }

    private static func pause(_ milliseconds: Int = 500) async {
        await ImprovementChecks.pause(milliseconds)
    }

    private static func show(_ model: AppModel) async {
        model.destination = .allTasks
        model.selectedTaskID = nil
        await pause(800)
    }

    private static func column(_ status: TaskStatus, _ model: AppModel) -> Lane {
        model.lanes.first { $0.status == status } ?? AllTasks.column(status)
    }

    /// What a column should hold, read straight from the store: project order, then lane order, then card order.
    private static func expected(_ status: TaskStatus, _ model: AppModel) -> [String] {
        model.projects.flatMap { project -> [String] in
            let lanes = (try? model.store.lanes(projectId: project.id)) ?? []
            let tasks = (try? model.store.tasks(projectId: project.id)) ?? []
            return lanes.filter { $0.status == status }.flatMap { lane in tasks.filter { $0.laneId == lane.id }.map(\.id) }
        }
    }

    // MARK: - The page

    private static func checkPage(model: AppModel, window: NSWindow, output: URL) async {
        await show(model)
        report("four columns", model.lanes.map(\.id) == ["all.backlog", "all.todo", "all.doing", "all.done"],
               "\(model.lanes.map(\.id))")
        for status in [TaskStatus.backlog, .todo, .doing, .done] {
            let shown = model.tasks(in: column(status, model)).map(\.id)
            let wanted = expected(status, model)
            report("\(status.title) holds every project's cards in order", shown == wanted && !wanted.isEmpty,
                   "\(shown.count) shown, \(wanted.count) wanted")
        }

        let website = model.projects[0]
        let lanes = (try? model.store.lanes(projectId: website.id)) ?? []
        let review = lanes.first { $0.name == "Review" }
        let progress = lanes.first { $0.name == "In Progress" }
        if let inReview = model.tasks.first(where: { $0.laneId == review?.id }),
           let inProgress = model.tasks.first(where: { $0.laneId == progress?.id }) {
            let tags = model.boardTags(for: inReview)
            report("own lane name on the card", tags.laneName == "Review" && tags.project?.id == website.id, "\(tags)")
            report("no lane name that repeats the status", model.boardTags(for: inProgress).laneName == nil)
            model.selectedTaskID = inReview.id
            await pause()
            report("card opens the panel", model.showsInspector && model.selectedTask?.id == inReview.id)
            model.selectedTaskID = nil
        } else {
            report("setup", false, "no Review or In Progress card")
        }

        model.setLaneWidth(480, laneID: "all.todo")
        await pause()
        let width = model.boardDrag.geometry.lanes["all.todo"]?.width ?? 0
        report("column width", abs(width - 480) < 1, "\(width)")
        model.setLaneWidth(nil, laneID: "all.todo")

        model.defaults.set(false, forKey: SettingKey.showBacklogColumn)
        await pause()
        report("Backlog can be hidden", model.boardDrag.geometry.lanes["all.backlog"] == nil)
        model.defaults.set(true, forKey: SettingKey.showBacklogColumn)
        await pause()

        for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            await pause()
            SnapshotRunner.capture(window, to: output.appending(path: "alltasks-\(mode).png"))
        }
        NSApp.appearance = NSAppearance(named: .aqua)

        let last = model.projects[model.projects.count - 1]
        _ = try? model.store.setProjectArchived(id: last.id, archived: true)
        model.reload()
        report("archived project leaves", !model.tasks.contains { $0.projectId == last.id })
        _ = try? model.store.setProjectArchived(id: last.id, archived: false)
        model.reload()

        model.destination = .project(website.id)
        model.projectTab = .workItems
        await pause()
        report("no project tag on a project board",
               model.tasks.first.map { model.boardTags(for: $0).project == nil } ?? false)
        // A synthetic key press doesn't match Shift shortcuts (⇧⌘N neither), so check the item and run it.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil)
        await pause()
        NSApp.mainMenu?.items.forEach { $0.submenu?.update() }
        let menu = NSApp.mainMenu?.items.compactMap(\.submenu).first { $0.items.contains { $0.title == "All Tasks" } }
        let index = menu?.items.firstIndex { $0.title == "All Tasks" }
        let item = index.flatMap { menu?.items[$0] }
        report("⇧⌘A on the menu item", item?.keyEquivalent == "a" && item?.keyEquivalentModifierMask == [.command, .shift],
               "\(item?.keyEquivalent ?? "-") \(item?.keyEquivalentModifierMask.rawValue ?? 0)")
        if let menu, let index { menu.performActionForItem(at: index) }
        await pause()
        report("View menu opens it", model.destination == .allTasks, "\(String(describing: model.destination))")

        model.destination = .project(website.id)
        await pause()
        // The row under Search in the sidebar.
        await ImprovementChecks.click(NSPoint(x: 80, y: window.frame.height - 112), in: window)
        report("sidebar row", model.destination == .allTasks, "\(String(describing: model.destination))")

        if let current = model.spaceID {
            model.pager.show(current, model: model)
            await pause(900)
            report("project dot returns", model.destination == .project(current), "\(String(describing: model.destination))")
        }
    }
}
#endif
