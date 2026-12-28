import Foundation

struct LyricsResult {
    let lines: [LyricLine]
    let isSynced: Bool
    let trackName: String
    let artistName: String
    /// The LRCLIB entry the lines come from.
    let entry: LRCLIBResult
}
