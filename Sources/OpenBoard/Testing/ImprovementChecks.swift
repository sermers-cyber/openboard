#if TEST_TOOLS
// Behavior checks for the fork's additions. Run by SnapshotRunner on a seeded store in /tmp.
import AppKit
import OpenBoardCore

enum ImprovementChecks {
    static func run(model: AppModel, window: NSWindow, output: URL) async {
        await checkQuickAdd(model: model, window: window)
        await checkWidths(model: model, window: window, output: output)
        await checkTrashUndo(model: model, window: window)
        await checkTrashDrop(model: model, window: window, output: output)
        await checkHelp(window: window, output: output)
        await checkSettingsButton(model: model, window: window, output: output)
        await AllTasksChecks.run(model: model, window: window, output: output)
        await FocusChecks.run(model: model, window: window)
        await WheelChecks.run(model: model)
        WheelStepChecks.run()
        await CompletedChecks.run(model: model)
        await ActivityChecks.run(model: model)
        KindChecks.run()
        SortChecks.run(model: model)
        await DoneTopChecks.run(model: model)
    }

    // MARK: - Helpers

    static func report(_ prefix: String, _ name: String, _ passed: Bool, _ seen: @autoclosure () -> String = "") {
        let line = "\(prefix) \(name): " + (passed ? "PASS" : "FAIL \(seen())")
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }

    static func pause(_ milliseconds: Int = 500) async {
        try? await Task.sleep(for: .milliseconds(milliseconds))
    }

    /// A point of the board's coordinate space (top-left origin) in window coordinates.
    static func windowPoint(_ point: CGPoint, model: AppModel, window: NSWindow) -> NSPoint? {
        func scrollViews(in view: NSView) -> [NSScrollView] {
            ((view as? NSScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollViews(in:))
        }
        guard let content = window.contentView,
              let board = scrollViews(in: content).first(where: {
                  abs($0.frame.width - model.boardDrag.viewportWidth) < 1 && !$0.isHiddenOrHasHiddenAncestor
              })
        else { return nil }
        let local = NSPoint(x: point.x, y: board.isFlipped ? point.y : board.bounds.height - point.y)
        return board.convert(local, to: nil)
    }

    static func click(_ location: NSPoint, in window: NSWindow) async {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            if let event = NSEvent.mouseEvent(
                with: type, location: location, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
                pressure: type == .leftMouseDown ? 1 : 0
            ) { NSApp.postEvent(event, atStart: false) }
            await pause(60)
        }
        await pause(600)
    }

    // MARK: - Trash and undo

