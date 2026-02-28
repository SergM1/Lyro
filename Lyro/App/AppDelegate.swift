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

    private var lineTimer: DispatchSourceTimer?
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

    // Onboarding
    private var onboardingWindow: NSWindow?

    // Toggle + pause tracking
    private var isOverlayHidden = false
    private var wasHiddenByPause = false

    // Adaptive text color
    private var adaptiveColorTimer: DispatchSourceTimer?
    private var adaptiveColorObserver: NSObjectProtocol?
    private var currentAdaptiveLuminance: BackgroundLuminance?
    private var colorTransitionTimer: DispatchSourceTimer?
    private var transitionFromColor: Color?
    private var transitionToColor: Color?
    private var transitionProgress: Double = 1.0

    private var lastTrackKey: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if UserDefaults.standard.bool(forKey: SettingsKey.onboardingCompleted) {
            startNormal()
        } else {
            showOnboarding()
        }
    }

    private func startNormal() {
        createOverlayPanel()

        spotifyService.onPollUpdate = { [weak self] in
            self?.handlePollUpdate()
        }
        spotifyService.startPolling()

        adaptiveColorObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.updateAdaptiveColorState()
        }
        updateAdaptiveColorState()
    }

    // MARK: - Onboarding

    private func showOnboarding() {
        let onboardingView = OnboardingView { [weak self] in
            self?.completeOnboarding()
        }

        let hostingController = NSHostingController(rootView: onboardingView)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 360),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Welcome to Lyro"
        window.contentViewController = hostingController
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        onboardingWindow = window
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func completeOnboarding() {
        UserDefaults.standard.set(true, forKey: SettingsKey.onboardingCompleted)
        onboardingWindow?.close()
        onboardingWindow = nil
        startNormal()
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
        hosting.onResize = { [weak self] in self?.refreshOverlay() }
        hosting.onDragEnd = { [weak self] in self?.handleMouseMoved() }
        container.addSubview(hosting)
        hostingView = hosting

        panel.contentMinSize = NSSize(width: 250, height: 120)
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

    // MARK: - Poll-driven update (replaces 30fps timer)

    private func handlePollUpdate() {
        guard !isOverlayHidden else { return }

        if let track = spotifyService.currentTrack {
            let key = "\(track.name)|\(track.artist)"

            if syncEngine.lines.isEmpty && !lyricsService.isFetching && lastTrackKey != nil {
                lastTrackKey = nil
            }

            if key != lastTrackKey {
                lastTrackKey = key
                cancelLineTimer()
                Task { @MainActor in
                    await lyricsService.fetchLyrics(for: track)
                    syncEngine.loadLyrics(lyricsService.currentResult)
                    refreshOverlay()
                    scheduleNextLineChange()
                }
            }

            if spotifyService.isPlaying {
                // Sync position from latest poll and refresh if line changed
                let changed = syncEngine.update(position: spotifyService.interpolatedPosition)
                if changed {
                    refreshOverlay()
                }

                if wasHiddenByPause {
                    wasHiddenByPause = false
                    overlayPanel?.orderFront(nil)
                }

                // (Re)schedule the precise timer for the next line transition
                scheduleNextLineChange()
            } else {
                cancelLineTimer()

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

            if !wasHiddenByPause {
                overlayPanel?.orderFront(nil)
            }
        } else {
            if lastTrackKey != nil {
                lastTrackKey = nil
                cancelLineTimer()
                syncEngine.loadLyrics(nil)
                lyricsService.clearCache()
                refreshOverlay()
                wasHiddenByPause = false
            }
        }
    }

    // MARK: - Precise line-change timer

    private func scheduleNextLineChange() {
        cancelLineTimer()

        guard spotifyService.isPlaying else { return }

        guard let delay = syncEngine.timeUntilNextLine(
            position: spotifyService.playerPosition,
            sampledAt: spotifyService.lastPollTime
        ) else { return }

        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + delay, leeway: .milliseconds(10))
        timer.setEventHandler { [weak self] in
            self?.handleLineTimerFire()
        }
        lineTimer = timer
        timer.resume()
    }

    private func handleLineTimerFire() {
        guard !isOverlayHidden, spotifyService.isPlaying else { return }

        let changed = syncEngine.update(position: spotifyService.interpolatedPosition)
        if changed {
            refreshOverlay()
        }

        // Schedule the next one
        scheduleNextLineChange()
    }

    private func cancelLineTimer() {
        lineTimer?.cancel()
        lineTimer = nil
    }

    // MARK: - Adaptive text color

    private func updateAdaptiveColorState() {
        let enabled = UserDefaults.standard.bool(forKey: SettingsKey.adaptiveTextColor)
        if enabled {
            if adaptiveColorTimer == nil {
                startAdaptiveColorSampling()
            }
        } else {
            if adaptiveColorTimer != nil {
                stopAdaptiveColorSampling()
                refreshOverlay()
            }
        }
    }

    private func startAdaptiveColorSampling() {
        stopAdaptiveColorSampling()
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: 2.5, leeway: .milliseconds(500))
        timer.setEventHandler { [weak self] in
            self?.sampleBackgroundColor()
        }
        adaptiveColorTimer = timer
        timer.resume()
    }

    private func stopAdaptiveColorSampling() {
        adaptiveColorTimer?.cancel()
        adaptiveColorTimer = nil
        colorTransitionTimer?.cancel()
        colorTransitionTimer = nil
        currentAdaptiveLuminance = nil
        transitionFromColor = nil
        transitionToColor = nil
        transitionProgress = 1.0
    }

    private func sampleBackgroundColor() {
        guard let panel = overlayPanel, panel.isVisible else { return }
        let newLum = AdaptiveColorSampler.sampleBehindPanel(
            windowNumber: panel.windowNumber,
            panelFrame: panel.frame,
            current: currentAdaptiveLuminance
        )
        if newLum != currentAdaptiveLuminance {
            let oldColor = currentTextColor()
            currentAdaptiveLuminance = newLum
            let newColor = currentTextColor()
            animateColorTransition(from: oldColor, to: newColor)
        }
    }

    private func animateColorTransition(from: Color, to: Color) {
        colorTransitionTimer?.cancel()
        transitionFromColor = from
        transitionToColor = to
        transitionProgress = 0.0
        let steps = 8
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now(), repeating: 0.05)
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.transitionProgress = min(1.0, self.transitionProgress + 1.0 / Double(steps))
            self.refreshOverlay()
            if self.transitionProgress >= 1.0 {
                self.colorTransitionTimer?.cancel()
                self.colorTransitionTimer = nil
                self.transitionFromColor = nil
                self.transitionToColor = nil
            }
        }
        colorTransitionTimer = timer
        timer.resume()
    }

    // MARK: - Helpers

    private func currentTextColor() -> Color {
        if let from = transitionFromColor, let to = transitionToColor, transitionProgress < 1.0 {
            return from.interpolated(to: to, t: transitionProgress)
        }
        if UserDefaults.standard.bool(forKey: SettingsKey.adaptiveTextColor),
           let lum = currentAdaptiveLuminance {
            return lum == .dark ? .white : Color(hex: "#1A1A1A")
        }
        let hex = UserDefaults.standard.string(forKey: SettingsKey.textColorHex) ?? "#FFFFFF"
        return Color(hex: hex)
    }

    private func refreshOverlay() {
        let width = overlayPanel?.frame.width ?? 400
        let height = overlayPanel?.frame.height ?? 200

        hostingView?.rootView = OverlayView(
            lines: syncEngine.visibleLines,
            currentLineIndex: syncEngine.currentLineIndex,
            isHovering: hostingView?.isMouseInside ?? false,
            panelWidth: width,
            panelHeight: height,
            textColor: currentTextColor()
        )
    }

    func resetOverlayPosition() {
        let frame = defaultFrame()
        overlayPanel?.setFrame(frame, display: true, animate: true)
        let defaults = UserDefaults.standard
        defaults.set(frame.origin.x, forKey: SettingsKey.overlayX)
        defaults.set(frame.origin.y, forKey: SettingsKey.overlayY)
        defaults.set(frame.width, forKey: SettingsKey.overlayWidth)
        defaults.set(frame.height, forKey: SettingsKey.overlayHeight)
        refreshOverlay()
    }

    func toggleOverlay() {
        guard let panel = overlayPanel else { return }
        if panel.isVisible && !isOverlayHidden {
            panel.orderOut(nil)
            panel.ignoresMouseEvents = true
            NSCursor.arrow.set()
            isOverlayHidden = true
            cancelLineTimer()
        } else {
            isOverlayHidden = false
            wasHiddenByPause = false
            panel.orderFront(nil)
            scheduleNextLineChange()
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

    // MARK: - URL scheme

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            guard url.scheme == "lyrics" else { continue }
            let command = url.host?.lowercased()
            switch command {
            case "toggle":
                toggleOverlay()
            case "show":
                isOverlayHidden = false
                wasHiddenByPause = false
                overlayPanel?.orderFront(nil)
                scheduleNextLineChange()
            case "hide":
                overlayPanel?.orderOut(nil)
                overlayPanel?.ignoresMouseEvents = true
                NSCursor.arrow.set()
                isOverlayHidden = true
                cancelLineTimer()
            default:
                break
            }
        }
    }

    // MARK: - Check for updates

    func checkForUpdates() {
        Task { @MainActor in
            let result = await UpdateService.checkForUpdate()
            let alert = NSAlert()

            if let result {
                alert.messageText = "Update Available"
                alert.informativeText = "Version \(result.newVersion) is available! Your settings will be preserved. You may need to re-enable Screen Recording permission after updating."
                alert.addButton(withTitle: "Download")
                alert.addButton(withTitle: "Later")
                let response = alert.runModal()
                if response == .alertFirstButtonReturn {
                    if let url = URL(string: result.url) {
                        NSWorkspace.shared.open(url)
                    }
                }
            } else {
                alert.messageText = "You're Up to Date"
                alert.informativeText = "Lyro is running the latest version."
                alert.addButton(withTitle: "OK")
                alert.runModal()
            }
        }
    }

    // MARK: - Lifecycle

    func applicationWillTerminate(_ notification: Notification) {
        spotifyService.stopPolling()
        cancelLineTimer()
        stopAdaptiveColorSampling()
        if let obs = adaptiveColorObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        if let m = globalMouseMonitor { NSEvent.removeMonitor(m) }
        if let m = localMouseMonitor { NSEvent.removeMonitor(m) }
        tearDownSettings()
    }
}
