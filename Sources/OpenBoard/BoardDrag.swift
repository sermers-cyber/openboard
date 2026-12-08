import AppKit
import OpenBoardCore
import SwiftUI

/// Where lanes, cards, and landing placeholders sit, in the board's coordinate space. Read while a card
/// is dragged and never observed, because it changes on every scroll.
final class BoardGeometry {
    var lanes: [String: CGRect] = [:]
    var laneContents: [String: CGRect] = [:]
    var cards: [String: CGRect] = [:]
    var placeholders: [String: CGRect] = [:]
    var trash: CGRect?
    /// What each column view reported, the latest last. SwiftUI can build a second copy of a column and
    /// drop it at once, in either order, so a copy going away leaves the others' frames in place.
    private var reports: [String: [(reporter: UUID, frame: CGRect?, content: CGRect?)]] = [:]

    func report(lane id: String, frame: CGRect? = nil, content: CGRect? = nil, by reporter: UUID) {
        var list = reports[id] ?? []
        var entry = list.first { $0.reporter == reporter } ?? (reporter, nil, nil)
        if let frame { entry.frame = frame }
        if let content { entry.content = content }
        list.removeAll { $0.reporter == reporter }
        list.append(entry)
        reports[id] = list
        publish(id)
    }

    func forget(lane id: String, by reporter: UUID) {
        reports[id]?.removeAll { $0.reporter == reporter }
        publish(id)
    }

    private func publish(_ id: String) {
        lanes[id] = reports[id]?.compactMap(\.frame).last
        laneContents[id] = reports[id]?.compactMap(\.content).last
    }
}

/// The lifted card under the mouse. Kept apart from the model so a mouse move redraws only this card.
@Observable
final class DragPointer {
    var task: TaskItem?
    var size: CGSize = .zero
    var grabOffset: CGSize = .zero
    var location: CGPoint = .zero
    var isLifted = false
    /// Dropped on the trash: the card shrinks away into it.
    var isVanishing = false
    /// Where the card glides after the mouse comes up: its landing slot, or back home.
    var landing: CGPoint?

    var origin: CGPoint {
        landing ?? CGPoint(x: location.x - grabOffset.width, y: location.y - grabOffset.height)
    }
}

/// Drags cards with a plain gesture instead of system drag and drop. The card stays a live view the
/// whole way, so on release it glides into the placeholder and hands over to the real card in the
/// same frame. System drag and drop drops its drag image the moment the mouse comes up, and the card
/// then reappears somewhere else, which reads as a jump.
final class BoardDrag {
    let pointer = DragPointer()
    let geometry = BoardGeometry()
    var viewportWidth: CGFloat = 0
    var scrollBy: ((CGFloat) -> Void)?
    private var autoScroll: Task<Void, Never>?

    /// A plain curve, not a spring: it ends exactly on time, so the real card takes over without a wait.
    private static let landingMotion = Animation.timingCurve(0.2, 0.9, 0.25, 1, duration: 0.17)
    private static let edgeZone: CGFloat = 64
    /// How far around the trash a release still counts.
    private static let trashReach: CGFloat = 14
    private static let maxScrollStep: CGFloat = 22

    var isActive: Bool {
        pointer.task != nil
    }

    func update(_ task: TaskItem, location: CGPoint, start: CGPoint, model: AppModel) {
        if pointer.task == nil {
            guard pointer.landing == nil else { return }
            begin(task, at: start, model: model)
        }
        guard pointer.task?.id == task.id, pointer.landing == nil else { return }
        pointer.location = location
        retarget(model: model)
    }

    func end(_ task: TaskItem, model: AppModel) {
        guard pointer.task?.id == task.id, pointer.landing == nil, let dragging = model.dragging else { return }
        autoScroll?.cancel()
        if dragging.overTrash, let trash = geometry.trash {
            vanish(task, into: trash, model: model)
        } else if let target = dragging.target, let lane = model.lanes.first(where: { $0.id == target.laneID }) {
            let landing = geometry.placeholders[lane.id]?.origin ?? estimatedSlotOrigin(of: target, model: model)
            land(task.id, in: lane, at: target.slot, model: model)
            glide(to: landing) { [self] in finishLanding(task.id, model: model) }
        } else {
            withAnimation(Board.motion) {
                model.dragging?.target = nil
                model.dragging?.isLanding = true
            }
            glide(to: geometry.cards[task.id]?.origin ?? pointer.origin) { [self] in finishLanding(task.id, model: model) }
        }
    }

