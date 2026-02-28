import SwiftUI
import os

final class LyricsSyncEngine {
    private let logger = Logger(subsystem: "smlsv.Lyro", category: "LyricsSyncEngine")

    var currentLineIndex: Int = 0
    var lines: [LyricLine] = []
    var isSynced: Bool = false

    var visibleLines: [IndexedLine] {
        guard !lines.isEmpty else { return [] }

        let defaults = UserDefaults.standard
        let count = defaults.object(forKey: SettingsKey.visibleLineCount) != nil
            ? max(1, min(10, defaults.integer(forKey: SettingsKey.visibleLineCount)))
            : 5
        let currentBrightness = defaults.object(forKey: SettingsKey.currentLineBrightness) != nil
            ? defaults.double(forKey: SettingsKey.currentLineBrightness)
            : 1.0
        let fadedBrightness = defaults.object(forKey: SettingsKey.fadedLineBrightness) != nil
            ? defaults.double(forKey: SettingsKey.fadedLineBrightness)
            : 0.4

        return buildLines(count: count, currentBrightness: currentBrightness, fadedBrightness: fadedBrightness)
    }

    func previewLines(count: Int, currentBrightness: Double, fadedBrightness: Double) -> [IndexedLine] {
        guard !lines.isEmpty else { return [] }
        return buildLines(
            count: max(1, min(10, count)),
            currentBrightness: currentBrightness,
            fadedBrightness: fadedBrightness
        )
    }

    private func buildLines(count: Int, currentBrightness: Double, fadedBrightness: Double) -> [IndexedLine] {
        // For count=2: current + 1 after. For count=3: 1 before + current + 1 after.
        // linesBefore: 0 for count 1-2, 1 for count 3-4, 2 for count 5-6, etc.
        let linesBefore = (count - 1) / 2
        let start = max(0, currentLineIndex - linesBefore)
        let end = min(lines.count, start + count)
        let adjustedStart = max(0, end - count)

        return (adjustedStart..<end).map { i in
            let offset = i - currentLineIndex
            let opacity: Double = switch abs(offset) {
            case 0: currentBrightness
            case 1: fadedBrightness + (currentBrightness - fadedBrightness) * 0.33
            default: fadedBrightness
            }

            return IndexedLine(
                line: lines[i],
                offset: offset,
                opacity: opacity,
                fontWeight: offset == 0 ? .semibold : .regular
            )
        }
    }

    func loadLyrics(_ result: LyricsResult?) {
        guard let result else {
            lines = []
            currentLineIndex = 0
            isSynced = false
            return
        }
        lines = result.lines
        isSynced = result.isSynced
        currentLineIndex = 0
    }

    /// Updates currentLineIndex based on playback position. Returns true if it changed.
    @discardableResult
    func update(position: TimeInterval) -> Bool {
        guard isSynced, !lines.isEmpty else { return false }

        // Binary search for the last line where timestamp <= position
        var low = 0
        var high = lines.count - 1
        var result = 0

        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].timestamp <= position {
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
        guard isSynced, !lines.isEmpty else { return nil }
        let nextIndex = currentLineIndex + 1
        guard nextIndex < lines.count else { return nil }

        let nextTimestamp = lines[nextIndex].timestamp
        let elapsed = Date().timeIntervalSince(sampledAt)
        let currentPosition = position + elapsed
        let delay = nextTimestamp - currentPosition

        return delay > 0 ? delay : 0
    }
}

struct IndexedLine: Identifiable {
    let line: LyricLine
    let offset: Int
    let opacity: Double
    let fontWeight: Font.Weight

    var id: UUID { line.id }
}
