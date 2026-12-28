import AppKit
import SwiftUI

/// A small borderless window that floats with the lyrics and never activates Lyro.
final class FloatingPanel<Content: View>: NSPanel {
    private let hostingView: FloatingHostingView<Content>
    private let takesKeyboard: Bool
    var onClose: (() -> Void)?

    init(_ content: Content, takesKeyboard: Bool = false, ignoresMouse: Bool = false, hasShadow: Bool = true) {
        hostingView = FloatingHostingView(rootView: content)
        self.takesKeyboard = takesKeyboard
        super.init(
            contentRect: .zero,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        self.hasShadow = hasShadow
        ignoresMouseEvents = ignoresMouse
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        allowsToolTipsWhenApplicationIsInactive = true
        isReleasedWhenClosed = false
        contentView = hostingView
        setContentSize(hostingView.fittingSize)
    }

    /// SwiftUI observation is unreliable in these windows, so new content is pushed in.
    func update(_ content: Content) {
        hostingView.rootView = content
        hostingView.layoutSubtreeIfNeeded()
        setContentSize(hostingView.fittingSize)
        invalidateShadow()
    }

    override var canBecomeKey: Bool { takesKeyboard }

    /// Esc closes it.
    override func cancelOperation(_ sender: Any?) { close() }

    override func close() {
        super.close()
        onClose?()
    }
}

private final class FloatingHostingView<Content: View>: NSHostingView<Content> {
    // The first click should press the button, not just focus the window
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
