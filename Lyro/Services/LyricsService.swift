import Foundation
import os

@Observable
final class LyricsService {
    private let logger = Logger(subsystem: "smlsv.Lyro", category: "LyricsService")

    var currentResult: LyricsResult?
    var isFetching: Bool = false

    private var cachedTrackKey: String?
    /// The track asked for last. A slower search for an earlier track must not replace its lyrics.
    private var requestedTrackKey: String?

    func fetchLyrics(for track: Track) async {
        let key = "\(track.name)|\(track.artist)"
        requestedTrackKey = key
        if key == cachedTrackKey {
            isFetching = false
            return
        }

        isFetching = true

        logger.info("Fetching lyrics for: \(track.name) - \(track.artist)")

        // Build search queries in priority order
        let queries = buildSearchQueries(track: track)

        // Keep searching until there are synced lyrics of the right length, else use the best of all results
        var found: [LRCLIBResult] = []
        for query in queries {
            let entries = await searchLRCLIB(query: query)
            guard requestedTrackKey == key else { return }
            logger.info("\(entries.count) results via query: \(query.description)")

            found += entries.filter {
                LyricsMatcher.isTrustworthy($0, for: track, titleOnly: query.artistName == nil)
            }
            if let best = LyricsMatcher.best(of: found, for: track), LyricsMatcher.isIdeal(best, for: track) {
                break
            }
        }

        currentResult = LyricsMatcher.best(of: found, for: track).map { makeResult(from: $0, track: track) }
        cachedTrackKey = key
        isFetching = false

        if let currentResult {
            logger.info("Got \(currentResult.lines.count) lines, synced=\(currentResult.isSynced)")
        } else {
            logger.info("No lyrics found for: \(track.name) - \(track.artist)")
        }
    }

    private func makeResult(from entry: LRCLIBResult, track: Track) -> LyricsResult {
        let isSynced = LyricsMatcher.isSynced(entry)
        let lines = isSynced
            ? LRCParser.parse(entry.syncedLyrics ?? "")
            : (entry.plainLyrics ?? "")
                .components(separatedBy: .newlines)
                .map { LyricLine(timestamp: 0, text: $0) }
        return LyricsResult(
            lines: lines,
            isSynced: isSynced,
            trackName: track.name,
            artistName: track.artist
        )
    }

    func clearCache() {
        cachedTrackKey = nil
        requestedTrackKey = nil
        currentResult = nil
        isFetching = false
    }

    // MARK: - Search queries

    private struct SearchQuery: CustomStringConvertible {
        let trackName: String
        let artistName: String?
        let albumName: String?

        var description: String {
            var parts = [trackName]
            if let a = artistName { parts.append("artist=\(a)") }
            if let al = albumName { parts.append("album=\(al)") }
            return parts.joined(separator: ", ")
        }
    }

    private func buildSearchQueries(track: Track) -> [SearchQuery] {
        var queries: [SearchQuery] = []

        // 1. Full: track + artist + album
        queries.append(SearchQuery(
            trackName: track.name,
            artistName: track.artist,
            albumName: track.album
        ))

        // 2. Without album: track + artist
        queries.append(SearchQuery(
            trackName: track.name,
            artistName: track.artist,
            albumName: nil
        ))

        // 3. Cleaned track name + artist (remove parenthesized/bracketed suffixes)
        let cleaned = LyricsMatcher.cleanTrackName(track.name)
        if cleaned != track.name {
            queries.append(SearchQuery(
                trackName: cleaned,
                artistName: track.artist,
                albumName: nil
            ))
        }

        // 4. Track name alone
        queries.append(SearchQuery(
            trackName: track.name,
            artistName: nil,
            albumName: nil
        ))

        return queries
    }

    // MARK: - LRCLIB API

    private func searchLRCLIB(query: SearchQuery) async -> [LRCLIBResult] {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        var items = [URLQueryItem(name: "track_name", value: query.trackName)]
        if let artist = query.artistName {
            items.append(URLQueryItem(name: "artist_name", value: artist))
        }
        if let album = query.albumName {
            items.append(URLQueryItem(name: "album_name", value: album))
        }
        components.queryItems = items

        guard let url = components.url else { return [] }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 10
            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                return []
            }

            return try JSONDecoder().decode([LRCLIBResult].self, from: data)
        } catch {
            logger.error("LRCLIB fetch failed: \(error)")
            return []
        }
    }
}
