import AppKit
import SwiftUI

/// Hosts the lyrics, draws the frame around them, and turns the mouse into moves and resizes.
/// Only gets mouse events while the frame shows: otherwise its window ignores the mouse.
final class OverlayHostingView: NSView {

    let lyrics = LyricsLayer()

    /// Being moved or resized, or gliding into place afterwards.
    private(set) var isBusy = false

    var onMouseDown: (() -> Void)?
    /// Pressed and released without moving. The event is the release.
    var onClick: ((NSEvent) -> Void)?
    var onScroll: ((NSEvent) -> Void)?
    /// The window moved or changed size. Carries the spot it would glide to if let go now.
    var onFrameChange: ((_ landing: NSRect?) -> Void)?
    var onDragEnd: (() -> Void)?

    static let minSize = NSSize(width: 250, height: 120)

    private let edgeThickness: CGFloat = 8
    private let cornerSize: CGFloat = 16
    private let dragThreshold: CGFloat = 4
    /// Let go closer to a screen edge than this and the lyrics glide to `edgeMargin` from it.
    private let snapDistance: CGFloat = 40
    private let edgeMargin: CGFloat = 16

    private struct Edges: OptionSet {
        let rawValue: Int
        static let left = Edges(rawValue: 1)
        static let right = Edges(rawValue: 2)
        static let top = Edges(rawValue: 4)
        static let bottom = Edges(rawValue: 8)
    }

    private var isFrameVisible = false
    private var textColor: NSColor = .white
    private let frameLayer = CALayer()
    private let outlineLayer = CALayer()

    private var isPressed = false
    private var isDragging = false
    private var dragEdges: Edges = []
    private var dragStartMouse: NSPoint = .zero
    private var dragStartFrame: NSRect = .zero

    // MARK: - Frame

    func setFrameVisible(_ visible: Bool) {
        isFrameVisible = visible
        updateFrameLayers(duration: 0.15)
    }

    func setTextColor(_ color: NSColor) {
        guard color != textColor else { return }
        textColor = color
        updateFrameLayers(duration: 0)
    }

    private func updateFrameLayers(duration: CFTimeInterval) {
        let isLight = Color(nsColor: textColor).luminance > 0.5
        let isResizing = isDragging && !dragEdges.isEmpty
        let line: NSColor = isResizing
            ? .controlAccentColor
            : isLight ? .white.withAlphaComponent(0.75) : .black.withAlphaComponent(0.5)
        // A faint opposite line keeps the frame visible when the background matches it
        let outline: NSColor = isLight ? .black.withAlphaComponent(0.35) : .white.withAlphaComponent(0.5)

        CATransaction.begin()
        CATransaction.setAnimationDuration(duration)
        frameLayer.borderColor = line.cgColor
        outlineLayer.borderColor = outline.cgColor
        frameLayer.opacity = isFrameVisible ? 1 : 0
        outlineLayer.opacity = isFrameVisible ? 1 : 0
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        guard let layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if frameLayer.superlayer == nil {
            layer.addSublayer(lyrics)
            for (sublayer, width, radius) in [(outlineLayer, 1.0, 12.0), (frameLayer, 1.5, 11.0)] {
                sublayer.borderWidth = width
                sublayer.cornerRadius = radius
                sublayer.opacity = 0
                layer.addSublayer(sublayer)
            }
        }
        lyrics.contentsScale = window?.backingScaleFactor ?? 2
        lyrics.frame = bounds
        outlineLayer.frame = bounds
        frameLayer.frame = bounds.insetBy(dx: 1, dy: 1)
        CATransaction.commit()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .staticText }
    override func accessibilityValue() -> Any? { lyrics.currentText }

    // MARK: - Mouse

    override func hitTest(_ point: NSPoint) -> NSView? {
        isFrameVisible && frame.contains(point) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        onMouseDown?()
        isPressed = true
        dragStartMouse = NSEvent.mouseLocation
        dragStartFrame = window.frame
        dragEdges = edges(at: dragStartMouse)
    }

