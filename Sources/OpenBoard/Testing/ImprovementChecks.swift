#if TEST_TOOLS
// Behavior checks for the fork's additions. Run by SnapshotRunner on a seeded store in /tmp.
import AppKit
import OpenBoardCore

enum ImprovementChecks {
    static func run(model: AppModel, window: NSWindow, output: URL) async {
        await checkQuickAdd(model: model, window: window)
        await checkWidths(model: model, window: window, output: output)
        await checkHelp(window: window, output: output)
    }

    // MARK: - Helpers

    private static func report(_ prefix: String, _ name: String, _ passed: Bool, _ seen: @autoclosure () -> String = "") {
        let line = "\(prefix) \(name): " + (passed ? "PASS" : "FAIL \(seen())")
        FileHandle.standardError.write(Data((line + "\n").utf8))
    }

    private static func pause(_ milliseconds: Int = 500) async {
        try? await Task.sleep(for: .milliseconds(milliseconds))
    }

    /// A point of the board's coordinate space (top-left origin) in window coordinates.
    private static func windowPoint(_ point: CGPoint, model: AppModel, window: NSWindow) -> NSPoint? {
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

    private static func click(_ location: NSPoint, in window: NSWindow) async {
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
