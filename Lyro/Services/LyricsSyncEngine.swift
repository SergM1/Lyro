import Foundation
import os

final class LyricsSyncEngine {
    private let logger = Logger(subsystem: "smlsv.Lyro", category: "LyricsSyncEngine")

    enum Timing {
        case none
        /// Guessed by `LyricsPacing`.
        case estimated
        case synced
    }

    private(set) var currentLineIndex: Int = 0
    private(set) var lines: [LyricLine] = []
    private(set) var timing: Timing = .none
    /// When each line starts. Empty without timing.
    private var timestamps: [TimeInterval] = []

    func loadLyrics(_ result: LyricsResult?) {
        currentLineIndex = 0
        lines = result?.lines ?? []
        timing = result?.isSynced == true ? .synced : .none
        timestamps = timing == .synced ? lines.map(\.timestamp) : []
    }

    func loadDemo(_ demo: [LyricLine]) {
        currentLineIndex = 0
        lines = demo
        timing = .synced
        timestamps = demo.map(\.timestamp)
    }

    /// For lyrics without timings: follow guessed ones, or none.
    func setEstimatedTimestamps(_ estimated: [TimeInterval]?) {
        guard timing != .synced else { return }
        timing = estimated == nil ? .none : .estimated
        timestamps = estimated ?? []
    }

    /// Updates currentLineIndex based on playback position. Returns true if it changed.
    @discardableResult
    func update(position: TimeInterval) -> Bool {
        guard !timestamps.isEmpty else { return false }

        // Binary search for the last line where timestamp <= position
        var low = 0
        var high = timestamps.count - 1
        var result = 0

        while low <= high {
            let mid = (low + high) / 2
            if timestamps[mid] <= position {
                result = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }

        if result != currentLineIndex {
            currentLineIndex = result
            return true
        }
        return false
    }

    /// Returns the delay (in seconds from now) until the next line change,
    /// given the current playback position and the wall-clock time it was sampled.
    func timeUntilNextLine(position: TimeInterval, sampledAt: Date) -> TimeInterval? {
        guard !timestamps.isEmpty else { return nil }
        let nextIndex = currentLineIndex + 1
        guard nextIndex < timestamps.count else { return nil }

        let nextTimestamp = timestamps[nextIndex]
        let elapsed = Date().timeIntervalSince(sampledAt)
        let currentPosition = position + elapsed
        let delay = nextTimestamp - currentPosition

        return delay > 0 ? delay : 0
    }
}