    private static func checkTrashUndo(model: AppModel, window: NSWindow) async {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        model.defaults.set(WorkLayout.kanban.rawValue, forKey: SettingKey.workLayout)
        let project = model.projects[0]
        func open() async {
            model.destination = .project(project.id)
            model.projectTab = .workItems
            model.selectedTaskID = nil
            window.makeFirstResponder(nil)
            await pause()
        }
        await open()
        guard let todo = model.lanes.first(where: { $0.status == .todo }),
              let doing = model.lanes.first(where: { $0.status == .doing })
        else { return report("TRASH", "setup", false, "no lanes") }
        for title in ["TR a", "TR b", "TR c"] { model.addTask(titled: title, in: todo, module: nil) }
        func ids(_ lane: Lane) -> [String] {
            model.tasks(forProject: project.id).filter { $0.laneId == lane.id }.map(\.id)
        }
        func named(_ title: String) -> TaskItem? { model.tasks(forProject: project.id).first { $0.title == title } }
        func archived(_ id: String) -> Bool { model.archivedTasks(forProject: project.id).contains { $0.id == id } }
        func undoKey() async {
            SnapshotRunner.press("z", [.command])
            await pause(400)
        }
        guard let a = named("TR a"), let b = named("TR b"), let c = named("TR c") else {
            return report("TRASH", "setup", false, "tasks not created")
        }
        let before = ids(todo)

        model.pin(.task, b.id)
        model.trash(b)
        await pause()
        let gone = archived(b.id) && !ids(todo).contains(b.id)
        await undoKey()
        report("TRASH", "restores the same place", gone && ids(todo) == before, "gone \(gone), same order \(ids(todo) == before)")
        report("TRASH", "pinned again", model.pins(forProject: project.id).contains { $0.itemId == b.id }, "no pin")
        model.unpin(.task, b.id)

        model.trash(a)
        model.trash(c)
        await undoKey()
        let first = !archived(c.id) && archived(a.id)
        await undoKey()
        report("TRASH", "two in order", first && !archived(a.id) && ids(todo) == before, "first step \(first)")

        model.trash(a)
        model.destination = .project(model.projects[1].id)
        await pause()
        await undoKey()
        report("TRASH", "after switching project", !archived(a.id), "still archived")
        await open()

        model.trash(a)
        model.trash(b)
        model.restoreTask(b)
        await undoKey()
        report("TRASH", "skips what is back already", !archived(a.id) && model.trashUndo.isEmpty, "\(model.trashUndo.count) left")

        // Text first: with a field open, ⌘Z must not touch cards.
        model.trash(a)
        // In Progress is short, so its field is on screen (lanes build lazily).
        model.addingTaskInLaneID = doing.id
        await pause()
        (window.firstResponder as? NSTextView)?.insertText("abc", replacementRange: NSRange(location: NSNotFound, length: 0))
        await pause(300)
        // Passed the responder, so this holds even when the test app is not in front.
        let editing = window.firstResponder is NSTextView
        model.undo(from: window.firstResponder)
        await pause(400)
        report("TRASH", "⌘Z in a text field", editing && archived(a.id) && model.trashUndo.count == 1,
               "editing \(editing), archived \(archived(a.id))")
        model.cancelNewTask()
        await open()
        await undoKey()

        // A card sent to the trash, then its lane deleted: it follows the lane's other tasks.
        model.createLane(named: "TR lane")
        await pause()
        if let temporary = model.lanes.first(where: { $0.name == "TR lane" }) {
            model.addTask(titled: "TR orphan", in: temporary, module: nil)
            if let orphan = named("TR orphan") {
                model.trash(orphan)
                let receiving = model.laneReceivingTasks(from: temporary)?.id
                model.deleteLane(temporary)
                await pause()
                await undoKey()
                report("TRASH", "lane deleted", receiving != nil && named("TR orphan")?.laneId == receiving, "lane \(named("TR orphan")?.laneId ?? "none")")
            }
        } else {
            report("TRASH", "lane deleted", false, "no lane created")
        }

        // The core counts archived tasks when it places one; the board does not see them.
        await open()
        let order = ids(todo)
        if order.count >= 4, let head = model.tasks.first(where: { $0.id == order[0] }),
           let moved = model.tasks.first(where: { $0.title == "TR c" }) {
            model.archiveTask(head)
            let others = ids(todo).filter { $0 != moved.id }
            model.moveTask(moved.id, to: todo, at: 2)
            var expected = others
            expected.insert(moved.id, at: 2)
            report("TRASH", "beside an archived card", ids(todo) == expected,
                   "landed at \(ids(todo).firstIndex(of: moved.id) ?? -1), asked 2")
            if let other = model.tasks(in: doing).first {
                model.moveTask(other.id, to: todo, at: 1)
                report("TRASH", "from another lane", ids(todo).firstIndex(of: other.id) == 1,
                       "landed at \(ids(todo).firstIndex(of: other.id) ?? -1), asked 1")
            }
            model.restoreTask(head)
        } else {
            report("TRASH", "beside an archived card", false, "too few cards")
        }
        await pause()
    }

