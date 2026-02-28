import Foundation
import os

@Observable
final class LyricsService {
    private let logger = Logger(subsystem: "smlsv.Lyro", category: "LyricsService")

    var currentResult: LyricsResult?
    var isFetching: Bool = false

    private var cachedTrackKey: String?

    func fetchLyrics(for track: Track) async {
        let key = "\(track.name)|\(track.artist)"
        if key == cachedTrackKey { return }

        isFetching = true
        defer { isFetching = false }

        logger.info("Fetching lyrics for: \(track.name) - \(track.artist)")

        // Build search queries in priority order
        let queries = buildSearchQueries(track: track)

        for query in queries {
            if let result = await searchLRCLIB(query: query, track: track) {
                currentResult = result
                cachedTrackKey = key
                logger.info("Got \(result.lines.count) lines, synced=\(result.isSynced) via query: \(query.description)")
                return
            }
        }

        logger.info("No lyrics found for: \(track.name) - \(track.artist)")
        currentResult = nil
        cachedTrackKey = key
    }

    func clearCache() {
        cachedTrackKey = nil
        currentResult = nil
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
        let cleaned = cleanTrackName(track.name)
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

    /// Remove parenthesized/bracketed suffixes like "(feat. X)", "[Deluxe]", "(Remix)", "- Live", etc.
    private func cleanTrackName(_ name: String) -> String {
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

    // MARK: - LRCLIB API

    private func searchLRCLIB(query: SearchQuery, track: Track) async -> LyricsResult? {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        var items = [URLQueryItem(name: "track_name", value: query.trackName)]
        if let artist = query.artistName {
            items.append(URLQueryItem(name: "artist_name", value: artist))
        }
        if let album = query.albumName {
            items.append(URLQueryItem(name: "album_name", value: album))
        }
        components.queryItems = items

        guard let url = components.url else { return nil }

        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 10
            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                return nil
            }

            let results = try JSONDecoder().decode([LRCLIBResult].self, from: data)
            guard !results.isEmpty else { return nil }

            // Strictly prefer synced lyrics: check ALL results for non-empty syncedLyrics
            for entry in results {
                if let lrc = entry.syncedLyrics, !lrc.isEmpty {
                    let lines = LRCParser.parse(lrc)
                    if !lines.isEmpty {
                        return LyricsResult(
                            lines: lines,
                            isSynced: true,
                            trackName: track.name,
                            artistName: track.artist
                        )
                    }
                }
            }

            // Fall back to plain lyrics only if no synced lyrics found
            for entry in results {
                if let plainText = entry.plainLyrics, !plainText.isEmpty {
                    let lines = plainText
                        .components(separatedBy: .newlines)
                        .map { LyricLine(timestamp: 0, text: $0) }
                    return LyricsResult(
                        lines: lines,
                        isSynced: false,
                        trackName: track.name,
                        artistName: track.artist
                    )
                }
            }

            return nil
        } catch {
            logger.error("LRCLIB fetch failed: \(error)")
            return nil
        }
    }
}

private struct LRCLIBResult: Decodable {
    let syncedLyrics: String?
    let plainLyrics: String?
}