    /// The gesture was cut short (the window lost focus, the card went away): put the card back.
    func abandon(_ task: TaskItem, model: AppModel) {
        guard pointer.task?.id == task.id, pointer.landing == nil else { return }
        model.dragging?.target = nil
        model.dragging?.overTrash = false
        end(task, model: model)
    }

    /// The board went away under the pointer, so the card's gesture will never end: drop the drag.
    /// A card already gliding finishes on its own.
    func cancel(model: AppModel) {
        guard pointer.task != nil, pointer.landing == nil else { return }
        model.endDrag()
        reset()
    }

    private func begin(_ task: TaskItem, at start: CGPoint, model: AppModel) {
        guard let frame = geometry.cards[task.id] else { return }
        geometry.placeholders = [:]
        pointer.task = task
        pointer.size = frame.size
        pointer.grabOffset = CGSize(width: start.x - frame.minX, height: start.y - frame.minY)
        pointer.isLifted = false
        model.selectedTaskID = nil
        withAnimation(Board.motion) {
            model.dragging = DraggedTask(taskID: task.id, height: frame.height)
        }
        Task { [pointer] in
            withAnimation(.smooth(duration: 0.16)) { pointer.isLifted = true }
        }
        NSCursor.closedHand.push()
        startAutoScroll(model: model)
    }

    private func retarget(model: AppModel) {
        guard let dragging = model.dragging else { return }
        let overTrash = geometry.trash?.insetBy(dx: -Self.trashReach, dy: -Self.trashReach).contains(pointer.location) ?? false
        let target = overTrash ? nil : allowed(target(at: pointer.location, dragging: dragging, model: model), model: model)
        if target != dragging.target || overTrash != dragging.overTrash {
            withAnimation(Board.motion) {
                model.dragging?.target = target
                model.dragging?.overTrash = overTrash
            }
        }
    }

    private func target(at location: CGPoint, dragging: DraggedTask, model: AppModel) -> DropTarget? {
        let reach = Board.laneSpacing / 2 + 1
        guard let lane = model.lanes.first(where: { lane in
            geometry.lanes[lane.id]?.insetBy(dx: -reach, dy: 0).contains(location) ?? false
        }), let content = geometry.laneContents[lane.id]
        else { return nil }

        let others = otherCards(in: lane, without: dragging.taskID, model: model)
        let currentSlot = dragging.target?.laneID == lane.id ? dragging.target?.slot : nil
        let spacing = density(model).spacing
        let placeholderHeight = DropPlaceholder.height(for: dragging.height)
        let y = location.y - content.minY
        var top: CGFloat = 0
        // Measured against the layout on screen, placeholder included, or the slot would flip back and forth.
        for (index, task) in others.enumerated() {
            if index == currentSlot { top += placeholderHeight + spacing }
            let height = geometry.cards[task.id]?.height ?? 64
            if y < top + height / 2 { return DropTarget(laneID: lane.id, slot: index) }
            top += height + spacing
        }
        return DropTarget(laneID: lane.id, slot: others.count)
    }

    /// On All Tasks a card can only be put among its own project's cards.
    private func allowed(_ target: DropTarget?, model: AppModel) -> DropTarget? {
        guard let target, model.isAllTasks, let task = pointer.task,
              let column = model.lanes.first(where: { $0.id == target.laneID })
        else { return target }
        let slots = AllTasks.slots(for: task, in: column.status,
                                   others: otherCards(in: column, without: task.id, model: model),
                                   projects: model.projects, lanes: model.lanes(forProject: task.projectId))
        return slots.map { DropTarget(laneID: target.laneID, slot: target.slot.clamped(to: $0)) }
    }

    private func estimatedSlotOrigin(of target: DropTarget, model: AppModel) -> CGPoint {
        guard let lane = model.lanes.first(where: { $0.id == target.laneID }),
              let content = geometry.laneContents[lane.id]
        else { return pointer.origin }
        let spacing = density(model).spacing
        let above = otherCards(in: lane, without: pointer.task?.id, model: model).prefix(target.slot)
        let offset = above.reduce(0) { $0 + (geometry.cards[$1.id]?.height ?? 64) + spacing }
        return CGPoint(x: content.minX, y: content.minY + offset)
    }

    private func glide(to point: CGPoint, then finish: @escaping () -> Void) {
        withAnimation(Self.landingMotion, completionCriteria: .removed) {
            pointer.landing = point
            pointer.isLifted = false
        } completion: {
            finish()
        }
    }

