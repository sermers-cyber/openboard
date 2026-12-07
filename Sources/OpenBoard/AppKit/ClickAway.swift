import AppKit
import SwiftUI

extension View {
    /// Calls `action` after a click in the same window, outside this view. SwiftUI moves no focus when
    /// the click lands on empty space or a card, so focus loss alone misses those. The click still
    /// reaches whatever was clicked.
    func onClickAway(perform action: @escaping () -> Void) -> some View {
        background(ClickAwayReader(action: action))
    }
}

private struct ClickAwayReader: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> ClickAwayNSView {
        let view = ClickAwayNSView()
        view.action = action
        return view
    }

    func updateNSView(_ view: ClickAwayNSView, context: Context) {
        view.action = action
    }
}

private final class ClickAwayNSView: NSView {
    var action: () -> Void = {}
    private var monitor: Any?
    private var isClickingAway = false

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .rightMouseDown]) { [weak self] event in
            self?.saw(event)
            return event
        }
    }

    /// The action waits for mouse-up and one more turn of the run loop: closing the view moves what is
    /// around it, and the click must land on the layout the person saw.
    private func saw(_ event: NSEvent) {
        let isOutside = event.window === window && !bounds.contains(convert(event.locationInWindow, from: nil))
        switch event.type {
        case .leftMouseDown:
            isClickingAway = isOutside
        case .leftMouseUp:
            if isClickingAway { run() }
            isClickingAway = false
        default:
            if isOutside { run() }
        }
    }

    private func run() {
        let action = action
        DispatchQueue.main.async { action() }
    }
}
