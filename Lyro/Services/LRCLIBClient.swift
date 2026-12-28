import CryptoKit
import Foundation
import os

struct LRCLIBQuery: Equatable {
    let trackName: String
    var artistName: String?
    var albumName: String?
}

/// Talks to lrclib.net: finds lyrics, and reports wrong ones.
enum LRCLIBClient {
    private static let logger = Logger(subsystem: "smlsv.Lyro", category: "LRCLIBClient")
    private static let api = URL(string: "https://lrclib.net/api")!

    /// LRCLIB asks apps to say who they are.
    private static func request(_ url: URL, method: String = "GET") -> URLRequest {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 10
        request.setValue("Lyro v\(version) (https://github.com/SergM1/Lyro)", forHTTPHeaderField: "User-Agent")
        return request
    }

    /// Returns nil when LRCLIB can't be reached.
    static func search(_ query: LRCLIBQuery) async -> [LRCLIBResult]? {
        var items = [URLQueryItem(name: "track_name", value: query.trackName)]
        if let artist = query.artistName {
            items.append(URLQueryItem(name: "artist_name", value: artist))
        }
        if let album = query.albumName {
            items.append(URLQueryItem(name: "album_name", value: album))
        }

        do {
            let url = api.appending(path: "search").appending(queryItems: items)
            let (data, response) = try await URLSession.shared.data(for: request(url))
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return try JSONDecoder().decode([LRCLIBResult].self, from: data)
        } catch {
            logger.error("Search failed: \(error)")
            return nil
        }
    }

    // MARK: - Reporting

    private struct Challenge: Decodable {
        let prefix: String
        let target: String
    }

    private struct Flag: Encodable {
        let trackId: Int
        let content: String
    }

    /// Tells LRCLIB that an entry's lyrics are wrong. Returns whether it was accepted.
    static func report(entryID: Int) async -> Bool {
        do {
            let (data, _) = try await URLSession.shared.data(
                for: request(api.appending(path: "request-challenge"), method: "POST")
            )
            let challenge = try JSONDecoder().decode(Challenge.self, from: data)

            // LRCLIB asks for a few seconds of computing per report, to keep spam out
            let nonce = await Task.detached(priority: .utility) {
                solve(prefix: challenge.prefix, target: challenge.target)
            }.value
            guard let nonce else { return false }

            var flag = request(api.appending(path: "flag"), method: "POST")
            flag.setValue("application/json", forHTTPHeaderField: "Content-Type")
            flag.setValue("\(challenge.prefix):\(nonce)", forHTTPHeaderField: "X-Publish-Token")
            flag.httpBody = try JSONEncoder().encode(
                Flag(trackId: entryID, content: "The lyrics don't match the song")
            )
            let (_, response) = try await URLSession.shared.data(for: flag)
            return (response as? HTTPURLResponse)?.statusCode == 201
        } catch {
            logger.error("Report failed: \(error)")
            return false
        }
    }

    /// Finds a number that, written after `prefix`, gives a SHA-256 hash no higher than `target` (hex).
    nonisolated static func solve(prefix: String, target: String, limit: Int = 1 << 32) -> Int? {
        let hex = Array(target)
        let goal = stride(from: 0, to: hex.count - 1, by: 2).compactMap { UInt8(String(hex[$0...($0 + 1)]), radix: 16) }
        guard goal.count == SHA256.byteCount else { return nil }

        var start = SHA256()
        start.update(data: Data(prefix.utf8))
        var digits = [UInt8](repeating: 0, count: 20)

        for nonce in 0..<limit {
            var rest = nonce
            var first = digits.count
            repeat {
                first -= 1
                digits[first] = UInt8(48 + rest % 10)
                rest /= 10
            } while rest > 0

            var hash = start
            digits.withUnsafeBytes { hash.update(bufferPointer: UnsafeRawBufferPointer(rebasing: $0[first...])) }
            let isLowEnough = hash.finalize().withUnsafeBytes { bytes in
                for (byte, limit) in zip(bytes, goal) where byte != limit { return byte < limit }
                return true
            }
            if isLowEnough { return nonce }
        }
        return nil
    }
}
