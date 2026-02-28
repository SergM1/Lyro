import AppKit
import SwiftUI
import os

/// Container view that passes clicks through to apps behind when no subview claims the hit.
private final class PassthroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        // Ask subviews (in front-to-back order). If none claim, return nil → click-through.
        // point is already in self's coordinate system — hitTest expects superview coords.
        for subview in subviews.reversed() {
            if let hit = subview.hitTest(point) {
                return hit
            }
        }
        return nil
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "smlsv.Lyro", category: "AppDelegate")

    var overlayPanel: NSPanel?
    private var hostingView: OverlayHostingView?
    private var blurView: NSVisualEffectView?

    let spotifyService = SpotifyService()
    let lyricsService = LyricsService()
    let syncEngine = LyricsSyncEngine()

    private var syncTimer: Timer?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?

    private var lastRenderedLineIndex: Int = -1
    private var lastRenderedLineCount: Int = 0
    private var lastRenderedHover: Bool = false
    private var lastRenderedWidth: CGFloat = 0
    private var lastRenderedHeight: CGFloat = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        createOverlayPanel()
        spotifyService.startPolling()
        startSyncLoop()
        handleUpdate()
    }

    private func createOverlayPanel() {
        let frame = savedFrame() ?? defaultFrame()

        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        // Passthrough container — returns nil from hitTest when no subview claims
        let container = PassthroughView(frame: NSRect(origin: .zero, size: frame.size))
        container.wantsLayer = true
        container.layer?.backgroundColor = .clear
        container.autoresizingMask = [.width, .height]

        // Blur view (hidden by default)
        let blur = NSVisualEffectView(frame: container.bounds)
        blur.material = .hudWindow
        blur.blendingMode = .behindWindow
        blur.state = .active
        blur.wantsLayer = true
        blur.layer?.cornerRadius = 12
        blur.layer?.masksToBounds = true
        blur.autoresizingMask = [.width, .height]
        blur.isHidden = true
        container.addSubview(blur)
        blurView = blur

        // Hosting view on top
        let hosting = OverlayHostingView(rootView: OverlayView(lines: [], currentLineIndex: 0))
        hosting.frame = container.bounds
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = .clear
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        hostingView = hosting

        panel.contentView = container
        panel.setFrame(frame, display: true)
        panel.orderFront(nil)
        overlayPanel = panel
        setupMouseMonitors()
        logger.info("Overlay panel created")
    }

    private func defaultFrame() -> NSRect {
        if let screen = NSScreen.main {
            let sf = screen.visibleFrame
            return NSRect(x: sf.midX - 200, y: sf.minY + 60, width: 400, height: 200)
        }
        return NSRect(x: 0, y: 0, width: 400, height: 200)
    }

    private func savedFrame() -> NSRect? {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: SettingsKey.overlayX) != nil else { return nil }
        let x = defaults.double(forKey: SettingsKey.overlayX)
        let y = defaults.double(forKey: SettingsKey.overlayY)
        let w = defaults.double(forKey: SettingsKey.overlayWidth)
        let h = defaults.double(forKey: SettingsKey.overlayHeight)
        guard w >= 250, h >= 120 else { return nil }
        return NSRect(x: x, y: y, width: w, height: h)
    }

    // MARK: - Mouse event monitors (global + local)

    private func setupMouseMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            self?.handleMouseMoved()
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            self?.handleMouseMoved()
            return event
        }
    }

    private func handleMouseMoved() {
        guard let panel = overlayPanel, panel.isVisible,
              let hosting = hostingView else { return }

        // Don't toggle mid-drag — panel must stay interactive
        if hosting.isDragging { return }

        let screenPoint = NSEvent.mouseLocation
        let inPanel = panel.frame.contains(screenPoint)

        if inPanel && hosting.isInteractiveRegion(screenPoint: screenPoint) {
            panel.ignoresMouseEvents = false
            updateHoverState(isInside: true)
            if let cursor = hosting.cursorForScreenPoint(screenPoint) {
                cursor.set()
            }
        } else {
            panel.ignoresMouseEvents = true
            updateHoverState(isInside: inPanel)
            NSCursor.arrow.set()
        }
    }

    private func updateHoverState(isInside: Bool) {
        guard let hosting = hostingView, hosting.isMouseInside != isInside else { return }
        hosting.isMouseInside = isInside
        refreshOverlay()
    }

    private func startSyncLoop() {
        syncTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.handleUpdate()
        }
    }

    private var lastTrackKey: String?

    private func handleUpdate() {
        // Handle track changes
        if let track = spotifyService.currentTrack {
            let key = "\(track.name)|\(track.artist)"

            // Defensive: if lyrics were lost (e.g. Spotify restart), re-trigger fetch
            if syncEngine.lines.isEmpty && !lyricsService.isFetching && lastTrackKey != nil {
                lastTrackKey = nil
            }

            if key != lastTrackKey {
                lastTrackKey = key
                Task { @MainActor in
                    await lyricsService.fetchLyrics(for: track)
                    syncEngine.loadLyrics(lyricsService.currentResult)
                    refreshOverlay()
                }
            }

            // Update sync position
            if spotifyService.isPlaying {
                syncEngine.update(position: spotifyService.interpolatedPosition)
            }

            // Only refresh when state actually changes — avoids interrupting SwiftUI animations
            let currentHover = hostingView?.isMouseInside ?? false
            let currentWidth = overlayPanel?.frame.width ?? 0
            let currentHeight = overlayPanel?.frame.height ?? 0
            let needsRefresh =
                syncEngine.currentLineIndex != lastRenderedLineIndex ||
                syncEngine.visibleLines.count != lastRenderedLineCount ||
                currentHover != lastRenderedHover ||
                currentWidth != lastRenderedWidth ||
                currentHeight != lastRenderedHeight

            if needsRefresh {
                refreshOverlay()
                lastRenderedLineIndex = syncEngine.currentLineIndex
                lastRenderedLineCount = syncEngine.visibleLines.count
                lastRenderedHover = currentHover
                lastRenderedWidth = currentWidth
                lastRenderedHeight = currentHeight
            }
            overlayPanel?.orderFront(nil)
        } else {
            if lastTrackKey != nil {
                lastTrackKey = nil
                syncEngine.loadLyrics(nil)
                lyricsService.clearCache()
                refreshOverlay()
            }
        }
    }

    private func refreshOverlay() {
        let style = BackgroundStyle(rawValue: UserDefaults.standard.string(forKey: SettingsKey.backgroundStyle) ?? "") ?? .none
        let width = overlayPanel?.frame.width ?? 400
        let height = overlayPanel?.frame.height ?? 200

        hostingView?.rootView = OverlayView(
            lines: syncEngine.visibleLines,
            currentLineIndex: syncEngine.currentLineIndex,
            isHovering: hostingView?.isMouseInside ?? false,
            backgroundStyle: style,
            panelWidth: width,
            panelHeight: height
        )

        blurView?.isHidden = (style != .vibrancyBlur)
    }

    func toggleOverlay() {
        guard let panel = overlayPanel else { return }
        if panel.isVisible {
            panel.orderOut(nil)
            panel.ignoresMouseEvents = true
            NSCursor.arrow.set()
        } else {
            panel.orderFront(nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        spotifyService.stopPolling()
        syncTimer?.invalidate()
        if let m = globalMouseMonitor { NSEvent.removeMonitor(m) }
        if let m = localMouseMonitor { NSEvent.removeMonitor(m) }
    }
}
