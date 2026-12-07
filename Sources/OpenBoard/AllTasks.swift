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

    /// Project by project, and within one by its lanes; `tasks` keeps its order inside each lane.
    static func ordered(_ tasks: [TaskItem], projects: [Project], lanes: [String: [Lane]]) -> [TaskItem] {
        let byLane = Dictionary(grouping: tasks, by: \.laneId)
        return projects.flatMap { project in
            (lanes[project.id] ?? []).flatMap { byLane[$0.id] ?? [] }
        }
    }
}
