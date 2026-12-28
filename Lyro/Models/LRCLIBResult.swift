import Foundation

struct LRCLIBResult: Decodable {
    let trackName: String?
    let duration: TimeInterval?
    let syncedLyrics: String?
    let plainLyrics: String?
}
