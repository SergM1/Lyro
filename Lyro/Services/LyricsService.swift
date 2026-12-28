import Foundation
import os

@Observable
final class LyricsService {
    private let logger = Logger(subsystem: "smlsv.Lyro", category: "LyricsService")

    private(set) var currentResult: LyricsResult?
    private(set) var isFetching: Bool = false
    /// LRCLIB couldn't be reached during the last search, so there may be more lyrics than were found.
    private(set) var searchFailed = false

    private let memory: SongMemory
    private let ask: (LRCLIBQuery) async -> [LRCLIBResult]?

    private var search: LyricsSearch?
    private var cachedTrackKey: String?
    /// The track asked for last. A slower search for an earlier track must not replace its lyrics.
    private var requestedTrackKey: String?
    /// What was rejected before the last rejection, for undoing it.
    private var rejectedBefore: Set<Int>?

    init(
        memory: SongMemory = SongMemory(),
        ask: @escaping (LRCLIBQuery) async -> [LRCLIBResult]? = LRCLIBClient.search
    ) {
        self.memory = memory
        self.ask = ask
    }

    func fetchLyrics(for track: Track) async {
        let key = SongMemory.key(for: track)
        requestedTrackKey = key
        if key == cachedTrackKey {
            isFetching = false
            return
        }

        logger.info("Fetching lyrics for: \(track.name) - \(track.artist)")
        rejectedBefore = nil
        await run(LyricsSearch(track: track, rejected: memory.rejectedLyrics(for: track)))
    }

    /// Asks LRCLIB until there are lyrics that can't be beaten, else uses the best of all results.
    private func run(_ newSearch: LyricsSearch) async {
        var search = newSearch
        let key = SongMemory.key(for: search.track)
        isFetching = true
        searchFailed = false

        while let query = search.nextQuery {
            let entries = await ask(query)
            guard requestedTrackKey == key else { return }
            if entries == nil { searchFailed = true }
            search.add(entries ?? [])
        }

        self.search = search
        currentResult = search.best.map { makeResult(from: $0, track: search.track) }
        cachedTrackKey = key
        isFetching = false

        if let currentResult {
            logger.info("Got \(currentResult.lines.count) lines, synced=\(currentResult.isSynced)")
        } else {
            logger.info("No lyrics found for: \(search.track.name) - \(search.track.artist)")
        }
    }

    private func makeResult(from entry: LRCLIBResult, track: Track) -> LyricsResult {
        let isSynced = LyricsMatcher.isSynced(entry)
        let lines = isSynced
            ? LRCParser.parse(entry.syncedLyrics ?? "")
            : (entry.plainLyrics ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .components(separatedBy: .newlines)
                .map { LyricLine(timestamp: 0, text: $0) }
        return LyricsResult(
            lines: lines,
            isSynced: isSynced,
            trackName: track.name,
            artistName: track.artist,
            entry: entry
        )
    }

    func clearCache() {
        cachedTrackKey = nil
        requestedTrackKey = nil
        search = nil
        rejectedBefore = nil
        currentResult = nil
        isFetching = false
    }

    // MARK: - Wrong lyrics

    /// The user said every lyrics Lyro found for this song is wrong.
    var hasRejectedEverything: Bool {
        !isFetching && currentResult == nil && !(search?.rejected.isEmpty ?? true)
    }

    /// Never shows the current lyrics for this song again, and looks for the next best.
    func rejectCurrentLyrics() async {
        guard !isFetching, var search, let entry = currentResult?.entry else { return }
        rejectedBefore = search.rejected
        search.reject(entry)
        memory.setRejectedLyrics(search.rejected, for: search.track)
        await run(search)
    }

    /// Brings back the lyrics that were rejected last.
    func undoRejection() async {
        guard let rejectedBefore else { return }
        self.rejectedBefore = nil
        await setRejected(rejectedBefore)
    }

    /// Starts over with this song, as if nothing had been rejected.
    func forgetRejections() async {
        await setRejected([])
    }

    private func setRejected(_ ids: Set<Int>) async {
        guard !isFetching, var search else { return }
        search.setRejected(ids)
        memory.setRejectedLyrics(ids, for: search.track)
        await run(search)
    }

    // MARK: - Pace of lyrics without timings

    /// Guessed times for the current lyrics, with the user's corrections.
    func estimatedTimestamps() -> [TimeInterval] {
        guard let currentResult, let search else { return [] }
        return LyricsPacing.timestamps(
            for: currentResult.lines.map(\.text),
            duration: search.track.duration,
            corrections: currentResult.entry.id.map { memory.corrections(for: search.track, lyricsID: $0) } ?? []
        )
    }

    /// The user hears `line` at `time`.
    func correctPace(line: Int, at time: TimeInterval) {
        guard let search, let id = currentResult?.entry.id else { return }
        let corrections = memory.corrections(for: search.track, lyricsID: id)
        memory.setCorrections(
            LyricsPacing.adding(.init(time: time, line: line), to: corrections),
            for: search.track, lyricsID: id
        )
    }
}
