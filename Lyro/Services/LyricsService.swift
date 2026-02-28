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

        if let result = await fetchFromLRCLIB(track: track) {
            currentResult = result
            cachedTrackKey = key
            logger.info("Got \(result.lines.count) lines, synced=\(result.isSynced)")
            return
        }

        logger.info("No lyrics found for: \(track.name) - \(track.artist)")
        currentResult = nil
        cachedTrackKey = key
    }

    func clearCache() {
        cachedTrackKey = nil
        currentResult = nil
    }

    private func fetchFromLRCLIB(track: Track) async -> LyricsResult? {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = [
            URLQueryItem(name: "track_name", value: track.name),
            URLQueryItem(name: "artist_name", value: track.artist),
            URLQueryItem(name: "album_name", value: track.album),
        ]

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

            // Prefer results with synced lyrics
            if let synced = results.first(where: { $0.syncedLyrics != nil }),
               let lrc = synced.syncedLyrics {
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

            // Fall back to plain lyrics
            if let plain = results.first(where: { $0.plainLyrics != nil }),
               let plainText = plain.plainLyrics {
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
