import Foundation

/// Decides which LRCLIB search results belong to the track, and which one to show.
enum LyricsMatcher {
    /// LRCLIB lengths for the same recording differ by a second or two between releases.
    private static let durationTolerance: TimeInterval = 3

    /// A title-only search also finds other artists' songs, so those results need the same title and length.
    /// Once there are lyrics by the right artist, they need the same artist too: another artist's song
    /// must not win just because its lyrics are synced.
    static func isTrustworthy(
        _ entry: LRCLIBResult, for track: Track, titleOnly: Bool, hasLyricsByArtist: Bool = false
    ) -> Bool {
        guard titleOnly else { return true }
        return track.duration > 0
            && hasRightLength(entry, for: track)
            && comparableTitle(entry.trackName ?? "") == comparableTitle(track.name)
            && (!hasLyricsByArtist || isSameArtist(entry.artistName ?? "", track.artist))
    }

    /// Synced lyrics first, then the closest length.
    static func best(of entries: [LRCLIBResult], for track: Track) -> LRCLIBResult? {
        let synced = entries.filter { isSynced($0) }
        let candidates = synced.isEmpty ? entries.filter { !($0.plainLyrics ?? "").isEmpty } : synced
        return candidates.min { lengthDifference($0, track) < lengthDifference($1, track) }
    }

    /// Right title and artist. If its words are wrong, LRCLIB itself is wrong, not Lyro's choice.
    static func claimsToBe(_ track: Track, _ entry: LRCLIBResult) -> Bool {
        comparableTitle(entry.trackName ?? "") == comparableTitle(track.name)
            && isSameArtist(entry.artistName ?? "", track.artist)
    }

    /// True when most lines of the shorter lyrics are also in the other, so typos and
    /// a missing verse don't matter.
    static func hasSameWords(_ a: LRCLIBResult, _ b: LRCLIBResult) -> Bool {
        let first = comparableLines(a), second = comparableLines(b)
        let shorter = min(first.count, second.count)
        guard shorter > 0 else { return false }
        return Double(first.intersection(second).count) >= Double(shorter) * 0.6
    }

    private static func comparableLines(_ entry: LRCLIBResult) -> Set<String> {
        let plain = entry.plainLyrics ?? ""
        let lines = plain.isEmpty
            ? LRCParser.parse(entry.syncedLyrics ?? "").map(\.text)
            : plain.components(separatedBy: .newlines)
        return Set(lines.map { $0.lowercased().filter { $0.isLetter || $0.isNumber } }).subtracting([""])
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

    /// True when the names share a word, so "A & B" matches "B feat. C" and "Армич" matches "Armich".
    static func isSameArtist(_ a: String, _ b: String) -> Bool {
        !artistWords(a).isDisjoint(with: artistWords(b))
    }

    private static func artistWords(_ name: String) -> Set<String> {
        let latin = name.applyingTransform(StringTransform("Russian-Latin/BGN; Any-Latin; Latin-ASCII"), reverse: false) ?? name
        let words = latin.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        return Set(words).subtracting(["the", "and", "feat", "ft", "dj", "mc"])
    }

    private static func comparableTitle(_ title: String) -> String {
        cleanTrackName(title).lowercased().filter { $0.isLetter || $0.isNumber }
    }
}
