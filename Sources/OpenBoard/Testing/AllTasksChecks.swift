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
        checkSlots()
        await checkMoves(model: model, window: window, output: output)
        await checkCreating(model: model, window: window, output: output)
        await checkNewProject(model: model, window: window)
        await checkReviewFindings(model: model, window: window)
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

    // MARK: - Where a card may go

    private static func checkSlots() {
        func project(_ id: String) -> Project {
            Project(id: id, name: id, notes: "", archived: false, sortOrder: 0, createdAt: 0, key: id, icon: "",
                    color: "", themeColors: [], themeMode: .auto, themeIntensity: 50, themeGrain: 0)
        }
        func lane(_ id: String, _ status: TaskStatus) -> Lane {
            Lane(id: id, projectId: "b", name: id, status: status, sortOrder: 0)
        }
        func card(_ id: String, _ project: String, _ lane: String) -> TaskItem {
            TaskItem(id: id, projectId: project, laneId: lane, number: 1, title: id, notes: "", status: .doing,
                     priority: .noPriority, dueDate: nil, sortOrder: 0, createdAt: 0, completedAt: nil, labelIds: [],
                     kind: .task, cycleId: nil, moduleId: nil, archivedAt: nil)
        }
        let projects = ["a", "b", "c"].map(project)
        let lanes = [lane("todo", .todo), lane("progress", .doing), lane("review", .doing)]
        let moved = card("m", "b", "todo")
        let others = [card("a1", "a", "x"), card("b1", "b", "progress"), card("b2", "b", "review"), card("c1", "c", "y")]
        let block = AllTasks.slots(for: moved, in: .doing, others: others, projects: projects, lanes: lanes)
        report("slots: own block", block == 1...3, "\(String(describing: block))")
        let alone = AllTasks.slots(for: moved, in: .doing, others: [others[0], others[3]], projects: projects, lanes: lanes)
        report("slots: after earlier projects", alone == 1...1, "\(String(describing: alone))")
        let none = AllTasks.slots(for: moved, in: .done, others: [], projects: projects, lanes: lanes)
        report("slots: no lane of that status", none == nil, "\(String(describing: none))")

        func landing(_ task: TaskItem, _ slot: Int, _ others: [TaskItem], _ laneTasks: [TaskItem]) -> String {
            let at = AllTasks.landing(of: task, slot: slot, others: others, status: .doing, lanes: lanes, laneTasks: laneTasks)
            return at.map { "\($0.lane.id) \($0.index)" } ?? "-"
        }
        let inBlock = [others[1], others[2]]
        report("lands after the card above", landing(moved, 3, others, inBlock) == "review 1", landing(moved, 3, others, inBlock))
        report("lands before the card below", landing(moved, 1, others, inBlock) == "progress 0", landing(moved, 1, others, inBlock))
        let reviewing = card("m", "b", "review")
        report("keeps its lane at a boundary", landing(reviewing, 2, others, inBlock + [reviewing]) == "review 0",
               landing(reviewing, 2, others, inBlock + [reviewing]))
        report("empty block takes the first lane", landing(moved, 1, [others[0], others[3]], []) == "progress 0",
               landing(moved, 1, [others[0], others[3]], []))
    }

    // MARK: - Moving cards

    /// Drags `task` to `point` of the board and, unless `hold`, lets go.
    private static func drag(_ task: TaskItem, to point: CGPoint, model: AppModel, hold: Bool = false) async {
        guard let frame = model.boardDrag.geometry.cards[task.id] else { return report("drag", false, "no card") }
        let grab = CGPoint(x: frame.midX, y: frame.midY)
        for step in 1...10 {
            let t = CGFloat(step) / 10
            model.boardDrag.update(task, location: CGPoint(x: grab.x + (point.x - grab.x) * t, y: grab.y + (point.y - grab.y) * t),
                                   start: grab, model: model)
            await pause(40)
        }
        await pause(300)
        model.boardDrag.update(task, location: point, start: grab, model: model)
        await pause(100)
        guard !hold else { return }
        model.boardDrag.end(task, model: model)
        await pause(900)
    }

    private static func release(_ task: TaskItem, model: AppModel) async {
        model.boardDrag.end(task, model: model)
        await pause(900)
    }

    private static func stored(_ id: String, _ model: AppModel) -> TaskItem? {
        model.projects.lazy.compactMap { (try? model.store.tasks(projectId: $0.id))?.first { $0.id == id } }.first
    }

    private static func laneOrder(_ lane: String, _ project: String, _ model: AppModel) -> [String] {
        ((try? model.store.tasks(projectId: project)) ?? []).filter { $0.laneId == lane }.map(\.id)
    }

    private static func checkMoves(model: AppModel, window: NSWindow, output: URL) async {
        // Coming back to the board: the columns must still know where they are, or nothing can be dropped.
        for _ in 1...2 {
            model.destination = .project(model.projects[0].id)
            model.projectTab = .workItems
            await pause(900)
            await show(model)
        }
        let known = model.boardDrag.geometry.lanes.keys.sorted()
        report("columns known after coming back", known == ["all.backlog", "all.doing", "all.done", "all.todo"], "\(known)")
        await show(model)
        let backlog = column(.backlog, model)
        let progress = column(.doing, model)
        let website = model.projects[0]
        let cards = model.visibleTasks(in: backlog)
        let own = cards.filter { $0.projectId == website.id }
        guard own.count == 3, cards.count > 3, let last = model.boardDrag.geometry.cards[cards[cards.count - 1].id],
              let lane = model.boardDrag.geometry.lanes[backlog.id]
        else { return report("move setup", false, "\(own.count) of \(cards.count) in the backlog") }

        // Over another project's cards the placeholder stays at the end of the card's own block.
        await drag(own[0], to: CGPoint(x: lane.midX, y: last.maxY + 4), model: model, hold: true)
        report("placeholder stays in its block", model.dragging?.target == DropTarget(laneID: backlog.id, slot: 2),
               "\(String(describing: model.dragging?.target))")
        await release(own[0], model: model)
        report("reorders within the project",
               laneOrder(own[0].laneId, website.id, model) == [own[1].id, own[2].id, own[0].id]
                   && stored(own[0].id, model)?.projectId == website.id,
               "\(laneOrder(own[0].laneId, website.id, model))")

        let before = laneOrder(own[0].laneId, website.id, model)
        let first = model.visibleTasks(in: backlog)[0]
        if let frame = model.boardDrag.geometry.cards[first.id] {
            await drag(first, to: CGPoint(x: frame.midX, y: frame.midY + 6), model: model)
            report("dropped in place changes nothing", laneOrder(own[0].laneId, website.id, model) == before
                   && stored(first.id, model)?.laneId == first.laneId)
        }

        if let target = model.boardDrag.geometry.lanes[progress.id] {
            await SnapshotRunner.checkDrop("all across", from: column(.todo, model), at: 0, to: progress, slot: 1,
                                           model: model, window: window, output: output)
            let moved = model.visibleTasks(in: progress).prefix(2).last
            let lanes = (try? model.store.lanes(projectId: website.id)) ?? []
            report("another column moves it on the project board",
                   moved.map { task in lanes.contains { $0.id == stored(task.id, model)?.laneId && $0.status == .doing } } ?? false,
                   "\(String(describing: moved?.title)) \(target)")
        }

        // A project without an In Progress lane can't take a card there.
        guard let bare = try? model.store.createProject(name: "Bare"),
              let bareLanes = try? model.store.lanes(projectId: bare.id),
              let doing = bareLanes.first(where: { $0.status == .doing }),
              let todo = bareLanes.first(where: { $0.status == .todo }),
              (try? model.store.deleteLane(id: doing.id, moveTasksTo: todo.id)) != nil,
              let created = try? model.store.createTask(laneId: bareLanes[0].id, title: "Nowhere to go", atTop: true)
        else { return report("bare project setup", false) }
        model.reload()
        await show(model)
        let target = model.boardDrag.geometry.lanes[progress.id]
        if let target, model.boardDrag.geometry.cards[created.id] != nil {
            await drag(created, to: CGPoint(x: target.midX, y: target.minY + 120), model: model, hold: true)
            report("no placeholder without such a lane", model.dragging?.target == nil, "\(String(describing: model.dragging?.target))")
            await release(created, model: model)
            report("the card goes back", stored(created.id, model)?.laneId == bareLanes[0].id && model.dragging == nil)
        } else {
            report("bare card on screen", false)
        }

        if model.boardDrag.geometry.cards[created.id] != nil {
            await drag(created, to: CGPoint(x: lane.midX, y: lane.minY + 200), model: model, hold: true)
            if let trash = model.boardDrag.geometry.trash {
                model.boardDrag.update(created, location: CGPoint(x: trash.midX, y: trash.midY), start: .zero, model: model)
                await pause(300)
            }
            await release(created, model: model)
            report("trash on All Tasks", !model.tasks.contains { $0.id == created.id })
            report("⌘Z brings it back", model.undoTrash() && model.tasks.contains { $0.id == created.id })
        }
        _ = try? model.store.setProjectArchived(id: bare.id, archived: true)
        model.reload()
    }

    // MARK: - Creating

    private static func checkCreating(model: AppModel, window: NSWindow, output: URL) async {
        await show(model)
        model.defaults.removeObject(forKey: SettingKey.allTasksProject)
        let website = model.projects[0]
        let reading = model.projects[1]

        model.addTask(to: column(.done, model))
        var draft = model.taskDraft
        report("a column opens the sheet with its status",
               draft?.pickedStatus == .done && model.addingTaskInLaneID == nil, "\(String(describing: draft?.pickedStatus))")
        report("no project the first time", draft?.projectID == "" && draft?.canCreate == false)
        draft?.title = "From All Tasks"
        report("a title alone is not enough", draft?.canCreate == false)
        await pause(900)
        if let sheet = window.attachedSheet {
            SnapshotRunner.capture(sheet, to: output.appending(path: "alltasks-sheet-empty.png"))
        }
        model.taskDraft = nil
        await pause()

        model.beginNewTask()
        report("⌘N starts in To Do", model.taskDraft?.pickedStatus == .todo)
        guard var chosen = model.taskDraft else { return report("create setup", false) }
        model.taskDraft = nil
        chosen.title = "From All Tasks"
        chosen.notes = "keep me"
        chosen.priority = .high
        model.setProject(website.id, of: &chosen)
        chosen.labelIDs = Set(model.labels(forProject: website.id).prefix(1).map(\.id))
        chosen.moduleID = model.modules(forProject: website.id).first?.id
        model.setProject(reading.id, of: &chosen)
        let readingLanes = (try? model.store.lanes(projectId: reading.id)) ?? []
        report("another project keeps the text and status",
               chosen.title == "From All Tasks" && chosen.notes == "keep me" && chosen.priority == .high
                   && readingLanes.first { $0.id == chosen.laneID }?.status == .todo)
        report("and drops labels and module", chosen.labelIDs.isEmpty && chosen.moduleID == nil && chosen.canCreate)
        model.create(chosen)
        let made = model.tasks.first { $0.title == "From All Tasks" }
        report("lands in that project and column", made?.projectId == reading.id && made?.status == .todo
               && model.tasks(in: column(.todo, model)).contains { $0.id == made?.id })

        model.addTask(to: column(.backlog, model))
        report("last project preselected", model.taskDraft?.projectID == reading.id && model.taskDraft?.laneID != "",
               "\(String(describing: model.taskDraft?.projectID))")
        await pause(900)
        if let sheet = window.attachedSheet {
            for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                NSApp.appearance = NSAppearance(named: appearance)
                await pause()
                SnapshotRunner.capture(sheet, to: output.appending(path: "alltasks-sheet-\(mode).png"))
            }
            NSApp.appearance = NSAppearance(named: .aqua)
        }
        model.taskDraft = nil
        await pause()

        model.defaults.set("gone", forKey: SettingKey.allTasksProject)
        model.beginNewTask()
        report("a gone project is not preselected", model.taskDraft?.projectID == "")
        model.taskDraft = nil

        model.destination = .project(website.id)
        model.projectTab = .workItems
        await pause()
        if let todo = model.lanes.first(where: { $0.status == .todo }) {
            model.addTask(to: todo)
            report("a project board keeps the inline field", model.addingTaskInLaneID == todo.id && model.taskDraft == nil)
            model.cancelNewTask()
        }
        model.beginNewTask()
        report("a project's sheet has its project already",
               model.taskDraft?.projectID == website.id && model.taskDraft?.pickedStatus == nil)
        model.taskDraft = nil
        await pause()
    }

    // MARK: - A new project from the sheet

    private static func checkNewProject(model: AppModel, window: NSWindow) async {
        let website = model.projects[0]
        /// Opens the sheet on All Tasks and leaves for the New Project page with something typed.
        func leave() async {
            model.taskDraft = nil
            await show(model)
            model.beginNewTask()
            guard var draft = model.taskDraft else { return report("new project setup", false) }
            draft.title = "Needs a home"
            draft.notes = "typed before"
            model.setProject(website.id, of: &draft)
            await pause(900)
            model.beginNewProject(returningTo: draft)
            await pause(1200)
        }
        func back(_ name: String, project: String?) {
            let draft = model.taskDraft
            report(name, model.destination == .allTasks && draft?.title == "Needs a home" && draft?.notes == "typed before"
                   && draft?.projectID == project && window.attachedSheet != nil && model.projectDraft == nil,
                   "\(String(describing: model.destination)) \(String(describing: draft?.title)) sheet \(window.attachedSheet != nil)")
        }

        await leave()
        report("New Project closes the sheet and opens the page", model.taskDraft == nil && model.projectDraft != nil)
        model.projectDraft?.name = "Brand New"
        model.createDraftProject()
        await pause(1500)
        let new = model.projects.first { $0.name == "Brand New" }
        back("Create returns with the new project chosen", project: new?.id)
        report("and the task can be saved", model.taskDraft?.canCreate == true)

        await leave()
        model.cancelNewProject()
        await pause(1500)
        back("Cancel returns with the old choice", project: website.id)

        await leave()
        model.pager.show(model.projects[1].id, model: model)
        await pause(1500)
        back("another project's dot returns too", project: website.id)

        await leave()
        model.beginNewTask()
        await pause(1500)
        back("⌘N returns the typed task", project: website.id)

        model.taskDraft = nil
        await pause()
        model.beginNewProject()
        await pause(1200)
        model.cancelNewProject()
        await pause(1500)
        report("a plain new project brings no sheet", model.taskDraft == nil)

        if let new { _ = try? model.store.setProjectArchived(id: new.id, archived: true) }
        model.reload()
    }

    // MARK: - Found in review

    private static func checkReviewFindings(model: AppModel, window: NSWindow) async {
        // A second copy of a column that reports last and then goes away must leave the first one's frame.
        let geometry = BoardGeometry()
        let (shown, copy) = (UUID(), UUID())
        let frame = CGRect(x: 1, y: 2, width: 300, height: 400)
        geometry.report(lane: "x", frame: frame, content: frame, by: shown)
        geometry.report(lane: "x", frame: .zero, content: .zero, by: copy)
        geometry.forget(lane: "x", by: copy)
        report("a dropped copy leaves the shown column", geometry.lanes["x"] == frame && geometry.laneContents["x"] == frame,
               "\(String(describing: geometry.lanes["x"]))")
        geometry.forget(lane: "x", by: shown)
        report("a column that goes is forgotten", geometry.lanes["x"] == nil)

        let website = model.projects[0]
        let reading = model.projects[1]

        await show(model)
        model.moveProject(reading.id, to: 0)
        await pause()
        report("reordering projects reorders the board",
               model.tasks(in: column(.backlog, model)).map(\.id) == expected(.backlog, model))
        model.moveProject(website.id, to: 0)
        await pause()

        if let plain = try? model.store.createProject(name: "No Progress"),
           let lanes = try? model.store.lanes(projectId: plain.id),
           let doing = lanes.first(where: { $0.status == .doing }),
           let todo = lanes.first(where: { $0.status == .todo }),
           (try? model.store.deleteLane(id: doing.id, moveTasksTo: todo.id)) != nil {
            model.reload()
            model.addTask(to: column(.doing, model))
            if var draft = model.taskDraft {
                model.taskDraft = nil
                model.setProject(plain.id, of: &draft)
                model.setProject(website.id, of: &draft)
                let status = model.lanes(forProject: website.id).first { $0.id == draft.laneID }?.status
                report("status survives a project without it", status == .doing, "\(String(describing: status))")
                // A status picked by hand in the sheet still wins over the column's.
                draft.laneID = model.lanes(forProject: website.id).first { $0.status == .done }?.id ?? ""
                model.setProject(reading.id, of: &draft)
                let picked = model.lanes(forProject: reading.id).first { $0.id == draft.laneID }?.status
                report("a status picked in the sheet is kept", picked == .done, "\(String(describing: picked))")
            }
            _ = try? model.store.setProjectArchived(id: plain.id, archived: true)
            model.reload()
        } else {
            report("no-progress setup", false)
        }
        await pause()

        await show(model)
        if let card = model.tasks.first(where: { $0.projectId == website.id }) {
            var edited = card
            edited.notes = "typed just before leaving"
            model.destination = .project(reading.id)
            // The panel saves as it goes away, after the page has already changed.
            model.save(edited)
            let saved = (try? model.store.tasks(projectId: website.id))?.first { $0.id == card.id }
            report("text typed in the panel survives leaving", saved?.notes == "typed just before leaving",
                   "\(String(describing: saved?.notes))")
        }

        await show(model)
        model.beginNewTask()
        if var draft = model.taskDraft {
            draft.title = "Not finished"
            draft.notes = "still thinking"
            model.beginNewProject(returningTo: draft)
            await pause(900)
            NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: NSApp)
            await pause()
            // As after a relaunch: nothing in memory, only what was written down.
            model.pendingTaskDraft = nil
            model.cancelNewProject()
            await pause(1200)
            await show(model)
            model.beginNewTask()
            report("quitting on the New Project page keeps the text",
                   model.taskDraft?.title == "Not finished" && model.taskDraft?.notes == "still thinking",
                   "\(String(describing: model.taskDraft?.title))")
            model.taskDraft = nil
            await pause()
            model.beginNewTask()
            report("and only once", model.taskDraft?.title == "")
            model.taskDraft = nil
        }
        await pause()
    }
}
#endif
