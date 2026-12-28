import Foundation

nonisolated struct Track: Equatable {
    let name: String
    let artist: String
    let album: String
    let duration: TimeInterval

    func isSameTrack(as other: Track?) -> Bool {
        guard let other else { return false }
        return name == other.name && artist == other.artist
    }
}
