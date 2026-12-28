import AppKit
import SwiftUI
import os

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "smlsv.Lyro", category: "AppDelegate")

    var overlayPanel: NSPanel?
    private var hostingView: OverlayHostingView?

    let playerService = PlayerService()
    let lyricsService = LyricsService()
    let syncEngine = LyricsSyncEngine()

    private let scroller = LyricsScroller()
    private var controls: OverlayControls?
    private lazy var hotKey = HotKey { [weak self] in self?.toggleOverlay() }

    /// Where the song was before the user scrolled, offered on the bar for a few seconds.
    private var returnPoint: TimeInterval?
    private var returnTimer: DispatchWorkItem?
    private var hasMovedSong = false

    private var lineTimer: DispatchSourceTimer?

    // Settings window
    private var settingsWindow: NSWindow?
    private var windowCloseObserver: NSObjectProtocol?

    // Onboarding
    private var onboardingWindow: NSWindow?
    private var onboardingCloseObserver: NSObjectProtocol?
    /// Set while the welcome window is in charge and the demo song plays.
    private var guide: OnboardingGuide?

    // Toggle + pause tracking
    private var isOverlayHidden = false
    private var wasHiddenByPause = false
    /// The user said all lyrics for this song are wrong.
    private var isHiddenForSong = false

    // Adaptive text color
    private var adaptiveColorTimer: DispatchSourceTimer?
    private var defaultsObserver: NSObjectProtocol?
    private var currentAdaptiveLuminance: BackgroundLuminance?
    private var colorTransitionTimer: DispatchSourceTimer?
    private var transitionFromColor: Color?
    private var transitionToColor: Color?
    private var transitionProgress: Double = 1.0

    private var lastTrackKey: String?
    /// The song whose lyrics were last checked for timings, so the user is told once per song.
    private var announcedTrackKey: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if UserDefaults.standard.bool(forKey: SettingsKey.onboardingCompleted) {
            startNormal()
        } else {
            showOnboarding()
        }
    }

    /// macOS quits and reopens Lyro after Screen Recording is allowed. Quitting closes the welcome window too,
    /// which must not count as the user closing it, or onboarding wouldn't continue.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        stopWatchingOnboardingClose()
        return .terminateNow
    }

    private func startNormal() {
        setUpOverlay()
        playerService.startPolling()
    }

    private func setUpOverlay() {
        createOverlayPanel()

        playerService.onPollUpdate = { [weak self] in
            self?.handlePollUpdate()
        }

        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.settingsChanged()
        }
        settingsChanged()
    }

    private func settingsChanged() {
        updateAdaptiveColorState()
        hotKey.listen(for: KeyShortcut.saved)
        updateAutoScroll()
        refreshOverlay()
    }

    // MARK: - Onboarding

    /// The welcome window teaches with the real lyrics: they float over it and play a demo song.
    private func showOnboarding() {
        let guide = OnboardingGuide()
        guide.onPermissionsDone = { seesColors in
            if seesColors { UserDefaults.standard.set(true, forKey: SettingsKey.adaptiveTextColor) }
        }
        self.guide = guide

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: OnboardingView.size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Welcome to Lyro"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: OnboardingView(guide: guide, shortcut: KeyShortcut.saved) { [weak self] in
            self?.finishOnboarding()
        })
        window.setContentSize(OnboardingView.size)
        window.center()
        window.makeKeyAndOrderFront(nil)
        onboardingWindow = window
        onboardingCloseObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self] _ in
            self?.onboardingClosed()
        }

        if overlayPanel == nil { setUpOverlay() }
        playDemoSong(over: window)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func playDemoSong(over window: NSWindow) {
        guard let panel = overlayPanel else { return }
        let size = NSSize(width: 400, height: 160)
        panel.setFrame(NSRect(
            x: window.frame.midX - size.width / 2,
            y: window.frame.maxY - OnboardingView.desktopHeight + 24,
            width: size.width, height: size.height
        ), display: true)
        // Moves along with the window
        window.addChildWindow(panel, ordered: .above)
        isOverlayHidden = false
        panel.alphaValue = 1

        playerService.playDemo(from: DemoSong.start)
        syncEngine.loadDemo(DemoSong.lines)
        syncEngine.update(position: playerService.interpolatedPosition)
        showNewLyrics()
    }

    /// Closed by hand. Once a music app is connected, that's as good as skipping the rest.
    private func onboardingClosed() {
        if guide?.playerAccess == .allowed {
            finishOnboarding()
        } else {
            tearDownOnboarding()
            controls?.disengage()
            cancelLineTimer()
            overlayPanel?.orderOut(nil)
        }
    }

    private func finishOnboarding() {
        guard let window = onboardingWindow, let panel = overlayPanel else { return }
        UserDefaults.standard.set(true, forKey: SettingsKey.onboardingCompleted)
        // Lyrics left over the welcome window glide to their usual place. Others stay where the user put them.
        let isOverWindow = window.frame.intersects(panel.frame)
        tearDownOnboarding()
        guide?.finish()
        guide = nil
        window.close()

        controls?.disengage()
        controls?.hideNotice()
        if isOverlayHidden {
            isOverlayHidden = false
            fadeOverlay(to: 1)
        }
        if isOverWindow { resetOverlayPosition() }

        cancelLineTimer()
        playerService.stopDemo()
        showFetchedLyrics()
        playerService.startPolling()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            guard let self, !playerService.isPlaying, !isOverlayHidden else { return }
            controls?.showNotice(
                NoticeView(text: Text("Play a song and its lyrics appear here")), at: .lyrics, duration: 10
            )
        }
    }

    private func stopWatchingOnboardingClose() {
        if let onboardingCloseObserver { NotificationCenter.default.removeObserver(onboardingCloseObserver) }
        onboardingCloseObserver = nil
    }

    private func tearDownOnboarding() {
        stopWatchingOnboardingClose()
        if let overlayPanel {
            onboardingWindow?.removeChildWindow(overlayPanel)
            // As a child window it took the welcome window's level
            overlayPanel.level = .floating
        }
        onboardingWindow = nil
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

        let hosting = OverlayHostingView()
        hosting.wantsLayer = true
        hosting.onScroll = { [weak self] in self?.scrollLyrics($0) }
        hostingView = hosting

        panel.contentMinSize = OverlayHostingView.minSize
        panel.contentView = hosting
        panel.setFrame(frame, display: true)
        panel.orderFront(nil)
        overlayPanel = panel

        let controls = OverlayControls(panel: panel, hosting: hosting)
        controls.onHide = { [weak self] in self?.hideFromBar() }
        controls.onOpenSettings = { [weak self] in self?.openSettings() }
        controls.onReturn = { [weak self] in self?.returnSong() }
        controls.onAutoScroll = { [weak self] in self?.toggleAutoScroll() }
        controls.onWrongLyrics = { [weak self] in self?.lyricsAreWrong() }
        controls.onEngage = { [weak self] in self?.guide?.learn(.rest) }
        controls.onPointedAtButton = { [weak self] in self?.guide?.learn(.point) }
        controls.onMoved = { [weak self] in self?.guide?.learn(.move) }
        controls.onClickCaught = { [weak self] in self?.offerToPassClicksOn() }
        controls.onDisengage = { [weak self] in self?.scroller.finishScrolling() }
        self.controls = controls

        scroller.attach(to: hosting)
        scroller.onFrame = { [weak self] in self?.refreshOverlay() }
        scroller.onSettle = { [weak self] in self?.moveSong(toLine: $0) }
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
        guard w >= OverlayHostingView.minSize.width, h >= OverlayHostingView.minSize.height else { return nil }
        return NSRect(x: x, y: y, width: w, height: h)
    }

    // MARK: - Scrolling through the song

    private func scrollLyrics(_ event: NSEvent) {
        guard !syncEngine.lines.isEmpty, let hosting = hostingView else {
            controls?.disengage()
            return
        }
        let distance = event.scrollingDeltaY
        guard distance != 0, abs(distance) >= abs(event.scrollingDeltaX) else { return }

        // Without timings, scrolling moves only the lyrics, so there is nothing to go back to
        if !scroller.motion.isScrolling, syncEngine.timing == .synced {
            returnTimer?.cancel()
            controls?.setReturnPoint(nil)
            // Several scrolls in a row still go back to where the song first was
            returnPoint = returnPoint ?? playerService.interpolatedPosition
        }

        if event.hasPreciseScrollingDeltas {
            scroller.scroll(byLines: -distance / distanceToNextLine(in: hosting.bounds.size), direct: true)
        } else {
            // One notch of a mouse wheel is one line
            scroller.scroll(byLines: distance > 0 ? -1 : 1, direct: false)
        }
        showScrollTime()
    }

    /// How far the column travels for one line. More where lines that wrap come in or go out.
    private func distanceToNextLine(in size: CGSize) -> CGFloat {
        let style = LyricsStyle.saved
        let lines = syncEngine.lines
        let current = Int(scroller.motion.position.rounded(.down))
        let heights = [current - style.linesBefore, current + style.linesAfter + 1].map { index in
            let text = lines.indices.contains(index) ? lines[index].text : ""
            return LyricsLayer.height(of: text, in: size, lineCount: style.lineCount)
        }
        return (heights[0] + heights[1]) / 2 + LyricsColumn.spacing
    }

    private func showScrollTime() {
        let motion = scroller.motion
        let time = motion.isScrolling && syncEngine.timing == .synced
            ? syncEngine.lines[motion.nearestLine].timestamp
            : nil
        controls?.showTime(time, lineCount: LyricsStyle.saved.lineCount)
    }

    private func moveSong(toLine index: Int) {
        showScrollTime()
        guide?.learn(.scroll)
        guard syncEngine.timing == .synced else {
            correctPace(line: index)
            return
        }
        if index == syncEngine.currentLineIndex {
            // Back where it started: nothing to move, unless an earlier scroll can still be undone
            offerReturn(isNew: false)
            return
        }
        // Just inside the line, so rounding can't land on the one before
        seek(to: syncEngine.lines[index].timestamp + 0.05)
        offerReturn(isNew: true)
    }

    private func offerReturn(isNew: Bool) {
        if isNew { hasMovedSong = true }
        guard hasMovedSong else {
            returnPoint = nil
            return
        }
        controls?.setReturnPoint(returnPoint)
        returnTimer?.cancel()
        let timer = DispatchWorkItem { [weak self] in self?.forgetReturnPoint() }
        returnTimer = timer
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: timer)
    }

    private func forgetReturnPoint() {
        returnTimer?.cancel()
        returnTimer = nil
        returnPoint = nil
        hasMovedSong = false
        controls?.setReturnPoint(nil)
    }

    private func returnSong() {
        guard let returnPoint else { return }
        forgetReturnPoint()
        seek(to: returnPoint)
    }

    private func seek(to position: TimeInterval) {
        playerService.seek(to: position)
        syncEngine.update(position: position)
        scroller.follow(line: syncEngine.currentLineIndex)
        scheduleNextLineChange()
    }

    // MARK: - Poll-driven update

    private func handlePollUpdate() {
        guard !isOverlayHidden else { return }

        if let track = playerService.currentTrack {
            let key = SongMemory.key(for: track)

            if syncEngine.lines.isEmpty && !lyricsService.isFetching && lastTrackKey != nil {
                lastTrackKey = nil
            }

            if key != lastTrackKey {
                lastTrackKey = key
                cancelLineTimer()
                Task { @MainActor in
                    await lyricsService.fetchLyrics(for: track)
                    guard lastTrackKey == key else { return }
                    showFetchedLyrics()
                    if announcedTrackKey != key {
                        announcedTrackKey = key
                        controls?.hideNotice()
                        offerAutoScroll()
                    }
                }
            }

            // Also while paused, when the song can still be moved in the player
            if syncEngine.update(position: playerService.interpolatedPosition) {
                scroller.follow(line: syncEngine.currentLineIndex)
            }

            if playerService.isPlaying {
                if wasHiddenByPause {
                    wasHiddenByPause = false
                    if !isHiddenForSong { fadeOverlay(to: 1) }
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
                        controls?.disengage()
                        overlayPanel?.orderOut(nil)
                        wasHiddenByPause = true
                    }
                }
            }

            if !wasHiddenByPause, !isHiddenForSong {
                overlayPanel?.orderFront(nil)
            }
        } else {
            if lastTrackKey != nil {
                lastTrackKey = nil
                announcedTrackKey = nil
                cancelLineTimer()
                lyricsService.clearCache()
                controls?.hideNotice()
                showFetchedLyrics()
                wasHiddenByPause = false
            }
        }
    }

    /// Shows what `lyricsService` found: lyrics, none, or nothing the user hasn't rejected.
    private func showFetchedLyrics() {
        syncEngine.loadLyrics(lyricsService.currentResult)
        if isAutoScrollOn {
            syncEngine.setEstimatedTimestamps(lyricsService.estimatedTimestamps())
        }
        syncEngine.update(position: playerService.interpolatedPosition)
        showNewLyrics()

        if isHiddenForSong != lyricsService.hasRejectedEverything {
            isHiddenForSong.toggle()
            if isHiddenForSong {
                controls?.disengage()
                fadeOverlay(to: 0)
            } else if !isOverlayHidden, !wasHiddenByPause {
                fadeOverlay(to: 1)
            }
        }
    }

    private func showNewLyrics() {
        forgetReturnPoint()
        controls?.showTime(nil, lineCount: 0)
        updateLyricsButtons()
        // Without timing the lyrics stand still, so start with the first lines filling the overlay
        let line = syncEngine.timing == .none
            ? max(0, min(LyricsStyle.saved.linesBefore, syncEngine.lines.count - 1))
            : syncEngine.currentLineIndex
        scroller.reset(lineCount: syncEngine.lines.count, line: line)
        scheduleNextLineChange()
    }

    private func updateLyricsButtons() {
        let isWithoutTimings = !syncEngine.lines.isEmpty && syncEngine.timing != .synced
        controls?.setLyrics(
            available: !syncEngine.lines.isEmpty,
            isAutoScrolling: isWithoutTimings ? syncEngine.timing == .estimated : nil
        )
    }

    // MARK: - Lyrics without timings

    private var isAutoScrollOn: Bool { UserDefaults.standard.bool(forKey: SettingsKey.autoScroll) }

    private func offerAutoScroll() {
        guard !syncEngine.lines.isEmpty, syncEngine.timing == .none, !isOverlayHidden, !wasHiddenByPause else { return }
        controls?.showNotice(
            NoticeView(text: Text("No timings for this song"), actions: [autoScrollAction]),
            at: .lyrics, duration: 10
        )
    }

    private var autoScrollAction: NoticeView.Action {
        .init(title: "Auto-scroll", isProminent: true) { [weak self] in self?.toggleAutoScroll() }
    }

    /// One choice for all songs without timings.
    private func toggleAutoScroll() {
        UserDefaults.standard.set(!isAutoScrollOn, forKey: SettingsKey.autoScroll)
        updateAutoScroll()
        if isAutoScrollOn {
            controls?.showNotice(
                NoticeView(text: Text("The pace is a guess. Scroll to the line you hear to correct it.")),
                at: .lyrics, duration: 8
            )
        } else {
            controls?.hideNotice()
        }
    }

    /// Starts or stops following guessed timings when the setting changed.
    private func updateAutoScroll() {
        guard !syncEngine.lines.isEmpty, syncEngine.timing != .synced,
              isAutoScrollOn != (syncEngine.timing == .estimated) else { return }
        if isAutoScrollOn {
            followEstimatedPace()
        } else {
            syncEngine.setEstimatedTimestamps(nil)
            cancelLineTimer()
            refreshOverlay()
        }
        updateLyricsButtons()
    }

    private func followEstimatedPace() {
        syncEngine.setEstimatedTimestamps(lyricsService.estimatedTimestamps())
        syncEngine.update(position: playerService.interpolatedPosition)
        scroller.follow(line: syncEngine.currentLineIndex)
        scheduleNextLineChange()
    }

    /// The user scrolled to the line they hear, so the rest is paced from there.
    private func correctPace(line: Int) {
        guard syncEngine.timing == .estimated, line != syncEngine.currentLineIndex else { return }
        lyricsService.correctPace(line: line, at: playerService.interpolatedPosition)
        followEstimatedPace()
        controls?.showNotice(NoticeView(text: Text("Got it. Lyro remembers this for the song.")), at: .lyrics)
    }

    // MARK: - Wrong lyrics

    private func lyricsAreWrong() {
        guard guide == nil else {
            controls?.showNotice(
                NoticeView(text: Text("With a real song, this finds other lyrics")), at: .lyrics
            )
            return
        }
        guard !lyricsService.isFetching, let rejected = lyricsService.currentResult?.entry else { return }
        controls?.showNotice(NoticeView(text: Text("Looking for other lyrics…")), at: .lyrics, duration: 60)
        changeLyrics { await $0.rejectCurrentLyrics() } then: { [weak self] in
            self?.announceReplacement(of: rejected)
        }
    }

    private func undoWrongLyrics() {
        controls?.hideNotice()
        changeLyrics { await $0.undoRejection() }
    }

    private func changeLyrics(
        _ change: @escaping (LyricsService) async -> Void, then finish: @escaping () -> Void = {}
    ) {
        let key = lastTrackKey
        Task { @MainActor in
            await change(lyricsService)
            // Another song may have started meanwhile
            guard lastTrackKey == key else { return }
            showFetchedLyrics()
            finish()
        }
    }

    private func announceReplacement(of rejected: LRCLIBResult) {
        let undo = NoticeView.Action(title: "Undo") { [weak self] in self?.undoWrongLyrics() }

        guard let entry = lyricsService.currentResult?.entry else {
            let text = lyricsService.searchFailed ? "Couldn’t reach the lyrics library" : "No other lyrics found"
            showNothingLeft(text, rejected: rejected, canReport: true, undo: undo)
            return
        }

        let title = Text(verbatim: shortened(entry.trackName ?? "")).bold()
        let artist = Text(verbatim: shortened(entry.artistName ?? ""))
        let isWithoutTiming = syncEngine.timing == .none
        controls?.showNotice(
            NoticeView(
                text: Text("Now: \(title) by \(artist)") + (isWithoutTiming ? Text(", no timings") : Text(verbatim: "")),
                actions: (isWithoutTiming ? [autoScrollAction] : []) + [undo]
            ),
            at: .lyrics, duration: 10
        )
    }

    private func showNothingLeft(_ text: String, rejected: LRCLIBResult, canReport: Bool, undo: NoticeView.Action) {
        var actions = [undo]
        // With another title or artist, the entry is fine and Lyro chose badly
        if canReport, let id = rejected.id, let track = playerService.currentTrack,
           LyricsMatcher.claimsToBe(track, rejected) {
            actions.insert(.init(title: "Report") { [weak self] in
                self?.report(id, rejected: rejected, undo: undo)
            }, at: 0)
        }
        controls?.showNotice(NoticeView(text: Text(text), actions: actions), duration: 14)
    }

    private func report(_ id: Int, rejected: LRCLIBResult, undo: NoticeView.Action) {
        let key = lastTrackKey
        showNothingLeft("Reporting…", rejected: rejected, canReport: false, undo: undo)
        Task { @MainActor in
            let isAccepted = await LRCLIBClient.report(entryID: id)
            guard lastTrackKey == key, isHiddenForSong else { return }
            showNothingLeft(
                isAccepted ? "Reported, thank you" : "Couldn’t send the report",
                rejected: rejected, canReport: !isAccepted, undo: undo
            )
        }
    }

    /// The user wants to see lyrics, but said all of this song's are wrong.
    private func offerRejectedLyrics() {
        controls?.showNotice(NoticeView(
            text: Text("You marked this song’s lyrics as wrong"),
            actions: [.init(title: "Show Them Again") { [weak self] in
                self?.controls?.hideNotice()
                self?.changeLyrics { await $0.forgetRejections() }
            }]
        ), duration: 8)
    }

    private func shortened(_ text: String) -> String {
        text.count > 32 ? text.prefix(30).trimmingCharacters(in: .whitespaces) + "…" : text
    }

    // MARK: - Precise line-change timer

    private func scheduleNextLineChange() {
        cancelLineTimer()

        guard playerService.isPlaying else { return }

        guard let delay = syncEngine.timeUntilNextLine(
            position: playerService.playerPosition,
            sampledAt: playerService.lastPollTime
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
        guard !isOverlayHidden, playerService.isPlaying else { return }

        if syncEngine.update(position: playerService.interpolatedPosition) {
            scroller.follow(line: syncEngine.currentLineIndex)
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
        let color = currentTextColor()
        var style = LyricsStyle.saved
        style.emphasis = switch syncEngine.timing {
        case .synced: .line
        case .estimated: .around
        case .none: .even
        }
        let motion = scroller.motion
        hostingView?.lyrics.show(LyricsLayer.Content(
            lines: syncEngine.lines,
            position: motion.position,
            lift: motion.lift,
            style: style,
            textColor: color
        ))
        hostingView?.setTextColor(NSColor(color))
    }

    /// A click on the lyrics is meant for the app behind, but macOS lets Lyro pass it on only with permission.
    private func offerToPassClicksOn() {
        guard guide == nil, !UserDefaults.standard.bool(forKey: SettingsKey.clickNoticeShown) else { return }
        UserDefaults.standard.set(true, forKey: SettingsKey.clickNoticeShown)
        controls?.showNotice(NoticeView(
            text: Text("Lyro caught that click. Click again to reach the app behind."),
            actions: [.init(title: "Always Let Clicks Through") { [weak self] in
                self?.controls?.hideNotice()
                ClickForwarder.requestPermission()
            }]
        ), duration: 10)
    }

    func resetOverlayPosition() {
        controls?.disengage()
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
        // The welcome window was closed before a music app was connected
        if guide != nil, onboardingWindow == nil {
            showOnboarding()
            return
        }
        guard let panel = overlayPanel else { return }
        if panel.isVisible && !isOverlayHidden {
            hideOverlay()
        } else {
            showOverlay()
        }
    }

    private func showOverlay() {
        isOverlayHidden = false
        wasHiddenByPause = false
        if isHiddenForSong, let track = playerService.currentTrack, SongMemory.key(for: track) == lastTrackKey {
            offerRejectedLyrics()
            return
        }
        fadeOverlay(to: 1)
        guide?.lyricsChanged(hidden: false)
        // Catch up with whatever played while hidden
        handlePollUpdate()
        handleLineTimerFire()
    }

    private func hideOverlay() {
        controls?.disengage()
        controls?.hideNotice()
        isOverlayHidden = true
        guide?.lyricsChanged(hidden: true)
        cancelLineTimer()
        fadeOverlay(to: 0)
    }

    private func fadeOverlay(to alpha: CGFloat) {
        guard let panel = overlayPanel else { return }
        if alpha > 0, !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFront(nil)
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            panel.animator().alphaValue = alpha
        } completionHandler: { [weak self] in
            if let self, isOverlayHidden || isHiddenForSong { panel.orderOut(nil) }
        }
    }

    /// Hidden with the mouse, so say how to get the lyrics back.
    private func hideFromBar() {
        hideOverlay()
        if let shortcut = KeyShortcut.saved {
            controls?.showNotice(NoticeView(text: Text("Lyrics hidden. Bring them back with"), keys: shortcut.keys))
        } else {
            controls?.showNotice(NoticeView(text: Text("Lyrics hidden. Bring them back from the menu bar.")))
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
    }

    private func tearDownSettings() {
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
                showOverlay()
            case "hide":
                hideOverlay()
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
                alert.informativeText = "Version \(result.newVersion) is available! Your settings will be preserved. You may need to re-enable Accessibility and Screen Recording permissions after updating."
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
        playerService.stopPolling()
        cancelLineTimer()
        stopAdaptiveColorSampling()
        if let obs = defaultsObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        controls?.stop()
        hotKey.stop()
        tearDownSettings()
    }
}