    private static func checkTrashDrop(model: AppModel, window: NSWindow, output: URL) async {
        NSApp.appearance = NSAppearance(named: .aqua)
        let project = model.projects[0]
        model.destination = .project(project.id)
        model.projectTab = .workItems
        await pause()
        guard let doing = model.lanes.first(where: { $0.status == .doing }),
              let task = model.visibleTasks(in: doing).first,
              let frame = model.boardDrag.geometry.cards[task.id]
        else { return report("TRASH", "drag setup", false, "no card") }
        let drag = model.boardDrag
        let grab = CGPoint(x: frame.midX, y: frame.midY)
        func move(to point: CGPoint) async {
            drag.update(task, location: point, start: grab, model: model)
            await pause(300)
        }
        func archived() -> Bool { model.archivedTasks(forProject: project.id).contains { $0.id == task.id } }
        func overTrash() async -> Bool {
            await move(to: CGPoint(x: grab.x + 20, y: grab.y + 20))
            guard let trash = drag.geometry.trash else { return false }
            await move(to: CGPoint(x: trash.midX, y: trash.midY))
            return model.dragging?.overTrash == true && model.dragging?.target == nil
        }

        report("TRASH", "hidden without a drag", drag.geometry.trash == nil, "\(drag.geometry.trash as Any)")
        let over = await overTrash()
        report("TRASH", "over the trash", over, "\(model.dragging as Any), trash \(drag.geometry.trash as Any)")
        if let trash = drag.geometry.trash {
            report("TRASH", "bottom center", abs(trash.midX - drag.viewportWidth / 2) < 2, "\(trash) of \(drag.viewportWidth)")
        }
        for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            await pause()
            SnapshotRunner.capture(window, to: output.appending(path: "trash-\(mode).png"))
        }
        NSApp.appearance = NSAppearance(named: .aqua)

        await move(to: grab)
        report("TRASH", "back over a lane", model.dragging?.overTrash == false && model.dragging?.target?.laneID == doing.id,
               "\(model.dragging as Any)")

        // A gesture cut short while over the trash puts the card back.
        _ = await overTrash()
        drag.abandon(task, model: model)
        await pause(900)
        report("TRASH", "cancelled gesture", !archived() && model.dragging == nil && model.trashUndo.isEmpty,
               "archived \(archived()), dragging \(model.dragging != nil)")

        _ = await overTrash()
        drag.end(task, model: model)
        await pause(900)
        report("TRASH", "drop archives", archived() && model.dragging == nil && !drag.isActive && drag.geometry.trash == nil,
               "archived \(archived()), dragging \(model.dragging != nil)")
        SnapshotRunner.press("z", [.command])
        await pause()
        report("TRASH", "drop undone", model.tasks.first { $0.id == task.id }?.laneId == doing.id, "not back")

