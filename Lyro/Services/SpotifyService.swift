import Foundation
import AppKit
import os

@Observable
final class SpotifyService {
    private let logger = Logger(subsystem: "smlsv.Lyro", category: "SpotifyService")

    var currentTrack: Track?
    var playerPosition: TimeInterval = 0
    var isPlaying: Bool = false
    var isSpotifyRunning: Bool = false

    private var lastPollTime: Date = .now
    private var pollTimer: Timer?

    var interpolatedPosition: TimeInterval {
        guard isPlaying else { return playerPosition }
        return playerPosition + Date().timeIntervalSince(lastPollTime)
    }

    func startPolling() {
        guard pollTimer == nil else { return }
        logger.info("Starting Spotify polling")
        poll()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.poll()
        }
    }

    func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func poll() {
        let script = """
        if application "Spotify" is running then
            tell application "Spotify"
                set trackName to name of current track
                set trackArtist to artist of current track
                set trackAlbum to album of current track
                set trackDuration to duration of current track
                set playerPos to player position
                set playerState to player state as string
                return trackName & "|||" & trackArtist & "|||" & trackAlbum & "|||" & (trackDuration as string) & "|||" & (playerPos as string) & "|||" & playerState
            end tell
        else
            return "NOT_RUNNING"
        end if
        """

        var error: NSDictionary?
        guard let appleScript = NSAppleScript(source: script) else { return }

        let result = appleScript.executeAndReturnError(&error)

        if error != nil {
            isSpotifyRunning = false
            isPlaying = false
            currentTrack = nil
            return
        }

        guard let output = result.stringValue else {
            isSpotifyRunning = false
            isPlaying = false
            currentTrack = nil
            return
        }

        if output == "NOT_RUNNING" {
            isSpotifyRunning = false
            isPlaying = false
            currentTrack = nil
            return
        }

        let parts = output.components(separatedBy: "|||")
        guard parts.count == 6 else { return }

        isSpotifyRunning = true

        let name = parts[0]
        let artist = parts[1]
        let album = parts[2]
        // Spotify returns duration in milliseconds
        let durationMs = Double(parts[3]) ?? 0
        let position = Double(parts[4]) ?? 0
        let state = parts[5]

        isPlaying = state == "playing"
        playerPosition = position
        lastPollTime = Date()

        let track = Track(
            name: name,
            artist: artist,
            album: album,
            duration: durationMs / 1000.0
        )

        if !track.isSameTrack(as: currentTrack) {
            logger.info("Track changed: \(name) by \(artist)")
            currentTrack = track
        }
    }
}
