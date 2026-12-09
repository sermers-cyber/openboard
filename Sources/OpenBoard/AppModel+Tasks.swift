import Foundation
import OpenBoardCore
import SwiftUI

/// Work items, and export and import.
extension AppModel {
    // MARK: Tasks

    var newTasksGoOnTop: Bool {
        defaults.choice(SettingKey.newTaskPosition, default: NewTaskPosition.bottom) == .top
    }

    /// A column's + and New task: the inline field on a project's board, the sheet on All Tasks.
    func addTask(to lane: Lane) {
        if AllTasks.isColumn(lane) {
            beginNewTask(in: lane)
        } else {
            addingTaskInLaneID = lane.id
        }
    }

    /// Opens the "New work item" sheet for `lane`, or the first To Do lane of the project on screen
    /// (from Home, the one whose page the sidebar shows).
    func beginNewTask(in lane: Lane? = nil) {
        // A work item waiting behind the New Project page comes first: starting over would lose it.
        if pendingTaskDraft != nil {
            cancelNewProject()
            return
        }
        if isAllTasks, lane.map(AllTasks.isColumn) ?? true, !projects.isEmpty {
            beginNewTaskOnAllTasks(status: lane?.status ?? .todo)
            return
        }
        let projectID = lane?.projectId ?? selectedProject?.id ?? spaceProject?.id ?? projects.first?.id
        guard let projectID else {
            beginNewProject()
            return
        }
        let projectLanes = lanes(forProject: projectID)
        let target = lane ?? projectLanes.first { $0.status == .todo } ?? projectLanes.first
        guard let target else { return }
        var draft = TaskDraft(projectID: projectID, laneID: target.id)
        if projectID == selectedProject?.id {
            draft.moduleID = moduleFilter
        }
        taskDraft = draft
    }

    /// A work item waiting behind the New Project page lives only in memory: write its text down.
    func keepPendingTask() {
        guard let draft = pendingTaskDraft, !draft.title.isEmpty || !draft.notes.isEmpty else { return }
        defaults.set([draft.title, draft.notes], forKey: SettingKey.unfinishedTask)
    }

    /// All Tasks has no project of its own: the sheet starts on the one chosen there last, or none.
    private func beginNewTaskOnAllTasks(status: TaskStatus) {
        var draft = TaskDraft(projectID: "", laneID: "")
        draft.pickedStatus = status
        if let last = defaults.string(forKey: SettingKey.allTasksProject), projects.contains(where: { $0.id == last }) {
            setProject(last, of: &draft)
        }
        if let kept = defaults.stringArray(forKey: SettingKey.unfinishedTask), kept.count == 2 {
            (draft.title, draft.notes) = (kept[0], kept[1])
            defaults.removeObject(forKey: SettingKey.unfinishedTask)
        }
        taskDraft = draft
    }

    /// Moves a draft to another project, keeping what was written and the status. Labels and module
    /// belong to a project, so they are cleared.
    func setProject(_ projectID: String, of draft: inout TaskDraft) {
        // A lane picked by hand says the status; a stand-in doesn't.
        let current = draft.laneID == draft.standInLaneID
            ? nil : lanes(forProject: draft.projectID).first { $0.id == draft.laneID }?.status
        let status = current ?? draft.pickedStatus ?? .todo
        let available = lanes(forProject: projectID)
        let match = available.first { $0.status == status }
        let lane = match ?? available.first { $0.status == .todo } ?? available.first
        draft.projectID = projectID
        draft.laneID = lane?.id ?? ""
        draft.standInLaneID = match == nil ? lane?.id : nil
        draft.pickedStatus = status
        draft.labelIDs = []
        draft.moduleID = nil
    }

    /// Creates the task described by `draft`. Returns `false` and shows the error when the store refuses.
    @discardableResult
    func create(_ draft: TaskDraft) -> Bool {
        guard var task = attempt({ try store.createTask(laneId: draft.laneID, title: draft.title, atTop: newTasksGoOnTop) })
        else { return false }
        task.notes = draft.notes
        task.kind = draft.kind
        task.priority = draft.priority
        task.dueDate = draft.dueDate
        task.moduleId = draft.moduleID
        attempt { try store.updateTask(task: task) }
        if !draft.labelIDs.isEmpty {
            attempt { try store.setTaskLabels(taskId: task.id, labelIds: Array(draft.labelIDs)) }
        }
        if draft.pickedStatus != nil { defaults.set(draft.projectID, forKey: SettingKey.allTasksProject) }
        reloadTasks()
        return true
    }

