import SwiftUI
import os

final class LyricsSyncEngine {
    private let logger = Logger(subsystem: "smlsv.Lyro", category: "LyricsSyncEngine")

    var currentLineIndex: Int = 0
    var lines: [LyricLine] = []
    var isSynced: Bool = false

    var visibleLines: [IndexedLine] {
        guard !lines.isEmpty else { return [] }
        let count = 5 // total visible lines
        let half = count / 2
        let start = max(0, currentLineIndex - half)
        let end = min(lines.count, start + count)
        let adjustedStart = max(0, end - count)

        return (adjustedStart..<end).map { i in
            IndexedLine(
                line: lines[i],
                offset: i - currentLineIndex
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

    func update(position: TimeInterval) {
        guard isSynced, !lines.isEmpty else { return }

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
        }
    }
}

struct IndexedLine: Identifiable {
    let line: LyricLine
    let offset: Int

    var id: UUID { line.id }

    var opacity: Double {
        switch abs(offset) {
        case 0: return 1.0
        case 1: return 0.6
        default: return 0.35
        }
    }

    var fontWeight: Font.Weight {
        offset == 0 ? .semibold : .regular
    }
}
