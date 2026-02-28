import AppKit
import SwiftUI
import os

/// Container view that passes clicks through to apps behind when no subview claims the hit.
private final class PassthroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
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

    // Settings window
    private var settingsWindow: NSWindow?
    private var settingsObserver: NSObjectProtocol?
    private var windowCloseObserver: NSObjectProtocol?

    // Toggle + pause tracking
    private var isOverlayHidden = false
    private var wasHiddenByPause = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        createOverlayPanel()
        spotifyService.startPolling()
        startSyncLoop()
        handleUpdate()
    }

    // MARK: - Overlay panel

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

        let container = PassthroughView(frame: NSRect(origin: .zero, size: frame.size))
        container.wantsLayer = true
        container.layer?.backgroundColor = .clear
        container.autoresizingMask = [.width, .height]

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

    // MARK: - Mouse event monitors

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

    // MARK: - Sync loop

    private func startSyncLoop() {
        syncTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.handleUpdate()
        }
    }

    private var lastTrackKey: String?

    private func handleUpdate() {
        // Skip everything if user toggled the overlay off
        guard !isOverlayHidden else { return }

        if let track = spotifyService.currentTrack {
            let key = "\(track.name)|\(track.artist)"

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

            if spotifyService.isPlaying {
                syncEngine.update(position: spotifyService.interpolatedPosition)

                if wasHiddenByPause {
                    wasHiddenByPause = false
                    overlayPanel?.orderFront(nil)
                }
            } else {
                let behavior = PauseBehavior(rawValue:
                    UserDefaults.standard.string(forKey: SettingsKey.pauseBehavior) ?? ""
                ) ?? .freeze

                switch behavior {
                case .freeze:
                    break
                case .hideOverlay:
                    if overlayPanel?.isVisible ?? false {
                        overlayPanel?.orderOut(nil)
                        wasHiddenByPause = true
                    }
                }
            }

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
            if !wasHiddenByPause {
                overlayPanel?.orderFront(nil)
            }
        } else {
            if lastTrackKey != nil {
                lastTrackKey = nil
                syncEngine.loadLyrics(nil)
                lyricsService.clearCache()
                refreshOverlay()
                wasHiddenByPause = false
            }
        }
    }

    // MARK: - Helpers

    private func currentTextColor() -> Color {
        let hex = UserDefaults.standard.string(forKey: SettingsKey.textColorHex) ?? "#FFFFFF"
        return Color(hex: hex)
    }

    private func currentBlurOpacity() -> CGFloat {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: SettingsKey.blurOpacity) != nil
            ? CGFloat(defaults.double(forKey: SettingsKey.blurOpacity))
            : 1.0
    }

    private func currentTintOpacity() -> CGFloat {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: SettingsKey.tintOpacity) != nil
            ? CGFloat(defaults.double(forKey: SettingsKey.tintOpacity))
            : 0.4
    }

    private func refreshOverlay() {
        let defaults = UserDefaults.standard
        let style = BackgroundStyle(rawValue: defaults.string(forKey: SettingsKey.backgroundStyle) ?? "") ?? .none
        let width = overlayPanel?.frame.width ?? 400
        let height = overlayPanel?.frame.height ?? 200
        let blurOp = currentBlurOpacity()
        let tintOp = currentTintOpacity()

        hostingView?.rootView = OverlayView(
            lines: syncEngine.visibleLines,
            currentLineIndex: syncEngine.currentLineIndex,
            isHovering: hostingView?.isMouseInside ?? false,
            backgroundStyle: style,
            panelWidth: width,
            panelHeight: height,
            textColor: currentTextColor(),
            blurOpacity: blurOp,
            tintOpacity: tintOp
        )
    }

    func toggleOverlay() {
        guard let panel = overlayPanel else { return }
        if panel.isVisible && !isOverlayHidden {
            panel.orderOut(nil)
            panel.ignoresMouseEvents = true
            NSCursor.arrow.set()
            isOverlayHidden = true
        } else {
            isOverlayHidden = false
            wasHiddenByPause = false
            panel.orderFront(nil)
        }
    }

    // MARK: - Settings window

    func openSettings() {
        if let window = settingsWindow, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let settingsView = SettingsView()
        let hostingController = NSHostingController(rootView: settingsView)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 500),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Lyro Settings"
        window.contentViewController = hostingController
        window.isReleasedWhenClosed = false

        let fittingSize = hostingController.view.fittingSize
        window.setContentSize(NSSize(
            width: max(420, fittingSize.width),
            height: max(400, fittingSize.height)
        ))
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow = window

        windowCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            self?.tearDownSettings()
        }

        settingsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshOverlay()
        }
    }

    private func tearDownSettings() {
        if let obs = settingsObserver {
            NotificationCenter.default.removeObserver(obs)
            settingsObserver = nil
        }
        if let obs = windowCloseObserver {
            NotificationCenter.default.removeObserver(obs)
            windowCloseObserver = nil
        }
    }

    // MARK: - Lifecycle

    func applicationWillTerminate(_ notification: Notification) {
        spotifyService.stopPolling()
        syncTimer?.invalidate()
        if let m = globalMouseMonitor { NSEvent.removeMonitor(m) }
        if let m = localMouseMonitor { NSEvent.removeMonitor(m) }
        tearDownSettings()
    }
}
