import OpenBoardCore

/// The All Tasks board: every project's cards in one column per status. The columns are `Lane` values
/// that exist only on screen, so the board, dragging, the trash, and column widths treat them like any
/// lane. Their ids never reach the store.
enum AllTasks {
    static let columns: [Lane] = [TaskStatus.backlog, .todo, .doing, .done].map { column($0) }

    static func column(_ status: TaskStatus) -> Lane {
        Lane(id: columnID(status), projectId: "", name: status.title, status: status, sortOrder: 0)
    }

    static func columnID(_ status: TaskStatus) -> String {
        "all.\(status)"
    }

    static func isColumn(_ lane: Lane) -> Bool {
        lane.projectId.isEmpty
    }

    /// Where among `others` (the column without the card) the card may be put: inside its own project's
    /// cards, or at the one point where they would start. `nil` when its project has no such lane.
    static func slots(
        for task: TaskItem, in status: TaskStatus, others: [TaskItem], projects: [Project], lanes: [Lane]
    ) -> ClosedRange<Int>? {
        guard lanes.contains(where: { $0.status == status }) else { return nil }
        let own = others.indices.filter { others[$0].projectId == task.projectId }
        if let first = own.first, let last = own.last { return first...(last + 1) }
        let order = projects.map(\.id)
        let position = order.firstIndex(of: task.projectId) ?? order.count
        let start = others.count { (order.firstIndex(of: $0.projectId) ?? order.count) < position }
        return start...start
    }

    /// The real lane and place for a card dropped at `slot`: beside the neighbor of its project, staying
    /// in its own lane when either neighbor is there. `laneTasks` are the project's unarchived tasks; the
    /// index counts the lane's tasks without the moved one.
    static func landing(
        of task: TaskItem, slot: Int, others: [TaskItem], status: TaskStatus, lanes: [Lane], laneTasks: [TaskItem]
    ) -> (lane: Lane, index: Int)? {
        func neighbor(_ index: Int) -> TaskItem? {
            others.indices.contains(index) && others[index].projectId == task.projectId ? others[index] : nil
        }
        let above = neighbor(slot - 1)
        let below = neighbor(slot)
        let kept = above?.laneId == task.laneId || below?.laneId == task.laneId
        let laneID = kept ? task.laneId : above?.laneId ?? below?.laneId
        guard let lane = lanes.first(where: { laneID == nil ? $0.status == status : $0.id == laneID }) else { return nil }
        let ids = laneTasks.filter { $0.laneId == lane.id && $0.id != task.id }.map(\.id)
        if let above, above.laneId == lane.id, let index = ids.firstIndex(of: above.id) { return (lane, index + 1) }
        if let below, below.laneId == lane.id, let index = ids.firstIndex(of: below.id) { return (lane, index) }
        return (lane, 0)
    }

    /// Project by project, and within one by its lanes; `tasks` keeps its order inside each lane.
    static func ordered(_ tasks: [TaskItem], projects: [Project], lanes: [String: [Lane]]) -> [TaskItem] {
        let byLane = Dictionary(grouping: tasks, by: \.laneId)
        return projects.flatMap { project in
            (lanes[project.id] ?? []).flatMap { byLane[$0.id] ?? [] }
        }
    }
}
