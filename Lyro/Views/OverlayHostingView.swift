import AppKit
import SwiftUI

final class OverlayHostingView: NSHostingView<OverlayView> {

    var isMouseInside = false
    private(set) var isDragging = false

    private let handleSize: CGFloat = 12
    private let topStripHeight: CGFloat = 12  // hit zone height (visual pill is smaller)
    private let topStripWidth: CGFloat = 80   // centered hit zone width
    private let minWidth: CGFloat = 250
    private let minHeight: CGFloat = 120

    private enum HitRegion {
        case topEdge
        case cornerTL, cornerTR, cornerBL, cornerBR
        case none
    }

    private var activeRegion: HitRegion = .none
    private var dragStartMouse: NSPoint = .zero
    private var dragStartFrame: NSRect = .zero

    // MARK: - Hit testing
    // NSHostingView.isFlipped == true → y=0 is at visual top, y increases downward

    override func hitTest(_ point: NSPoint) -> NSView? {
        // point arrives in superview's coordinate system (unflipped).
        // Convert to self's coordinate system (flipped) so hitRegion
        // uses consistent y-down coordinates.
        let local = convert(point, from: superview)
        let region = hitRegion(at: local)
        switch region {
        case .none:
            return nil
        default:
            return self
        }
    }

    private func hitRegion(at point: NSPoint) -> HitRegion {
        let w = bounds.width
        let h = bounds.height

        // Corners — flipped: top is y≈0, bottom is y≈h
        if point.x <= handleSize && point.y <= handleSize { return .cornerTL }
        if point.x >= w - handleSize && point.y <= handleSize { return .cornerTR }
        if point.x <= handleSize && point.y >= h - handleSize { return .cornerBL }
        if point.x >= w - handleSize && point.y >= h - handleSize { return .cornerBR }

        // Top edge — centered region
        let stripLeft = (w - topStripWidth) / 2
        if point.y <= topStripHeight && point.x >= stripLeft && point.x <= stripLeft + topStripWidth {
            return .topEdge
        }

        return .none
    }

    // MARK: - Mouse drag (reposition + resize)

    override func mouseDown(with event: NSEvent) {
        guard let panel = window else { return }
        isDragging = true
        let localPt = convert(event.locationInWindow, from: nil)
        activeRegion = hitRegion(at: localPt)
        dragStartMouse = NSEvent.mouseLocation
        dragStartFrame = panel.frame
    }

    override func mouseDragged(with event: NSEvent) {
        guard let panel = window else { return }
        let currentMouse = NSEvent.mouseLocation
        let dx = currentMouse.x - dragStartMouse.x
        let dy = currentMouse.y - dragStartMouse.y

        switch activeRegion {
        case .topEdge:
            panel.setFrameOrigin(NSPoint(
                x: dragStartFrame.origin.x + dx,
                y: dragStartFrame.origin.y + dy
            ))

        case .cornerBR:
            let newW = max(minWidth, dragStartFrame.width + dx)
            let newH = max(minHeight, dragStartFrame.height - dy)
            panel.setFrame(NSRect(
                x: dragStartFrame.origin.x,
                y: dragStartFrame.origin.y + (dragStartFrame.height - newH),
                width: newW,
                height: newH
            ), display: true)

        case .cornerBL:
            let newW = max(minWidth, dragStartFrame.width - dx)
            let newH = max(minHeight, dragStartFrame.height - dy)
            panel.setFrame(NSRect(
                x: dragStartFrame.origin.x + (dragStartFrame.width - newW),
                y: dragStartFrame.origin.y + (dragStartFrame.height - newH),
                width: newW,
                height: newH
            ), display: true)

        case .cornerTR:
            let newW = max(minWidth, dragStartFrame.width + dx)
            let newH = max(minHeight, dragStartFrame.height + dy)
            panel.setFrame(NSRect(
                x: dragStartFrame.origin.x,
                y: dragStartFrame.origin.y,
                width: newW,
                height: newH
            ), display: true)

        case .cornerTL:
            let newW = max(minWidth, dragStartFrame.width - dx)
            let newH = max(minHeight, dragStartFrame.height + dy)
            panel.setFrame(NSRect(
                x: dragStartFrame.origin.x + (dragStartFrame.width - newW),
                y: dragStartFrame.origin.y,
                width: newW,
                height: newH
            ), display: true)

        case .none:
            break
        }
    }

    override func mouseUp(with event: NSEvent) {
        isDragging = false
        activeRegion = .none
        persistFrame()
    }

    private func persistFrame() {
        guard let frame = window?.frame else { return }
        let defaults = UserDefaults.standard
        defaults.set(frame.origin.x, forKey: SettingsKey.overlayX)
        defaults.set(frame.origin.y, forKey: SettingsKey.overlayY)
        defaults.set(frame.width, forKey: SettingsKey.overlayWidth)
        defaults.set(frame.height, forKey: SettingsKey.overlayHeight)
    }

    // MARK: - Region queries (used by AppDelegate's event monitors)

    func isInteractiveRegion(screenPoint: NSPoint) -> Bool {
        guard let window else { return false }
        let windowPt = window.convertPoint(fromScreen: screenPoint)
        let localPt = convert(windowPt, from: nil)
        return hitRegion(at: localPt) != .none
    }

    func cursorForScreenPoint(_ screenPoint: NSPoint) -> NSCursor? {
        guard let window else { return nil }
        let windowPt = window.convertPoint(fromScreen: screenPoint)
        let localPt = convert(windowPt, from: nil)
        switch hitRegion(at: localPt) {
        case .topEdge: return .openHand
        case .cornerTL, .cornerTR, .cornerBL, .cornerBR: return .crosshair
        case .none: return nil
        }
    }
}
