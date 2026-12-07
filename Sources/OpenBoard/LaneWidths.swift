import OpenBoardCore
import SwiftUI

/// How wide each board column is: the width dragged for it, or an automatic one that fits the window.
enum LaneWidths {
    static let adjustable = Board.minLaneWidth...Board.maxLaneWidth

    /// `room` is the width the columns share. A column without a dragged width gets an even share of it,
    /// whatever the others were dragged to, so resizing one changes only that one.
    static func layout(
        laneIDs: [String], overrides: [String: Double], room: CGFloat
    ) -> (byLane: [String: CGFloat], automatic: CGFloat) {
        let automatic = (room / CGFloat(max(1, laneIDs.count))).clamped(to: Board.minLaneWidth...Board.laneWidth)
        var byLane: [String: CGFloat] = [:]
        for id in laneIDs {
            byLane[id] = overrides[id].map { CGFloat($0).clamped(to: adjustable) } ?? automatic
        }
        return (byLane, automatic)
    }
}

/// Sits in the gap after a column. Drag to resize that column; double-click returns it to automatic.
struct LaneResizeHandle: View {
    static let hitWidth: CGFloat = 9
    let model: AppModel
    let lane: Lane
    let width: CGFloat
    @ViewState private var startWidth: CGFloat?
    @ViewState private var isHovered = false

    var body: some View {
        let isActive = isHovered || startWidth != nil
        Capsule()
            .fill(startWidth != nil ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary.opacity(0.6)))
            .frame(width: 2)
            .padding(.vertical, Board.laneCorner)
            .opacity(isActive ? 1 : 0)
            .animation(.easeOut(duration: 0.15), value: isActive)
            .frame(width: Self.hitWidth)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .pointerStyle(.columnResize)
            .onHover { isHovered = $0 }
            .onTapGesture(count: 2) { model.setLaneWidth(nil, laneID: lane.id) }
            .gesture(
                // Global: the handle moves with the edge it drags.
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { value in
                        let start = startWidth ?? width
                        startWidth = start
                        let dragged = (start + value.translation.width).clamped(to: LaneWidths.adjustable)
                        model.setLaneWidth(Double(dragged), laneID: lane.id)
                    }
                    .onEnded { _ in startWidth = nil }
            )
            .help("Drag to resize \(lane.name); double-click to reset")
    }
}