    override func mouseDragged(with event: NSEvent) {
        guard isPressed, let window else { return }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - dragStartMouse.x
        let dy = mouse.y - dragStartMouse.y

        if !isDragging {
            guard hypot(dx, dy) >= dragThreshold else { return }
            isDragging = true
            isBusy = true
            updateFrameLayers(duration: 0.1)
        }

        if dragEdges.isEmpty {
            NSCursor.closedHand.set()
            window.setFrameOrigin(NSPoint(x: dragStartFrame.minX + dx, y: dragStartFrame.minY + dy))
            onFrameChange?(landingFrame(for: window.frame, mouse: mouse))
        } else {
            window.setFrame(resizedFrame(dx: dx, dy: dy), display: true)
            onFrameChange?(nil)
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard isPressed, let window else { return }
        isPressed = false
        guard isDragging else {
            onClick?(event)
            return
        }
        let wasMoved = dragEdges.isEmpty
        isDragging = false
        dragEdges = []
        updateFrameLayers(duration: 0.15)

        if wasMoved, let landing = landingFrame(for: window.frame, mouse: NSEvent.mouseLocation) {
            glide(to: landing)
        } else {
            finishDrag()
        }
    }

    override func rightMouseDown(with event: NSEvent) { onMouseDown?() }
    override func rightMouseUp(with event: NSEvent) { onClick?(event) }
    override func otherMouseDown(with event: NSEvent) { onMouseDown?() }
    override func otherMouseUp(with event: NSEvent) { onClick?(event) }

    override func scrollWheel(with event: NSEvent) { onScroll?(event) }

    private func glide(to frame: NSRect) {
        NSAnimationContext.runAnimationGroup { context in
            let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            context.duration = reduceMotion ? 0 : 0.28
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            window?.animator().setFrame(frame, display: true)
        } completionHandler: { [weak self] in
            self?.finishDrag()
        }
    }

    private func finishDrag() {
        isBusy = false
        persistFrame()
        onDragEnd?()
    }

    private func persistFrame() {
        guard let frame = window?.frame else { return }
        let defaults = UserDefaults.standard
        defaults.set(frame.origin.x, forKey: SettingsKey.overlayX)
        defaults.set(frame.origin.y, forKey: SettingsKey.overlayY)
        defaults.set(frame.width, forKey: SettingsKey.overlayWidth)
        defaults.set(frame.height, forKey: SettingsKey.overlayHeight)
    }

    // MARK: - Geometry (screen coordinates: y increases upward)

    private func edges(at point: NSPoint) -> Edges {
        guard let frame = window?.frame else { return [] }
        let left = point.x - frame.minX, right = frame.maxX - point.x
        let bottom = point.y - frame.minY, top = frame.maxY - point.y

        // Near a corner, both of its edges count from further away
        let isNearSide = min(left, right) < cornerSize, isNearEnd = min(top, bottom) < cornerSize
        let reach = isNearSide && isNearEnd ? cornerSize : edgeThickness

        var edges: Edges = []
        if left < reach { edges.insert(.left) } else if right < reach { edges.insert(.right) }
        if top < reach { edges.insert(.top) } else if bottom < reach { edges.insert(.bottom) }
        return edges
    }

    private func resizedFrame(dx: CGFloat, dy: CGFloat) -> NSRect {
        var frame = dragStartFrame
        if dragEdges.contains(.right) { frame.size.width = max(Self.minSize.width, frame.width + dx) }
        if dragEdges.contains(.left) {
            frame.size.width = max(Self.minSize.width, frame.width - dx)
            frame.origin.x = dragStartFrame.maxX - frame.width
        }
        if dragEdges.contains(.top) { frame.size.height = max(Self.minSize.height, frame.height + dy) }
        if dragEdges.contains(.bottom) {
            frame.size.height = max(Self.minSize.height, frame.height - dy)
            frame.origin.y = dragStartFrame.maxY - frame.height
        }
        return frame
    }

    /// Where the lyrics glide to when let go near a screen edge, or nil if they stay put.
    private func landingFrame(for frame: NSRect, mouse: NSPoint) -> NSRect? {
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? window?.screen
        guard let area = screen?.visibleFrame else { return nil }
        return Self.landingFrame(for: frame, in: area, distance: snapDistance, margin: edgeMargin)
    }

    nonisolated static func landingFrame(
        for frame: NSRect, in area: NSRect, distance: CGFloat, margin: CGFloat
    ) -> NSRect? {
        var landing = frame
        if frame.minX < area.minX + distance {
            landing.origin.x = area.minX + margin
        } else if frame.maxX > area.maxX - distance {
            landing.origin.x = area.maxX - margin - frame.width
        }
        if frame.maxY > area.maxY - distance {
            landing.origin.y = area.maxY - margin - frame.height
        } else if frame.minY < area.minY + distance {
            landing.origin.y = area.minY + margin
        }
        return landing == frame ? nil : landing
    }

    func cursor(at point: NSPoint) -> NSCursor {
        let edges = edges(at: point)
        if edges.isEmpty { return .openHand }
        if #available(macOS 15.0, *) {
            let position: NSCursor.FrameResizePosition = switch edges {
            case [.left, .top]: .topLeft
            case [.right, .top]: .topRight
            case [.left, .bottom]: .bottomLeft
            case [.right, .bottom]: .bottomRight
            case .left: .left
            case .right: .right
            case .top: .top
            default: .bottom
            }
            return .frameResize(position: position, directions: .all)
        }
        // macOS 14 has no public diagonal cursor
        switch edges {
        case .left, .right: return .resizeLeftRight
        case .top, .bottom: return .resizeUpDown
        default: return .crosshair
        }
    }
}
