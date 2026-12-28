import AppKit
import SwiftUI

extension View {
    /// Like `onHover`, but also while another app is active, which is when Lyro's bar is used.
    func onHoverAlways(_ action: @escaping (Bool) -> Void) -> some View {
        background(HoverReader(action: action))
    }
}

private struct HoverReader: NSViewRepresentable {
    let action: (Bool) -> Void

    func makeNSView(context: Context) -> HoverView { HoverView() }
    func updateNSView(_ view: HoverView, context: Context) { view.action = action }
}

final class HoverView: NSView {
    var action: ((Bool) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self
        ))
    }

    required init?(coder: NSCoder) { nil }

    override func mouseEntered(with event: NSEvent) { action?(true) }
    override func mouseExited(with event: NSEvent) { action?(false) }
}
