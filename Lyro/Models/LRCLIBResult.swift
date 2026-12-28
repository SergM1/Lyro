import Foundation

struct LRCLIBResult: Decodable {
    var id: Int?
    let trackName: String?
    let artistName: String?
    let duration: TimeInterval?
    let syncedLyrics: String?
    let plainLyrics: String?
}