    /// Opens a work item in the large sheet, the one New work item uses.
    func openInSheet(_ task: TaskItem) {
        taskDraft = TaskDraft(editing: task)
    }

    /// Saves the sheet's edits to the work item it opened. Returns `false` for an empty title.
    @discardableResult
    func apply(_ draft: TaskDraft) -> Bool {
        guard let id = draft.editingTaskID, let task = tasks.first(where: { $0.id == id }) else { return false }
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return false }
        var edited = task
        edited.title = title
        edited.notes = draft.notes
        edited.kind = draft.kind
        edited.priority = draft.priority
        edited.dueDate = draft.dueDate
        edited.moduleId = draft.moduleID
        save(edited)
        if Set(task.labelIds) != draft.labelIDs {
            attempt { try store.setTaskLabels(taskId: id, labelIds: Array(draft.labelIDs)) }
        }
        if draft.laneID != task.laneId, let lane = lanes(forProject: task.projectId).first(where: { $0.id == draft.laneID }) {
            moveTask(id, to: lane, at: 0)
        }
        reloadTasks()
        return true
    }

    @discardableResult
    func addTask(titled title: String, in lane: Lane, module: String?) -> Bool {
        guard var task = attempt({ try store.createTask(laneId: lane.id, title: title, atTop: newTasksGoOnTop) })
        else { return false }
        if let module {
            task.moduleId = module
            attempt { try store.updateTask(task: task) }
        }
        reloadTasks()
        return true
    }

    /// `index` counts the lane's tasks without the moved one.
    func moveTask(_ taskID: String, to lane: Lane, at index: Int) {
        let position = storePosition(of: index, in: lane, moving: taskID)
        attempt { try store.moveTask(id: taskID, laneId: lane.id, index: position) }
        reloadTasks()
    }

    /// Whether a card coming into a Done lane goes to the top of it (Settings > Board).
    var finishedGoOnTop: Bool {
        defaults.bool(forKey: SettingKey.finishedGoOnTop)
    }

    /// A card dropped in a lane at `index`. One coming into a Done lane goes to the top when the setting
    /// says so; a card already there can still be put anywhere.
    func drop(_ taskID: String, in lane: Lane, at index: Int) {
        let comesIn = tasks.first { $0.id == taskID }.map { $0.laneId != lane.id } ?? false
        moveTask(taskID, to: lane, at: finishedGoOnTop && lane.status == .done && comesIn ? 0 : index)
    }

    /// A drop on All Tasks: `others` are the column's cards without the moved one.
    func moveOnAllTasks(_ taskID: String, to status: TaskStatus, slot: Int, among others: [TaskItem]) {
        if finishedGoOnTop, status == .done, let task = tasks.first(where: { $0.id == taskID }), task.status != .done {
            setStatus(.done, of: task)
            return
        }
        guard let task = tasks.first(where: { $0.id == taskID }),
              let place = AllTasks.landing(of: task, slot: slot, others: others, status: status,
                                           lanes: lanes(forProject: task.projectId),
                                           laneTasks: tasks.filter { $0.projectId == task.projectId })
        else { return }
        moveTask(taskID, to: place.lane, at: place.index)
    }

    /// The store counts a lane's archived tasks too, which the board doesn't show.
    private func storePosition(of index: Int, in lane: Lane, moving taskID: String) -> UInt32 {
        func others(_ all: [TaskItem]) -> [TaskItem] {
            all.filter { $0.laneId == lane.id && $0.id != taskID }
        }
        let shown = others(tasks(forProject: lane.projectId))
        let hidden = others(archivedTasks(forProject: lane.projectId))
        let index = max(index, 0)
        guard index < shown.count else { return UInt32(shown.count + hidden.count) }
        return UInt32(index + hidden.filter { $0.sortOrder < shown[index].sortOrder }.count)
    }

    func canMove(_ task: TaskItem, byLanes offset: Int) -> Bool {
        let order = lanes(forProject: task.projectId)
        guard let index = order.firstIndex(where: { $0.id == task.laneId }) else { return false }
        return order.indices.contains(index + offset)
    }

    func move(_ task: TaskItem, byLanes offset: Int) {
        let order = lanes(forProject: task.projectId)
        guard let index = order.firstIndex(where: { $0.id == task.laneId }),
              order.indices.contains(index + offset)
        else { return }
        moveTask(task.id, to: order[index + offset], at: 0)
    }

    func setStatus(_ status: TaskStatus, of task: TaskItem) {
        attempt { try store.setTaskStatus(id: task.id, status: status) }
        reloadTasks()
    }

    func setPriority(_ priority: Priority, of task: TaskItem) {
        var edited = task
        edited.priority = priority
        save(edited)
    }

    /// Saves edits from the inspector without reloading, so nothing reorders while someone types.
    /// Saves a title edited in place. An empty title keeps the old one.
    func renameTask(_ task: TaskItem, to title: String) {
        renamingTaskID = nil
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != task.title else { return }
        var edited = task
        edited.title = trimmed
        save(edited)
    }

    /// Selects the task, or starts renaming it when it is already selected (like a name in Finder).
    func clickTitle(of task: TaskItem) {
        if selectedTaskID == task.id {
            renamingTaskID = task.id
        } else {
            selectedTaskID = task.id
        }
    }

    func save(_ task: TaskItem) {
        guard let index = tasks.firstIndex(where: { $0.id == task.id }) else {
            saveTextOfHidden(task)
            return
        }
        guard tasks[index] != task,
              !task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let saved = attempt({ try store.updateTask(task: task) })
        else { return }
        replaceLocally(saved, at: index)
    }

    /// A task that left the page before its panel saved: only the typed text is taken from the panel.
    private func saveTextOfHidden(_ task: TaskItem) {
        guard var stored = tasks(forProject: task.projectId).first(where: { $0.id == task.id }),
              stored.title != task.title || stored.notes != task.notes,
              !task.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }
        stored.title = task.title
        stored.notes = task.notes
        attempt { try store.updateTask(task: stored) }
    }

    /// Marks a just-dropped task so its card skips the move animation while the board settles.
    func settle(_ taskID: String) {
        settlingTaskID = taskID
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            if self?.settlingTaskID == taskID { self?.settlingTaskID = nil }
        }
    }

    func endDrag() {
        dragging = nil
    }

    /// Deletes at once, or asks first when "Ask before deleting tasks" is on.
    func requestDelete(_ task: TaskItem) {
        if defaults.bool(forKey: SettingKey.confirmDeletes) {
            taskPendingDeletion = task
        } else {
            deleteTask(task)
        }
    }

    /// Hides the task from the board; it waits in the project's archive until restored.
    func archiveTask(_ task: TaskItem) {
        if selectedTaskID == task.id { selectedTaskID = nil }
        attempt { try store.archiveTask(id: task.id) }
        reloadTasks()
        reloadPins()
    }

    /// Archives a card dropped on the board's trash, remembering it for ⌘Z.
    func trash(_ task: TaskItem) {
        let wasPinned = pins(forProject: task.projectId).contains { $0.kind == .task && $0.itemId == task.id }
        archiveTask(task)
        trashUndo.append(TrashedTask(id: task.id, projectID: task.projectId, wasPinned: wasPinned))
    }

    /// Brings back the last trashed card that is still in the archive. `false` when there is none.
    @discardableResult
    func undoTrash() -> Bool {
        while let step = trashUndo.popLast() {
            guard projects.contains(where: { $0.id == step.projectID }),
                  let task = archivedTasks(forProject: step.projectID).first(where: { $0.id == step.id })
            else { continue }
            restoreTask(task)
            if step.wasPinned { pin(.task, step.id) }
            return true
        }
        return false
    }

    /// Edit › Undo: the text being edited first, otherwise the last card sent to the trash.
    func undo() {
        undo(from: (NSApp.keyWindow ?? NSApp.mainWindow)?.firstResponder)
    }

    func undo(from responder: NSResponder?) {
        if !(responder is NSText), undoTrash() { return }
        NSApp.sendAction(Selector(("undo:")), to: nil, from: nil)
    }

    func restoreTask(_ task: TaskItem) {
        attempt { try store.restoreTask(id: task.id) }
        reloadTasks()
    }

    func archivedTasks(forProject projectID: String) -> [TaskItem] {
        attempt { try store.archivedTasks(projectId: projectID) } ?? []
    }

    func deleteTask(_ task: TaskItem) {
        attempt { try store.deleteTask(id: task.id) }
        reloadTasks()
        reloadPins()
    }

    // MARK: Export and import

    func exportJSON() -> String? {
        attempt { try store.exportJson() }
    }

    func importJSON(_ json: String, mode: ImportMode) -> ImportSummary? {
        let summary = attempt { try store.importJson(json: json, mode: mode) }
        reload()
        return summary
    }
}
