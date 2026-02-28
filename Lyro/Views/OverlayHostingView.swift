import AppKit
import SwiftUI

final class OverlayHostingView: NSHostingView<OverlayView> {

    var isMouseInside = false
    private(set) var isDragging = false
    var onDragEnd: (() -> Void)?

    private let handleSize: CGFloat = 12
    private let topStripHeight: CGFloat = 20  // covers 4pt padding + 12pt pill + buffer
    private let topStripWidth: CGFloat = 80   // centered hit zone width
    private let pillWidth: CGFloat = 60
    private let pillHeight: CGFloat = 12
    private let minWidth: CGFloat = 250
    private let minHeight: CGFloat = 120

    // CALayer-based grab handles (positioned via AppKit layout, not SwiftUI)
    private var cornerLayers: [CALayer] = []
    private var pillLayer: CALayer?
    private var handleColor: NSColor = .white

    private enum HitRegion {
        case topEdge
        case cornerTL, cornerTR, cornerBL, cornerBR
        case none
    }

    private var activeRegion: HitRegion = .none
    private var dragStartMouse: NSPoint = .zero
    private var dragStartFrame: NSRect = .zero

    // MARK: - Handle layers

    private func setupHandleLayers() {
        guard cornerLayers.isEmpty, let layer = self.layer else { return }
        for _ in 0..<4 {
            let l = CALayer()
            l.backgroundColor = NSColor.clear.cgColor
            layer.addSublayer(l)
            cornerLayers.append(l)
        }
        let pill = CALayer()
        pill.backgroundColor = NSColor.clear.cgColor
        pill.cornerRadius = pillHeight / 2
        layer.addSublayer(pill)
        pillLayer = pill
    }

    private func repositionHandleLayers() {
        guard cornerLayers.count == 4 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let w = bounds.width
        let h = bounds.height
        cornerLayers[0].frame = CGRect(x: 0, y: 0, width: handleSize, height: handleSize)
        cornerLayers[1].frame = CGRect(x: w - handleSize, y: 0, width: handleSize, height: handleSize)
        cornerLayers[2].frame = CGRect(x: 0, y: h - handleSize, width: handleSize, height: handleSize)
        cornerLayers[3].frame = CGRect(x: w - handleSize, y: h - handleSize, width: handleSize, height: handleSize)
        pillLayer?.frame = CGRect(x: (w - pillWidth) / 2, y: 4, width: pillWidth, height: pillHeight)
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        setupHandleLayers()
        repositionHandleLayers()
    }

    func updateHandleVisibility(isHovering: Bool, color: NSColor) {
        handleColor = color
        let alpha: CGFloat = isHovering ? 0.4 : 0
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.2)
        for l in cornerLayers {
            l.backgroundColor = color.withAlphaComponent(alpha).cgColor
        }
        pillLayer?.backgroundColor = color.withAlphaComponent(alpha).cgColor
        CATransaction.commit()
    }

    // MARK: - Hit testing
    // NSHostingView.isFlipped == true → y=0 is at visual top, y increases downward

    override func hitTest(_ point: NSPoint) -> NSView? {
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
        repositionHandleLayers()
    }

    override func mouseUp(with event: NSEvent) {
        isDragging = false
        activeRegion = .none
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
