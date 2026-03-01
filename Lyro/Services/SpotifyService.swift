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

    private(set) var lastPollTime: Date = .now
    private var pollTimer: DispatchSourceTimer?
    private let pollQueue = DispatchQueue(label: "smlsv.Lyro.SpotifyPoll", qos: .utility)

    /// Called on the main queue after each successful poll.
    var onPollUpdate: (() -> Void)?

    var interpolatedPosition: TimeInterval {
        guard isPlaying else { return playerPosition }
        return playerPosition + Date().timeIntervalSince(lastPollTime)
    }

    func startPolling() {
        guard pollTimer == nil else { return }
        logger.info("Starting Spotify polling")
        poll()
        schedulePoll()
    }

    func stopPolling() {
        pollTimer?.cancel()
        pollTimer = nil
    }

    private func schedulePoll() {
        let timer = DispatchSource.makeTimerSource(queue: pollQueue)
        let interval: TimeInterval = isPlaying ? 1.0 : 5.0
        timer.schedule(deadline: .now() + interval, leeway: .milliseconds(100))
        timer.setEventHandler { [weak self] in
            self?.poll()
            DispatchQueue.main.async {
                self?.schedulePoll()
            }
        }
        pollTimer?.cancel()
        pollTimer = timer
        timer.resume()
    }

    private let numberFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter
    }()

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
            DispatchQueue.main.async { [weak self] in
                self?.isSpotifyRunning = false
                self?.isPlaying = false
                self?.currentTrack = nil
                self?.onPollUpdate?()
            }
            return
        }

        guard let output = result.stringValue else {
            DispatchQueue.main.async { [weak self] in
                self?.isSpotifyRunning = false
                self?.isPlaying = false
                self?.currentTrack = nil
                self?.onPollUpdate?()
            }
            return
        }

        if output == "NOT_RUNNING" {
            DispatchQueue.main.async { [weak self] in
                self?.isSpotifyRunning = false
                self?.isPlaying = false
                self?.currentTrack = nil
                self?.onPollUpdate?()
            }
            return
        }

        let parts = output.components(separatedBy: "|||")
        guard parts.count == 6 else { return }

        let name = parts[0]
        let artist = parts[1]
        let album = parts[2]
        
        // Use NumberFormatter for locale-aware parsing (e.g. handles comma vs dot)
        let durationMs = numberFormatter.number(from: parts[3])?.doubleValue ?? 0
        let position = numberFormatter.number(from: parts[4])?.doubleValue ?? 0
        let state = parts[5]
        let nowPlaying = state == "playing"

        let track = Track(
            name: name,
            artist: artist,
            album: album,
            duration: durationMs / 1000.0
        )

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let wasPlaying = self.isPlaying
            self.isSpotifyRunning = true
            self.isPlaying = nowPlaying
            self.playerPosition = position
            self.lastPollTime = Date()

            if !track.isSameTrack(as: self.currentTrack) {
                self.logger.info("Track changed: \(name) by \(artist)")
                self.currentTrack = track
            }

            self.onPollUpdate?()

            // Reschedule if play state changed (to switch between 1s and 5s)
            if wasPlaying != nowPlaying {
                self.schedulePoll()
            }
        }
    }
}
