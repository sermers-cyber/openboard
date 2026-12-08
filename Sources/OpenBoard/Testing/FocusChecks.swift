#if TEST_TOOLS
// A click on a column's + must leave the keyboard in the new task's field.
import AppKit
import OpenBoardCore

enum FocusChecks {
    static func run(model: AppModel, window: NSWindow) async {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        model.defaults.set(WorkLayout.kanban.rawValue, forKey: SettingKey.workLayout)
        let before = model.defaults.string(forKey: SettingKey.newTaskPosition)
        defer { model.defaults.set(before, forKey: SettingKey.newTaskPosition) }
        for project in model.projects.prefix(2) {
            for position in [NewTaskPosition.bottom, .top] {
                model.defaults.set(position.rawValue, forKey: SettingKey.newTaskPosition)
                model.destination = .project(project.id)
                model.projectTab = .workItems
                model.selectedTaskID = nil
                model.cancelNewTask()
                window.makeFirstResponder(nil)
                await ImprovementChecks.pause(800)
                for lane in model.lanes {
                    let name = "\(project.name) \(lane.name) \(position.rawValue) (\(model.tasks(in: lane).count) cards)"
                    guard let frame = model.boardDrag.geometry.lanes[lane.id],
                          let plus = ImprovementChecks.windowPoint(
                              CGPoint(x: frame.maxX - 53, y: frame.minY + 22), model: model, window: window),
                          window.contentView?.bounds.contains(plus) == true
                    else { continue }
                    await ImprovementChecks.click(plus, in: window)
                    let opened = model.addingTaskInLaneID == lane.id
                    let editor = window.firstResponder as? NSTextView
                    editor?.insertText("typed", replacementRange: NSRange(location: NSNotFound, length: 0))
                    await ImprovementChecks.pause(200)
                    let seen = (editor?.visibleRect.height ?? 0) > 0
                    ImprovementChecks.report("FOCUS", name, opened && seen && model.newTaskTitle == "typed",
                                             "opened \(opened), on screen \(seen), responder \(type(of: window.firstResponder as Any)), title '\(model.newTaskTitle)'")
                    model.cancelNewTask()
                    window.makeFirstResponder(nil)
                    await ImprovementChecks.pause()
                }
            }
        }
        await userLike(model: model, window: window)
        await scrolledAway(model: model, window: window)
        // All Tasks opens the sheet; its title must take the keyboard too.
        model.destination = .allTasks
        await ImprovementChecks.pause(800)
        if let column = AllTasks.columns.first(where: { $0.status == .todo }) {
            model.addTask(to: column)
            await ImprovementChecks.pause(1200)
            let sheet = window.attachedSheet
            let editor = sheet?.firstResponder as? NSTextView
            ImprovementChecks.report("FOCUS", "All Tasks sheet", editor != nil,
                                     "sheet \(sheet != nil), responder \(String(describing: sheet?.firstResponder))")
            model.taskDraft = nil
            await ImprovementChecks.pause(800)
        }
    }

    /// With new tasks going on top, a long lane scrolled to its end still brings the field into view.
    private static func scrolledAway(model: AppModel, window: NSWindow) async {
        model.defaults.set(NewTaskPosition.top.rawValue, forKey: SettingKey.newTaskPosition)
        model.destination = .project(model.projects[0].id)
        model.projectTab = .workItems
        model.selectedTaskID = nil
        await ImprovementChecks.pause(800)
        guard let todo = model.lanes.first(where: { $0.status == .todo }),
              let frame = model.boardDrag.geometry.lanes[todo.id],
              let middle = ImprovementChecks.windowPoint(CGPoint(x: frame.midX, y: frame.midY), model: model, window: window),
              let scroll = window.contentView?.hitTest(middle)?.enclosingScrollView,
              let document = scroll.documentView
        else { return ImprovementChecks.report("FOCUS", "scrolled setup", false, "no lane scroll view") }
        for _ in 0..<3 {
            document.scroll(NSPoint(x: 0, y: document.isFlipped ? document.bounds.height : 0))
            await ImprovementChecks.pause(300)
        }
        let moved = scroll.contentView.bounds.minY
        guard let plus = ImprovementChecks.windowPoint(
            CGPoint(x: frame.maxX - 53, y: frame.minY + 22), model: model, window: window)
        else { return ImprovementChecks.report("FOCUS", "scrolled setup", false, "no plus") }
        await ImprovementChecks.click(plus, in: window)
        let editor = window.firstResponder as? NSTextView
        editor?.insertText("typed", replacementRange: NSRange(location: NSNotFound, length: 0))
        await ImprovementChecks.pause(200)
        let seen = (editor?.visibleRect.height ?? 0) > 0
        ImprovementChecks.report("FOCUS", "+ on a lane scrolled away", moved > 100 && seen && model.newTaskTitle == "typed",
                                 "scrolled \(Int(moved)), on screen \(seen), title '\(model.newTaskTitle)'")
        model.cancelNewTask()
        window.makeFirstResponder(nil)
        await ImprovementChecks.pause()
    }

