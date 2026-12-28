import Foundation

/// What a music player reported at a single poll.
nonisolated struct PlayerSnapshot: Equatable {
    let player: MusicPlayer
    let track: Track
    let position: TimeInterval
    let isPlaying: Bool
}
