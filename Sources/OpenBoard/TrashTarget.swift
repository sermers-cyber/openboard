import SwiftUI

/// The red trash at the bottom of the board, there only while a card is dragged. Dropping the card on
/// it archives the task; ⌘Z brings it back.
struct TrashTarget: View {
    let model: AppModel
    let geometry: BoardGeometry

    static let size: CGFloat = 56

    var body: some View {
        ZStack {
            if let dragging = model.dragging, !dragging.isLanding || dragging.overTrash {
                Image(systemName: dragging.overTrash ? "trash.fill" : "trash")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: Self.size, height: Self.size)
                    .background(Circle().fill(Color.red.opacity(dragging.overTrash ? 1 : 0.82)))
                    .overlay(Circle().strokeBorder(.white.opacity(dragging.overTrash ? 0.9 : 0), lineWidth: 2))
                    .shadow(color: .red.opacity(dragging.overTrash ? 0.55 : 0.25), radius: dragging.overTrash ? 18 : 8)
                    .scaleEffect(dragging.overTrash ? 1.25 : 1)
                    // The frame before scaling: the drop area doesn't change as the trash grows.
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Board.space)) } action: {
                        geometry.trash = $0
                    }
                    .onDisappear { geometry.trash = nil }
                    .accessibilityLabel("Trash")
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .padding(.bottom, 24)
        .allowsHitTesting(false)
    }
}
