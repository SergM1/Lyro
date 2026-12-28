import Foundation

/// Decides which LRCLIB search results belong to the track, and which one to show.
enum LyricsMatcher {
    /// LRCLIB lengths for the same recording differ by a second or two between releases.
    private static let durationTolerance: TimeInterval = 3

    /// A title-only search also finds other artists' songs, so those results need the same title and length.
    static func isTrustworthy(_ entry: LRCLIBResult, for track: Track, titleOnly: Bool) -> Bool {
        guard titleOnly else { return true }
        return track.duration > 0
            && hasRightLength(entry, for: track)
            && comparableTitle(entry.trackName ?? "") == comparableTitle(track.name)
    }

    /// Synced lyrics first, then the closest length.
    static func best(of entries: [LRCLIBResult], for track: Track) -> LRCLIBResult? {
        let synced = entries.filter { isSynced($0) }
        let candidates = synced.isEmpty ? entries.filter { !($0.plainLyrics ?? "").isEmpty } : synced
        return candidates.min { lengthDifference($0, track) < lengthDifference($1, track) }
    }

    /// True when searching further can't find anything better.
    static func isIdeal(_ entry: LRCLIBResult, for track: Track) -> Bool {
        isSynced(entry) && hasRightLength(entry, for: track)
    }

    static func isSynced(_ entry: LRCLIBResult) -> Bool {
        !LRCParser.parse(entry.syncedLyrics ?? "").isEmpty
    }

    /// Remove parenthesized/bracketed suffixes like "(feat. X)", "[Deluxe]", "(Remix)", "- Live", etc.
    static func cleanTrackName(_ name: String) -> String {
        var result = name
        // Remove (...) and [...] groups
        result = result.replacingOccurrences(
            of: #"\s*[\(\[][^\)\]]*[\)\]]"#,
            with: "",
            options: .regularExpression
        )
        // Remove trailing " - Something" suffixes
        result = result.replacingOccurrences(
            of: #"\s+-\s+.*$"#,
            with: "",
            options: .regularExpression
        )
        result = result.trimmingCharacters(in: .whitespaces)
        return result.isEmpty ? name : result
    }

    private static func hasRightLength(_ entry: LRCLIBResult, for track: Track) -> Bool {
        lengthDifference(entry, track) <= durationTolerance
    }

    /// Zero when the player doesn't know the track's length, so nothing is ruled out.
    private static func lengthDifference(_ entry: LRCLIBResult, _ track: Track) -> TimeInterval {
        guard track.duration > 0 else { return 0 }
        guard let duration = entry.duration else { return .infinity }
        return abs(duration - track.duration)
    }

    private static func comparableTitle(_ title: String) -> String {
        cleanTrackName(title).lowercased().filter { $0.isLetter || $0.isNumber }
    }
}
