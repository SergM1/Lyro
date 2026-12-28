import AppKit

/// A desktop music app Lyro can read the current track from.
nonisolated enum MusicPlayer: CaseIterable {
    case spotify
    case appleMusic

    var displayName: String {
        switch self {
        case .spotify: return "Spotify"
        case .appleMusic: return "Apple Music"
        }
    }

    var bundleIdentifier: String {
        switch self {
        case .spotify: return "com.spotify.client"
        case .appleMusic: return "com.apple.Music"
        }
    }

    /// Spotify reports track duration in milliseconds, Apple Music in seconds.
    private var durationUnitsPerSecond: Double {
        switch self {
        case .spotify: return 1000
        case .appleMusic: return 1
        }
    }

    var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).isEmpty
    }

    /// The name macOS uses for it in System Settings.
    var settingsName: String {
        switch self {
        case .spotify: return "Spotify"
        case .appleMusic: return "Music"
        }
    }

    // MARK: - The app itself

    private var appURL: URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)
    }

    var isInstalled: Bool { appURL != nil }

    var icon: NSImage? {
        appURL.map { NSWorkspace.shared.icon(forFile: $0.path) }
    }

    /// Opens it in the background and waits until it can be asked for permission.
    func openIfNeeded() async {
        guard !isRunning, let appURL else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        _ = try? await NSWorkspace.shared.openApplication(at: appURL, configuration: configuration)
        for _ in 0..<20 where !isRunning {
            try? await Task.sleep(for: .milliseconds(250))
        }
        // Just opened, it doesn't answer yet
        try? await Task.sleep(for: .seconds(1))
    }

    // MARK: - Permission

    /// Whether Lyro may send Apple Events to this player, which must be running.
    /// With `prompt`, macOS asks the user if they haven't decided yet, and this blocks until they answer.
    func hasAutomationPermission(prompt: Bool) -> Bool {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleIdentifier)
        return AEDeterminePermissionToAutomateTarget(
            target.aeDesc, typeWildCard, typeWildCard, prompt
        ) == noErr
    }

    // MARK: - Reading

    /// AppleScript isn't thread-safe: two scripts running at once can hang, so scripts take turns.
    private static let scriptQueue = DispatchQueue(label: "smlsv.Lyro.AppleScript")

    /// Current track and position, or nil if the player is closed, has no track, or can't be read.
    func readSnapshot() -> PlayerSnapshot? {
        // Checked before compiling the script: AppleScript shows a "Where is Spotify?"
        // dialog when asked to compile against an app that isn't installed.
        guard isRunning else { return nil }

        let script = """
        tell application id "\(bundleIdentifier)"
            if not running then return ""
            set trackName to name of current track
            set trackArtist to artist of current track
            set trackAlbum to album of current track
            set trackDuration to duration of current track
            set playerPos to player position
            set playerState to "paused"
            if player state is playing then set playerState to "playing"
            return trackName & "|||" & trackArtist & "|||" & trackAlbum & "|||" & (trackDuration as string) & "|||" & (playerPos as string) & "|||" & playerState
        end tell
        """

        let output: String? = Self.scriptQueue.sync {
            var error: NSDictionary?
            let result = NSAppleScript(source: script)?.executeAndReturnError(&error)
            return error == nil ? result?.stringValue : nil
        }
        return output.flatMap(parse)
    }

    /// Moves the current song to `position`, in seconds. Waits until the player reports the
    /// new position: right after a move, it still gives the old one for a moment.
    func setPosition(_ position: TimeInterval) {
        guard isRunning else { return }

        // Whole milliseconds, so the script has no decimal separator to get wrong
        let script = """
        tell application id "\(bundleIdentifier)"
            if not running then return
            set newPosition to \(Int(position * 1000)) / 1000
            set player position to newPosition
            repeat 25 times
                set distance to (player position) - newPosition
                if distance > -1 and distance < 1 then exit repeat
                delay 0.02
            end repeat
        end tell
        """

        Self.scriptQueue.sync {
            var error: NSDictionary?
            NSAppleScript(source: script)?.executeAndReturnError(&error)
        }
    }

    func parse(_ output: String) -> PlayerSnapshot? {
        let parts = output.components(separatedBy: "|||")
        guard parts.count == 6 else { return nil }

        // AppleScript formats numbers for the user's locale (e.g. comma vs dot)
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        let duration = formatter.number(from: parts[3])?.doubleValue ?? 0
        let position = formatter.number(from: parts[4])?.doubleValue ?? 0

        return PlayerSnapshot(
            player: self,
            track: Track(
                name: parts[0],
                artist: parts[1],
                album: parts[2],
                duration: duration / durationUnitsPerSecond
            ),
            position: position,
            isPlaying: parts[5] == "playing"
        )
    }
}