        // Leaving the board mid-drag (a shortcut while the mouse is down) removes the card's view, and
        // with it the end of its gesture: the drag must not stay behind.
        for (name, leave) in [
            ("switch project", { model.destination = .project(model.projects[1].id) }),
            ("switch tab", { model.projectTab = .overview }),
        ] as [(String, () -> Void)] {
            model.destination = .project(project.id)
            model.projectTab = .workItems
            await pause()
            await move(to: CGPoint(x: grab.x + 20, y: grab.y + 20))
            let started = model.dragging != nil
            leave()
            await pause(900)
            report("TRASH", "\(name) mid-drag", started && model.dragging == nil && !drag.isActive && drag.geometry.trash == nil,
                   "started \(started), dragging \(model.dragging != nil), trash \(drag.geometry.trash != nil)")
            // Clear what a failed case left behind, so the next one starts clean.
            drag.end(task, model: model)
            await pause(600)
        }
        model.destination = .project(project.id)
        model.projectTab = .workItems
        await pause()
    }

    // MARK: - Help

    private static func checkHelp(window: NSWindow, output: URL) async {
        let sections = HelpContent.sections
        let ids = sections.map(\.id)
        report("HELP", "sections",
               ids == ["projects", "board", "tasks", "modules", "labels", "search", "shortcuts", "data"], "\(ids)")
        let empty = sections.filter { $0.summary.isEmpty || $0.steps.isEmpty || $0.example.isEmpty }.map(\.id)
        report("HELP", "complete", empty.isEmpty, "\(empty)")
        func helpWindows() -> [NSWindow] { NSApp.windows.filter { $0.title == "Справка" && $0.isVisible } }

        window.makeKeyAndOrderFront(nil)
        SnapshotRunner.press("?", [.command])
        await pause(1200)
        report("HELP", "⌘? opens", helpWindows().count == 1, "\(helpWindows().count) windows")
        window.makeKeyAndOrderFront(nil)
        SnapshotRunner.press("?", [.command])
        await pause(900)
        report("HELP", "one window", helpWindows().count == 1, "\(helpWindows().count) windows")
        if let help = helpWindows().first {
            func splitViews(in view: NSView) -> [NSSplitView] {
                ((view as? NSSplitView).map { [$0] } ?? []) + view.subviews.flatMap(splitViews(in:))
            }
            // Narrower than this, the longest section names are cut off.
            // The list is the item narrower than the window; the text's item lies under all of it.
            let list = help.contentView.flatMap { content in
                splitViews(in: content).first?.subviews
                    .filter { "\(type(of: $0))".contains("ItemViewWrapper") }.map(\.frame.width).min()
            } ?? 0
            report("HELP", "section names fit", list >= 200, "list is \(list) wide")
            for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                NSApp.appearance = NSAppearance(named: appearance)
                await pause()
                SnapshotRunner.capture(help, to: output.appending(path: "help-\(mode).png"))
            }
            NSApp.appearance = NSAppearance(named: .aqua)
            help.close()
        }
        await pause()
    }

    // MARK: - Settings button

    private static func checkSettingsButton(model: AppModel, window: NSWindow, output: URL) async {
        func settingsWindows() -> [NSWindow] {
            NSApp.windows.filter { $0.isVisible && ($0.identifier?.rawValue.contains("Settings") ?? false) }
        }
        settingsWindows().forEach { $0.close() }
        model.destination = .project(model.projects[0].id)
        model.isSidebarVisible = true
        window.makeKeyAndOrderFront(nil)
        await pause(900)
        SnapshotRunner.capture(window, to: output.appending(path: "sidebar-header.png"))
        // The third round button of the sidebar's top row, after the sidebar button and the (i).
        await click(NSPoint(x: 155, y: window.frame.height - TrafficLights.center.y), in: window)
        await pause(1200)
        report("SETTINGS", "button opens", settingsWindows().count == 1, "\(settingsWindows().count) windows")
        settingsWindows().forEach { $0.close() }
        await pause()
    }

    // MARK: - Column widths

    private static func checkWidths(model: AppModel, window: NSWindow, output: URL) async {
        let two = LaneWidths.layout(laneIDs: ["a", "b"], overrides: [:], room: 1000)
        report("WIDTHS", "automatic", two.byLane == ["a": 300, "b": 300] && two.automatic == 300, "\(two)")
        let four = LaneWidths.layout(laneIDs: ["a", "b", "c", "d"], overrides: ["a": 500], room: 1220)
        report("WIDTHS", "only that one changes", four.byLane == ["a": 500, "b": 300, "c": 300, "d": 300], "\(four)")
        let large = LaneWidths.layout(laneIDs: ["a"], overrides: ["a": 9000], room: 1000)
        let small = LaneWidths.layout(laneIDs: ["a"], overrides: ["a": 10], room: 1000)
        report("WIDTHS", "limits", large.byLane["a"] == 600 && small.byLane["a"] == 240, "\(large) \(small)")

        model.destination = .project(model.projects[0].id)
        model.projectTab = .workItems
        await pause()
        guard let todo = model.lanes.first(where: { $0.status == .todo }),
              let doing = model.lanes.first(where: { $0.status == .doing }),
              let foreign = model.lanes(forProject: model.projects[1].id).first
        else { return report("WIDTHS", "setup", false, "no lanes") }
        func stored() -> [String: Double] {
            model.defaults.dictionary(forKey: SettingKey.laneWidths) as? [String: Double] ?? [:]
        }
        model.setLaneWidth(520, laneID: todo.id)
        model.setLaneWidth(400, laneID: foreign.id)
        await pause()
        report("WIDTHS", "stored", stored() == [todo.id: 520, foreign.id: 400] && model.hasCustomLaneWidths, "\(stored())")
        let shown = model.boardDrag.geometry.lanes[todo.id]?.width ?? 0
        report("WIDTHS", "on the board", abs(shown - 520) < 1, "\(shown)")
        for (mode, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            await pause()
            SnapshotRunner.capture(window, to: output.appending(path: "widths-\(mode).png"))
        }
        NSApp.appearance = NSAppearance(named: .aqua)

        for (name, source, target) in [("into the wide lane", doing, todo), ("past the wide lane", todo, doing)] {
            guard let task = model.visibleTasks(in: source).first else { continue }
            await SnapshotRunner.checkDrop(name, from: source, at: 0, to: target, slot: 1, model: model, window: window, output: output)
            let landed = model.tasks.first { $0.id == task.id }?.laneId
            report("WIDTHS", "drop \(name)", landed == target.id, "wrong lane")
        }

        model.resetLaneWidths()
        await pause()
        report("WIDTHS", "reset", stored() == [foreign.id: 400] && !model.hasCustomLaneWidths, "\(stored())")
        model.setLaneWidth(nil, laneID: foreign.id)
    }

    // MARK: - Saving a new task

    private static func checkQuickAdd(model: AppModel, window: NSWindow) async {
        NSApp.appearance = NSAppearance(named: .aqua)
        model.defaults.set(WorkLayout.kanban.rawValue, forKey: SettingKey.workLayout)
        guard model.projects.count > 1 else { return report("QUICKADD", "setup", false, "needs two projects") }
        let project = model.projects[0]
        func open() async {
            model.destination = .project(project.id)
            model.projectTab = .workItems
            model.selectedTaskID = nil
            model.addingTaskInLaneID = nil
            await pause()
        }
        await open()
        guard let lane = model.lanes.first(where: { $0.status == .todo }),
              let other = model.lanes.first(where: { $0.status == .doing })
        else { return report("QUICKADD", "setup", false, "no lanes") }
        func all() -> [TaskItem] { model.tasks(forProject: project.id) }
        func created(_ title: String) -> [TaskItem] { all().filter { $0.title == title } }
        func start(_ title: String) async {
            model.addingTaskInLaneID = lane.id
            await pause()
            model.newTaskTitle = title
            await pause(200)
        }

        await start("QA one")
        model.addingTaskInLaneID = nil
        await pause()
        report("QUICKADD", "close saves", created("QA one").map(\.laneId) == [lane.id], "\(created("QA one").count) created")

        var count = all().count
        await start("   ")
        model.addingTaskInLaneID = nil
        await pause()
        report("QUICKADD", "blank", all().count == count && model.addingTaskInLaneID == nil, "\(count) -> \(all().count)")

        count = all().count
        await start("QA two")
        model.cancelNewTask()
        await pause()
        report("QUICKADD", "cancel", all().count == count && model.addingTaskInLaneID == nil, "\(count) -> \(all().count)")

        await start("QA three")
        model.addingTaskInLaneID = other.id
        await pause()
        report("QUICKADD", "other lane", created("QA three").map(\.laneId) == [lane.id] && model.newTaskTitle.isEmpty,
               "\(created("QA three").count) created, title '\(model.newTaskTitle)'")
        model.addingTaskInLaneID = nil

        if let module = model.modules.first {
            model.moduleFilter = module.id
            await start("QA four")
            model.destination = .project(model.projects[1].id)
            await pause()
            report("QUICKADD", "switch project", created("QA four").map(\.moduleId) == [module.id],
                   "\(created("QA four").map(\.moduleId))")
        } else {
            report("QUICKADD", "switch project", false, "no module in the seed")
        }
        await open()

        // The filter can change under an open field (a sidebar click does): the task keeps the module it was started in.
        if let module = model.modules.first {
            model.moduleFilter = module.id
            await start("QA filter")
            model.moduleFilter = nil
            model.addingTaskInLaneID = nil
            await pause()
            report("QUICKADD", "filter changed", created("QA filter").map(\.moduleId) == [module.id],
                   "\(created("QA filter").map(\.moduleId))")
        }

        await start("QA quit")
        NotificationCenter.default.post(name: NSApplication.willTerminateNotification, object: NSApp)
        await pause()
        report("QUICKADD", "quit", created("QA quit").count == 1 && model.addingTaskInLaneID == nil,
               "\(created("QA quit").count) created")
        model.addingTaskInLaneID = nil

        // The real field, with the keyboard.
        for (name, command, expected) in [
            ("return", #selector(NSResponder.insertNewline(_:)), 1),
            ("escape", #selector(NSResponder.cancelOperation(_:)), 0),
        ] {
            await open()
            model.addingTaskInLaneID = lane.id
            await pause()
            guard let editor = window.firstResponder as? NSTextView else {
                report("QUICKADD", name, false, "field has no keyboard")
                continue
            }
            let title = "QA \(name)"
            editor.insertText(title, replacementRange: editor.selectedRange())
            await pause(300)
            editor.doCommand(by: command)
            await pause()
            report("QUICKADD", name, created(title).count == expected && model.addingTaskInLaneID == nil,
                   "\(created(title).count) created, field open \(model.addingTaskInLaneID != nil)")
        }

        // Another window or app taking over changes nothing: the field stays, the text is not saved.
        await open()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        await pause()
        model.addingTaskInLaneID = lane.id
        await pause()
        (window.firstResponder as? NSTextView)?.insertText("QA away", replacementRange: NSRange(location: NSNotFound, length: 0))
        await pause(300)
        model.openHelp()
        await pause(1200)
        let stillOpen = model.addingTaskInLaneID == lane.id && created("QA away").isEmpty
        let wasKey = NSApp.windows.contains { $0.isKeyWindow && $0 !== window }
        NSApp.windows.first { $0.title == "Справка" }?.close()
        window.makeKeyAndOrderFront(nil)
        await pause()
        report("QUICKADD", "another window", stillOpen && model.addingTaskInLaneID == lane.id && created("QA away").isEmpty,
               "open \(model.addingTaskInLaneID == lane.id), \(created("QA away").count) created, other window was key \(wasKey)")
        FileHandle.standardError.write(Data("QUICKADD another window: help took the keyboard \(wasKey)\n".utf8))
        model.cancelNewTask()

        // Clicking away, with the field above and below the cards.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        for position in [NewTaskPosition.top, .bottom] {
            model.defaults.set(position.rawValue, forKey: SettingKey.newTaskPosition)

            await open()
            await start("QA empty \(position.rawValue)")
            if let frame = model.boardDrag.geometry.lanes[other.id],
               let point = windowPoint(CGPoint(x: frame.midX, y: frame.maxY - 24), model: model, window: window) {
                await click(point, in: window)
            }
            report("QUICKADD", "click empty \(position.rawValue)",
                   created("QA empty \(position.rawValue)").count == 1 && model.addingTaskInLaneID == nil,
                   "\(created("QA empty \(position.rawValue)").count) created, field open \(model.addingTaskInLaneID != nil)")

            await open()
            // A card in the same lane as the field: the one most likely to move when the field closes.
            // In Progress is short, so the field is on screen below the cards too (lanes build lazily).
            let title = "QA card \(position.rawValue)"
            let card = model.visibleTasks(in: other).first
            model.addingTaskInLaneID = other.id
            await pause()
            model.newTaskTitle = title
            await pause(200)
            var wasFront = false
            if let card, let frame = model.boardDrag.geometry.cards[card.id],
               let point = windowPoint(CGPoint(x: frame.maxX - 14, y: frame.maxY - 8), model: model, window: window) {
                // Read before the click: the window can come to the front while the click is on its way.
                wasFront = NSApp.isActive && window.isKeyWindow
                await click(point, in: window)
            }
            report("QUICKADD", "click card \(position.rawValue)",
                   created(title).map(\.laneId) == [other.id] && model.addingTaskInLaneID == nil,
                   "\(created(title).count) created, field open \(model.addingTaskInLaneID != nil)")
            // Selecting by a posted click works only while the app is frontmost.
            if wasFront {
                report("QUICKADD", "click card selects \(position.rawValue)", model.selectedTaskID == card?.id, "other selection")
            } else {
                FileHandle.standardError.write(Data("QUICKADD click card selects \(position.rawValue): SKIPPED app not frontmost\n".utf8))
            }
        }
        model.defaults.set(NewTaskPosition.bottom.rawValue, forKey: SettingKey.newTaskPosition)
        model.addingTaskInLaneID = nil
        model.selectedTaskID = nil
        await pause()
    }
}
#endif