    /// Moves the task at once, while the lifted card is still gliding, so the lanes reflow together with
    /// the glide instead of after it. The real card sits invisible in its slot until the glide ends.
    private func land(_ taskID: String, in lane: Lane, at slot: Int, model: AppModel) {
        let others = otherCards(in: lane, without: taskID, model: model)
        let all = model.tasks(in: lane).filter { $0.id != taskID }
        let index = slot < others.count ? all.firstIndex { $0.id == others[slot].id } ?? all.count : all.count
        let isColumn = AllTasks.isColumn(lane)
        // Let go where it was lifted from: it must not move to a neighbor's lane.
        let stays = otherCards(in: lane, without: nil, model: model).firstIndex { $0.id == taskID } == slot
        model.settle(taskID)
        withAnimation(Board.motion) {
            model.dragging?.target = nil
            model.dragging?.isLanding = true
            if !isColumn {
                model.moveTask(taskID, to: lane, at: index)
            } else if !stays {
                model.moveOnAllTasks(taskID, to: lane.status, slot: slot, among: others)
            }
        }
    }

    /// Archives the task at once and shrinks the lifted card into the trash.
    private func vanish(_ task: TaskItem, into trash: CGRect, model: AppModel) {
        // A text field left focused would take the next ⌘Z instead of the trash.
        if let window = NSApp.keyWindow, window.firstResponder is NSText { window.makeFirstResponder(nil) }
        withAnimation(Board.motion) {
            model.dragging?.isLanding = true
            model.trash(task)
        }
        withAnimation(Self.landingMotion, completionCriteria: .removed) {
            pointer.landing = CGPoint(x: trash.midX - pointer.size.width / 2, y: trash.midY - pointer.size.height / 2)
            pointer.isLifted = false
            pointer.isVanishing = true
        } completion: { [self] in
            finishLanding(task.id, model: model)
        }
    }

    /// The real card takes the lifted card's place without animating.
    private func finishLanding(_ taskID: String, model: AppModel) {
        model.settle(taskID)
        model.endDrag()
        reset()
    }

    private func reset() {
        autoScroll?.cancel()
        pointer.task = nil
        pointer.landing = nil
        pointer.isLifted = false
        pointer.isVanishing = false
        NSCursor.pop()
    }

    private func startAutoScroll(model: AppModel) {
        autoScroll?.cancel()
        autoScroll = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16))
                guard let self, pointer.task != nil, pointer.landing == nil else { continue }
                let step = scrollStep(at: pointer.location.x)
                guard step != 0 else { continue }
                scrollBy?(step)
                retarget(model: model)
            }
        }
    }

    private func scrollStep(at x: CGFloat) -> CGFloat {
        let zone = Self.edgeZone
        let depth: CGFloat
        if x < zone {
            depth = -(zone - x) / zone
        } else if x > viewportWidth - zone {
            depth = (x - (viewportWidth - zone)) / zone
        } else {
            return 0
        }
        return max(-1, min(1, depth)) * Self.maxScrollStep
    }

    private func otherCards(in lane: Lane, without taskID: String?, model: AppModel) -> [TaskItem] {
        let cutoff = model.defaults.choice(SettingKey.doneWindow, default: DoneWindow.month).cutoffMillis
        return model.visibleTasks(in: lane, doneCutoff: cutoff).filter { $0.id != taskID }
    }

    private func density(_ model: AppModel) -> CardDensity {
        model.defaults.choice(SettingKey.density, default: CardDensity.comfortable)
    }
}

/// The card that follows the mouse, lifted a little, and settles flat as it lands.
struct LiftedCard: View {
    let model: AppModel
    let pointer: DragPointer

    var body: some View {
        if let task = pointer.task {
            TaskCard(
                task: task,
                identifier: model.identifier(of: task),
                labels: model.labels(of: task),
                module: model.module(of: task),
                projectTag: model.boardTags(for: task).project,
                laneTag: model.boardTags(for: task).laneName,
                isSelected: false
            )
            .frame(width: pointer.size.width)
            .shadow(color: .black.opacity(pointer.isLifted ? 0.2 : 0), radius: pointer.isLifted ? 16 : 0,
                    y: pointer.isLifted ? 10 : 0)
            .scaleEffect(scale)
            // Over the trash the card steps back, so the trash under the pointer stays in sight.
            .opacity(pointer.isVanishing ? 0 : model.dragging?.overTrash == true ? 0.7 : 1)
            .rotationEffect(.degrees(pointer.isLifted ? 1.2 : 0))
            .offset(x: pointer.origin.x, y: pointer.origin.y)
            .allowsHitTesting(false)
            .transition(.identity)
        }
    }

    private var scale: CGFloat {
        if pointer.isVanishing { return 0.1 }
        if model.dragging?.overTrash == true { return 0.7 }
        return pointer.isLifted ? 1.03 : 1
    }
}
