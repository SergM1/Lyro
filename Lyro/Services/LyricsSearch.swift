import Foundation

/// The search for one song's lyrics: what is left to ask LRCLIB, what came back,
/// and which results the user said are wrong.
struct LyricsSearch {
    let track: Track
    private(set) var rejected: Set<Int>
    private var queries: [LRCLIBQuery]
    private var foundByArtist: [LRCLIBResult] = []
    private var foundByTitle: [LRCLIBResult] = []

    init(track: Track, rejected: Set<Int>) {
        self.track = track
        self.rejected = rejected

        queries = [
            LRCLIBQuery(trackName: track.name, artistName: track.artist, albumName: track.album),
            LRCLIBQuery(trackName: track.name, artistName: track.artist),
        ]
        // Without "(feat. X)", "[Deluxe]" and the like
        let cleaned = LyricsMatcher.cleanTrackName(track.name)
        if cleaned != track.name {
            queries.append(LRCLIBQuery(trackName: cleaned, artistName: track.artist))
        }
        queries.append(LRCLIBQuery(trackName: track.name))
    }

    /// The next question for LRCLIB, or nil when searching further can't find anything better.
    var nextQuery: LRCLIBQuery? {
        if let best, LyricsMatcher.isIdeal(best, for: track) { return nil }
        return queries.first
    }

    mutating func add(_ entries: [LRCLIBResult]) {
        guard !queries.isEmpty else { return }
        if queries.removeFirst().artistName == nil {
            foundByTitle += entries
        } else {
            foundByArtist += entries
        }
    }

    /// The best lyrics the user hasn't rejected.
    var best: LRCLIBResult? {
        // LRCLIB often has the same lyrics several times, so copies of rejected ones are out too
        let wrong = (foundByArtist + foundByTitle).filter(isRejected)
        func isAcceptable(_ entry: LRCLIBResult) -> Bool {
            !isRejected(entry) && !wrong.contains { LyricsMatcher.hasSameWords($0, entry) }
        }

        let byArtist = foundByArtist.filter(isAcceptable)
        let hasLyricsByArtist = LyricsMatcher.best(of: byArtist, for: track) != nil
        let byTitle = foundByTitle.filter {
            isAcceptable($0) && LyricsMatcher.isTrustworthy(
                $0, for: track, titleOnly: true, hasLyricsByArtist: hasLyricsByArtist
            )
        }
        return LyricsMatcher.best(of: byArtist + byTitle, for: track)
    }

    mutating func reject(_ entry: LRCLIBResult) {
        let copies = (foundByArtist + foundByTitle).filter { LyricsMatcher.hasSameWords($0, entry) }
        rejected.formUnion((copies + [entry]).compactMap(\.id))
    }

    mutating func setRejected(_ ids: Set<Int>) {
        rejected = ids
    }

    private func isRejected(_ entry: LRCLIBResult) -> Bool {
        entry.id.map(rejected.contains) ?? false
    }
}
