#if TEST_TOOLS
// A card dragged into Done goes to the top, when Settings ask for it.
import Foundation
import OpenBoardCore

enum DoneTopChecks {
    static func run(model: AppModel) async {
        func settle() async { await ImprovementChecks.pause(300) }
        func report(_ name: String, _ passed: Bool, _ seen: @autoclosure () -> String = "") {
            ImprovementChecks.report("DONETOP", name, passed, seen())
        }
        func order(_ lane: Lane) -> [String] { model.tasks(in: lane).map(\.title).filter { $0.hasPrefix("DT ") } }

        let website = model.projects[0]
        model.destination = .project(website.id)
        await settle()
        guard let todo = model.lanes.first(where: { $0.status == .todo }),
              let done = model.lanes.first(where: { $0.status == .done })
        else { return report("setup", false, "no lanes") }
        model.defaults.set(true, forKey: SettingKey.finishedGoOnTop)
        for title in ["DT one", "DT two", "DT three"] { model.addTask(titled: title, in: done, module: nil) }
        model.addTask(titled: "DT mover", in: todo, module: nil)
        await settle()
        func mover() -> TaskItem? { model.tasks.first { $0.title == "DT mover" } }
        guard let first = mover() else { return report("setup", false, "no task") }
        let before = model.tasks(in: done).filter { !$0.title.hasPrefix("DT ") }.count

        model.drop(first.id, in: done, at: before + 2)
        await settle()
        report("dropped into Done goes to the top", order(done) == ["DT mover", "DT one", "DT two", "DT three"], "\(order(done))")
        report("and is done", mover()?.status == .done && mover()?.completedAt != nil, "\(String(describing: mover()?.status))")

        // The index counts the lane without the card being moved.
        let slot = model.tasks(in: done).filter { $0.title != "DT mover" }.firstIndex { $0.title == "DT two" } ?? 0
        model.drop(first.id, in: done, at: slot)
        await settle()
        report("inside Done it can be put anywhere", order(done) == ["DT one", "DT mover", "DT two", "DT three"], "\(order(done))")

        model.defaults.set(false, forKey: SettingKey.finishedGoOnTop)
        model.moveTask(first.id, to: todo, at: 0)
        await settle()
        model.drop(first.id, in: done, at: before + 2)
        await settle()
        report("with the setting off the drop place counts", order(done) == ["DT one", "DT two", "DT mover", "DT three"], "\(order(done))")

        model.defaults.set(true, forKey: SettingKey.finishedGoOnTop)
        model.moveTask(first.id, to: todo, at: 0)
        await settle()
        model.destination = .allTasks
        await settle()
        let column = AllTasks.column(.done)
        model.moveOnAllTasks(first.id, to: .done, slot: 3, among: model.tasks(in: column))
        await settle()
        model.destination = .project(website.id)
        await settle()
        report("on All Tasks too", model.tasks(in: done).first?.title == "DT mover", "\(order(done))")

        for task in model.tasks where task.title.hasPrefix("DT ") { model.deleteTask(task) }
        await settle()
    }
}
#endif
