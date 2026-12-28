import AppKit
import SwiftUI

/// Decides when the frame shows around the lyrics, and places the small windows that go with it:
/// the bar, the quick settings, the time label, the landing outline and notices.
///
/// The lyrics window ignores the mouse until the pointer rests on it, so clicks and scrolling
/// reach the app behind.
final class OverlayControls {
    private let panel: NSPanel
    private let hosting: OverlayHostingView

    var onHide: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    /// Go back to where the song was.
    var onReturn: (() -> Void)?
    var onAutoScroll: (() -> Void)?
    var onWrongLyrics: (() -> Void)?
    /// The frame appeared.
    var onEngage: (() -> Void)?
    var onMoved: (() -> Void)?
    /// The pointer was on a button of the bar and left it again, so its hint has been seen.
    var onPointedAtButton: (() -> Void)?
    /// Lyro caught a click it isn't allowed to pass on.
    var onClickCaught: (() -> Void)?
    /// The frame is going away, so scrolling has to end.
    var onDisengage: (() -> Void)?

    private(set) var isEngaged = false
    private var returnPoint: TimeInterval?
    private var hasLyrics = false
    private var isAutoScrolling: Bool?

    private let restDelay: TimeInterval = 0.5
    /// Moving less than this still counts as resting.
    private let restTolerance: CGFloat = 4
    private let gap: CGFloat = 8

    /// Where the pointer came to rest, while waiting for the frame to appear.
    private var restPoint: NSPoint?
    private var restTimer: DispatchWorkItem?
    /// Set when a click or scroll went to the app behind. The frame waits until the pointer moves.
    private var isPointerInUse = false
    /// Where Lyro let clicks through while the frame shows. It catches them again once the pointer moves.
    private var steppedAsideAt: NSPoint?
    private var monitors: [Any] = []
    private var noticeTimer: DispatchWorkItem?

    private lazy var bar = FloatingPanel(ControlBarView())
    private lazy var timeLabel = FloatingPanel(TimeLabelView(), ignoresMouse: true)
    private lazy var hint = FloatingPanel(BarHintView(), ignoresMouse: true)
    private lazy var landingOutline = FloatingPanel(LandingOutlineView(), ignoresMouse: true, hasShadow: false)
    private lazy var notice = FloatingPanel(NoticeView())
    private var noticePlace = NoticePlace.corner
    private var quickSettings: FloatingPanel<QuickSettingsView>?

    init(panel: NSPanel, hosting: OverlayHostingView) {
        self.panel = panel
        self.hosting = hosting

        hosting.onMouseDown = { [weak self] in self?.closeQuickSettings() }
        hosting.onClick = { [weak self] in self?.passOn($0) }
        hosting.onFrameChange = { [weak self] in self?.frameChanged(landing: $0) }
        hosting.onDragEnd = { [weak self] in self?.dragEnded() }
        addMonitors()
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        disengage()
    }

    // MARK: - Watching the mouse

