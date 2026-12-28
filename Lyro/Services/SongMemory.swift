import Foundation

/// What Lyro remembers about single songs on this Mac: which lyrics were wrong,
/// and how the user corrected the pace of lyrics without timings.
struct SongMemory {
    private let defaults: UserDefaults
    private static let rejectedKey = "rejectedLyrics"
    private static let correctionsKey = "paceCorrections"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    static func key(for track: Track) -> String { "\(track.name)|\(track.artist)" }

    /// LRCLIB ids the user said don't belong to this song.
    func rejectedLyrics(for track: Track) -> Set<Int> {
        let all = defaults.dictionary(forKey: Self.rejectedKey) as? [String: [Int]]
        return Set(all?[Self.key(for: track)] ?? [])
    }

    func setRejectedLyrics(_ ids: Set<Int>, for track: Track) {
        var all = defaults.dictionary(forKey: Self.rejectedKey) as? [String: [Int]] ?? [:]
        all[Self.key(for: track)] = ids.isEmpty ? nil : ids.sorted()
        defaults.set(all, forKey: Self.rejectedKey)
    }

    func corrections(for track: Track, lyricsID: Int) -> [LyricsPacing.Correction] {
        let all = defaults.dictionary(forKey: Self.correctionsKey) as? [String: [[Double]]]
        return (all?[correctionKey(track, lyricsID)] ?? []).compactMap {
            $0.count == 2 ? LyricsPacing.Correction(time: $0[0], line: Int($0[1])) : nil
        }
    }

    func setCorrections(_ corrections: [LyricsPacing.Correction], for track: Track, lyricsID: Int) {
        var all = defaults.dictionary(forKey: Self.correctionsKey) as? [String: [[Double]]] ?? [:]
        all[correctionKey(track, lyricsID)] = corrections.map { [$0.time, Double($0.line)] }
        defaults.set(all, forKey: Self.correctionsKey)
    }

    /// With the lyrics' id, since line numbers mean nothing in other lyrics.
    private func correctionKey(_ track: Track, _ lyricsID: Int) -> String {
        "\(Self.key(for: track))|\(lyricsID)"
    }
}
