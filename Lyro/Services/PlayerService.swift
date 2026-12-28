import Foundation
import AppKit
import os

@Observable
final class PlayerService {
    private let logger = Logger(subsystem: "smlsv.Lyro", category: "PlayerService")

    var currentTrack: Track?
    var playerPosition: TimeInterval = 0
    var isPlaying: Bool = false

    private(set) var lastPollTime: Date = .now
    private var pollTimer: DispatchSourceTimer?
    private let pollQueue = DispatchQueue(label: "smlsv.Lyro.PlayerPoll", qos: .utility)

    /// The player whose lyrics are showing. Only touched on `pollQueue`.
    private var followedPlayer: MusicPlayer?

    /// Moves asked for but not yet confirmed by the player. Until then, polls may carry the old position.
    private var pendingSeeks = 0

    /// Called on the main queue after each successful poll.
    var onPollUpdate: (() -> Void)?

    var interpolatedPosition: TimeInterval {
        guard isPlaying else { return playerPosition }
        return playerPosition + Date().timeIntervalSince(lastPollTime)
    }

    /// Pretends that a song plays from `position`, for the welcome window.
    func playDemo(from position: TimeInterval) {
        isPlaying = true
        playerPosition = position
        lastPollTime = Date()
    }

    func stopDemo() {
        isPlaying = false
        playerPosition = 0
    }

    func startPolling() {
        guard pollTimer == nil else { return }
        logger.info("Starting player polling")
        // Off the main thread: the first read of a player can block on macOS's permission prompt
        pollQueue.async { [weak self] in
            self?.poll()
        }
        schedulePoll()
    }

    func stopPolling() {
        pollTimer?.cancel()
        pollTimer = nil
    }

    /// Moves the song. The position here changes at once, and the player follows.
    func seek(to position: TimeInterval) {
        playerPosition = position
        lastPollTime = Date()
        pendingSeeks += 1
        pollQueue.async { [weak self] in
            self?.followedPlayer?.setPosition(position)
            DispatchQueue.main.async {
                self?.pendingSeeks -= 1
            }
        }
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

    /// Picks the player to show: the followed one while it plays, else any that is playing,
    /// else a paused one (the followed one first).
    nonisolated static func selectSnapshot(
        following followed: MusicPlayer?,
        read: (MusicPlayer) -> PlayerSnapshot?
    ) -> PlayerSnapshot? {
        let others = MusicPlayer.allCases.filter { $0 != followed }
        var paused: PlayerSnapshot?

        for player in [followed].compactMap({ $0 }) + others {
            guard let snapshot = read(player) else { continue }
            if snapshot.isPlaying { return snapshot }
            paused = paused ?? snapshot
        }
        return paused
    }

    private func poll() {
        let snapshot = Self.selectSnapshot(following: followedPlayer) { $0.readSnapshot() }

        if let snapshot, snapshot.player != followedPlayer {
            logger.info("Following \(snapshot.player.displayName, privacy: .public)")
            followedPlayer = snapshot.player
        }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }

            guard let snapshot else {
                self.isPlaying = false
                self.currentTrack = nil
                self.onPollUpdate?()
                return
            }

            let wasPlaying = self.isPlaying
            self.isPlaying = snapshot.isPlaying
            if self.pendingSeeks == 0 {
                self.playerPosition = snapshot.position
                self.lastPollTime = Date()
            }

            if !snapshot.track.isSameTrack(as: self.currentTrack) {
                self.logger.info("Track changed: \(snapshot.track.name) by \(snapshot.track.artist)")
                self.currentTrack = snapshot.track
            }

            self.onPollUpdate?()

            // Reschedule if play state changed (to switch between 1s and 5s)
            if wasPlaying != snapshot.isPlaying {
                self.schedulePoll()
            }
        }
    }
}