    private func addMonitors() {
        let events: NSEvent.EventTypeMask = [
            .mouseMoved, .leftMouseDragged, .scrollWheel, .leftMouseDown, .rightMouseDown, .otherMouseDown,
        ]
        // Global: events going to other apps. Local: events going to Lyro's own windows.
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] event in
            self?.handle(event, isOurs: false)
        }) { monitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            self?.handle(event, isOurs: true)
            return event
        }) { monitors.append(monitor) }
    }

    private func handle(_ event: NSEvent, isOurs: Bool) {
        switch event.type {
        case .mouseMoved, .leftMouseDragged:
            pointerMoved()
        case .scrollWheel:
            if !isOurs { pointerUsedElsewhere() }
        default:
            if !isOurs {
                pointerUsedElsewhere()
                closeQuickSettings()
            } else if event.window !== quickSettings, event.window !== bar, !(event.window is NSColorPanel) {
                closeQuickSettings()
            }
        }
    }

    private func pointerUsedElsewhere() {
        guard !isEngaged else { return }
        cancelRest()
        isPointerInUse = true
        restPoint = NSEvent.mouseLocation
    }

    private func pointerMoved() {
        guard panel.isVisible, !hosting.isBusy, !isQuickSettingsOpen else { return }
        let point = NSEvent.mouseLocation

        guard isEngaged else {
            guard panel.frame.contains(point), NSEvent.pressedMouseButtons == 0 else {
                cancelRest()
                isPointerInUse = false
                return
            }
            if let restPoint, distance(point, restPoint) < restTolerance { return }
            isPointerInUse = false
            waitForRest(at: point)
            return
        }

        guard activeArea.contains(point) else {
            disengage()
            return
        }
        if let spot = steppedAsideAt {
            guard distance(point, spot) >= restTolerance else { return }
            steppedAsideAt = nil
            panel.ignoresMouseEvents = false
        }
        updateCursor()
    }

    private func waitForRest(at point: NSPoint) {
        restTimer?.cancel()
        restPoint = point
        let timer = DispatchWorkItem { [weak self] in self?.pointerRested() }
        restTimer = timer
        DispatchQueue.main.asyncAfter(deadline: .now() + restDelay, execute: timer)
    }

    private func cancelRest() {
        restTimer?.cancel()
        restTimer = nil
        restPoint = nil
    }

    private func pointerRested() {
        guard !isPointerInUse, panel.isVisible, NSEvent.pressedMouseButtons == 0,
              panel.frame.contains(NSEvent.mouseLocation) else { return }
        engage()
    }

    /// The frame, the bar and the gap between them.
    private var activeArea: NSRect {
        panel.frame.union(bar.frame).insetBy(dx: -4, dy: -4)
    }

    private func updateCursor() {
        let point = NSEvent.mouseLocation
        if bar.frame.contains(point) || !panel.frame.contains(point) {
            NSCursor.arrow.set()
        } else {
            hosting.cursor(at: point).set()
        }
    }

    private func distance(_ a: NSPoint, _ b: NSPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    // MARK: - Showing and hiding the frame

    private func engage() {
        cancelRest()
        isEngaged = true
        steppedAsideAt = nil
        panel.ignoresMouseEvents = false
        hosting.setFrameVisible(true)
        updateBar()
        placeBar()
        panel.addChildWindow(bar, ordered: .above)
        updateCursor()
        onEngage?()
    }

    func disengage() {
        cancelRest()
        closeQuickSettings()
        guard isEngaged else { return }
        isEngaged = false
        steppedAsideAt = nil
        panel.ignoresMouseEvents = true
        hosting.setFrameVisible(false)
        remove(bar)
        remove(hint)
        remove(timeLabel)
        landingOutline.orderOut(nil)
        NSCursor.arrow.set()
        onDisengage?()
    }

    private func remove(_ child: NSPanel) {
        panel.removeChildWindow(child)
        child.orderOut(nil)
    }

    // MARK: - Clicks

    /// A click on the lyrics is meant for the app behind.
    private func passOn(_ event: NSEvent) {
        guard isEngaged else { return }
        steppedAsideAt = NSEvent.mouseLocation
        panel.ignoresMouseEvents = true

        if ClickForwarder.isAllowed {
            // macOS needs a moment to notice that the window ignores the mouse
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                ClickForwarder.send(event)
            }
        } else {
            onClickCaught?()
        }
    }

    // MARK: - Moving and resizing

    private func frameChanged(landing: NSRect?) {
        placeBar()
        placeNotice()
        if let landing {
            landingOutline.update(LandingOutlineView(size: landing.size))
            landingOutline.setFrameOrigin(landing.origin)
            landingOutline.orderFront(nil)
        } else {
            landingOutline.orderOut(nil)
        }
    }

    private func dragEnded() {
        landingOutline.orderOut(nil)
        placeBar()
        placeNotice()
        pointerMoved()
        onMoved?()
    }

    // MARK: - Bar

    func setReturnPoint(_ time: TimeInterval?) {
        guard returnPoint != time else { return }
        returnPoint = time
        updateBar()
        placeBar()
    }

    /// `isAutoScrolling` is nil for lyrics with timings.
    func setLyrics(available: Bool, isAutoScrolling: Bool?) {
        guard hasLyrics != available || self.isAutoScrolling != isAutoScrolling else { return }
        hasLyrics = available
        self.isAutoScrolling = isAutoScrolling
        updateBar()
        placeBar()
    }

    private func updateBar() {
        bar.update(ControlBarView(
            returnPoint: returnPoint,
            isAutoScrolling: isAutoScrolling,
            hasLyrics: hasLyrics,
            isSettingsOpen: isQuickSettingsOpen,
            onReturn: { [weak self] in self?.onReturn?() },
            onAutoScroll: { [weak self] in self?.onAutoScroll?() },
            onWrongLyrics: { [weak self] in self?.onWrongLyrics?() },
            onSettings: { [weak self] in self?.toggleQuickSettings() },
            onHide: { [weak self] in self?.onHide?() },
            onPoint: { [weak self] in self?.showHint($0) },
            shortcut: KeyShortcut.saved
        ))
    }

    private func showHint(_ new: BarHint?) {
        guard let new, isEngaged else {
            remove(hint)
            if isEngaged { onPointedAtButton?() }
            return
        }
        guard BarHint.areOn, !isQuickSettingsOpen else { return }
        hint.update(BarHintView(hint: new))
        let size = hint.frame.size
        let area = visibleArea
        // On the far side of the bar, so it doesn't cover the lyrics
        let above = bar.frame.maxY + gap, below = bar.frame.minY - gap - size.height
        let isBarAbove = bar.frame.minY > panel.frame.midY
        let y = isBarAbove
            ? (above + size.height <= area.maxY ? above : below)
            : (below >= area.minY ? below : above)
        hint.setFrameOrigin(NSPoint(
            x: min(max(bar.frame.midX - size.width / 2, area.minX + gap), area.maxX - gap - size.width), y: y
        ))
        if hint.parent == nil { panel.addChildWindow(hint, ordered: .above) }
    }

    private var visibleArea: NSRect {
        (panel.screen ?? NSScreen.main)?.visibleFrame ?? panel.frame
    }

    /// Above the lyrics, or below when there is no room.
    private func placeBar() {
        let size = bar.frame.size
        bar.setFrameOrigin(NSPoint(
            x: panel.frame.midX - size.width / 2,
            y: hasRoomAbove ? panel.frame.maxY + gap : panel.frame.minY - gap - size.height
        ))
    }

    private var hasRoomAbove: Bool {
        panel.frame.maxY + gap + bar.frame.height <= visibleArea.maxY
    }

    // MARK: - Time label

    /// Shows the time beside the current line, or hides the label when nil.
    func showTime(_ time: TimeInterval?, lineCount: Int) {
        guard isEngaged, let time else {
            remove(timeLabel)
            return
        }
        timeLabel.update(TimeLabelView(time: time))
        let size = timeLabel.frame.size
        let hasRoomRight = panel.frame.maxX + gap + size.width <= visibleArea.maxX
        let anchor = LyricsLayer.anchorY(in: panel.frame.size, lineCount: lineCount)
        timeLabel.setFrameOrigin(NSPoint(
            x: hasRoomRight ? panel.frame.maxX + gap : panel.frame.minX - gap - size.width,
            y: panel.frame.maxY - anchor - size.height / 2
        ))
        if timeLabel.parent == nil {
            panel.addChildWindow(timeLabel, ordered: .above)
        }
    }

    // MARK: - Quick settings

    private var isQuickSettingsOpen: Bool { quickSettings?.isVisible ?? false }

    private func toggleQuickSettings() {
        if isQuickSettingsOpen {
            closeQuickSettings()
            return
        }
        let settings = FloatingPanel(
            QuickSettingsView(onOpenSettings: { [weak self] in
                self?.disengage()
                self?.onOpenSettings?()
            }),
            takesKeyboard: true
        )
        settings.onClose = { [weak self] in self?.quickSettingsClosed() }
        quickSettings = settings
        remove(hint)
        if noticePlace == .lyrics { hideNotice() }

        let size = settings.frame.size
        let area = visibleArea
        let anchors = panel.frame.union(bar.frame)
        let fitsBelow = anchors.minY - gap - size.height >= area.minY
        let y = fitsBelow ? anchors.minY - gap - size.height : anchors.maxY + gap
        settings.setFrameOrigin(NSPoint(
            x: min(max(panel.frame.midX - size.width / 2, area.minX + gap), area.maxX - gap - size.width),
            y: min(max(y, area.minY + gap), area.maxY - gap - size.height)
        ))
        settings.makeKeyAndOrderFront(nil)
        NSCursor.arrow.set()
        updateBar()
    }

    private func closeQuickSettings() {
        guard isQuickSettingsOpen else { return }
        quickSettings?.close()
    }

    private func quickSettingsClosed() {
        quickSettings = nil
        NSColorPanel.shared.orderOut(nil)
        updateBar()
        pointerMoved()
    }

    // MARK: - Notices

    enum NoticePlace {
        /// Under the menu bar, for when the lyrics are hidden or the notice isn't about them.
        case corner
        /// Under the lyrics.
        case lyrics
    }

    func showNotice(_ view: NoticeView, at place: NoticePlace = .corner, duration: TimeInterval = 3.5) {
        notice.update(view)
        notice.ignoresMouseEvents = view.actions.isEmpty
        noticePlace = place
        placeNotice()
        notice.orderFront(nil)
        hideNotice(after: duration)
    }

    func hideNotice() {
        noticeTimer?.cancel()
        noticeTimer = nil
        notice.orderOut(nil)
    }

    private func hideNotice(after delay: TimeInterval) {
        noticeTimer?.cancel()
        let timer = DispatchWorkItem { [weak self] in
            guard let self else { return }
            // Don't take a button away from under the pointer
            if !notice.ignoresMouseEvents, notice.frame.contains(NSEvent.mouseLocation) {
                hideNotice(after: 1)
            } else {
                hideNotice()
            }
        }
        noticeTimer = timer
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: timer)
    }

    private func placeNotice() {
        let size = notice.frame.size
        let area = visibleArea
        switch noticePlace {
        case .corner:
            notice.setFrameOrigin(NSPoint(x: area.maxX - size.width - 16, y: area.maxY - size.height - 12))
        case .lyrics:
            // Below the lyrics, past the bar if that is there too. Above when there is no room.
            let below = panel.frame.minY - gap - (hasRoomAbove ? 0 : bar.frame.height + gap) - size.height
            let above = panel.frame.maxY + gap + bar.frame.height + gap
            notice.setFrameOrigin(NSPoint(
                x: min(max(panel.frame.midX - size.width / 2, area.minX + gap), area.maxX - gap - size.width),
                y: below >= area.minY ? below : above
            ))
        }
    }
}