    /// A small board, like a new user's: an empty lane, "New task", and a click while something else has the keyboard.
    private static func userLike(model: AppModel, window: NSWindow) async {
        model.defaults.set(NewTaskPosition.bottom.rawValue, forKey: SettingKey.newTaskPosition)
        model.destination = .project(model.projects[1].id)
        model.projectTab = .workItems
        await ImprovementChecks.pause(800)
        model.createLane(named: "FOCUS empty")
        await ImprovementChecks.pause(800)
        guard let empty = model.lanes.first(where: { $0.name == "FOCUS empty" }),
              let doing = model.lanes.first(where: { $0.status == .doing })
        else { return ImprovementChecks.report("FOCUS", "user setup", false, "no lanes") }

        func point(_ lane: Lane, newTask: Bool) -> NSPoint? {
            guard let frame = model.boardDrag.geometry.lanes[lane.id] else { return nil }
            var target = CGPoint(x: frame.maxX - 53, y: frame.minY + 22)
            if newTask {
                guard let content = model.boardDrag.geometry.laneContents[lane.id] else { return nil }
                target = CGPoint(x: content.minX + 20, y: content.maxY - 20)
            }
            return ImprovementChecks.windowPoint(target, model: model, window: window)
        }
        func attempt(_ name: String, _ lane: Lane, newTask: Bool = false) async {
            guard let location = point(lane, newTask: newTask) else {
                return ImprovementChecks.report("FOCUS", name, false, "no point")
            }
            await ImprovementChecks.click(location, in: window)
            let opened = model.addingTaskInLaneID == lane.id
            (window.firstResponder as? NSTextView)?.insertText("typed", replacementRange: NSRange(location: NSNotFound, length: 0))
            await ImprovementChecks.pause(200)
            ImprovementChecks.report("FOCUS", name, opened && model.newTaskTitle == "typed",
                                     "opened \(opened), title '\(model.newTaskTitle)'")
        }
        func reset() async {
            model.cancelNewTask()
            model.selectedTaskID = nil
            window.makeFirstResponder(nil)
            await ImprovementChecks.pause()
        }

        await attempt("empty lane +", empty)
        await reset()
        await attempt("New task button", doing, newTask: true)
        await reset()
        await attempt("first +", doing)
        await attempt("+ while another field is open", empty)
        await attempt("+ again on the first lane", doing)
        await reset()
        guard let todo = model.lanes.first(where: { $0.status == .todo }) else { return }
        // Type, click on bare window space (saves and closes), then + again.
        await attempt("round one", doing)
        if let bare = ImprovementChecks.windowPoint(CGPoint(x: 5, y: 400), model: model, window: window) {
            await ImprovementChecks.click(bare, in: window)
        }
        await attempt("+ after clicking away", doing)
        // Return, then +.
        (window.firstResponder as? NSTextView)?.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        await ImprovementChecks.pause()
        await attempt("+ after Return", doing)
        // The same lane's header again, with its field still open.
        await ImprovementChecks.pause()
        await attempt("+ twice on one lane", doing)
        await reset()
        if let task = model.tasks(in: todo).first {
            model.selectedTaskID = task.id
            await ImprovementChecks.pause(1000)
            await attempt("+ with the task panel open", todo)
            await reset()
            model.selectedTaskID = task.id
            await ImprovementChecks.pause(1000)
            if let notes = StressRunner.editors(in: window.contentView).first {
                window.makeFirstResponder(notes)
                await ImprovementChecks.pause()
                await attempt("+ while the panel has the keyboard", todo)
            }
            await reset()
        }
        model.deleteLane(empty)
        await ImprovementChecks.pause()
    }
}
#endif
