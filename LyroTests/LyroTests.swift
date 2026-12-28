//
//  LyroTests.swift
//  LyroTests
//
//

import Foundation
import Testing
@testable import Lyro

struct PlayerSelectionTests {

    private func select(
        following: MusicPlayer?,
        spotify: Bool?,
        appleMusic: Bool?
    ) -> MusicPlayer? {
        PlayerService.selectSnapshot(following: following) { player in
            let isPlaying = player == .spotify ? spotify : appleMusic
            return isPlaying.map {
                PlayerSnapshot(
                    player: player,
                    track: Track(name: "Song", artist: "Artist", album: "Album", duration: 200),
                    position: 10,
                    isPlaying: $0
                )
            }
        }?.player
    }

    @Test func nothingOpen() {
        #expect(select(following: nil, spotify: nil, appleMusic: nil) == nil)
        #expect(select(following: .spotify, spotify: nil, appleMusic: nil) == nil)
    }

    @Test func picksWhicheverIsPlaying() {
        #expect(select(following: nil, spotify: nil, appleMusic: true) == .appleMusic)
        #expect(select(following: nil, spotify: true, appleMusic: nil) == .spotify)
        #expect(select(following: .spotify, spotify: false, appleMusic: true) == .appleMusic)
        #expect(select(following: .appleMusic, spotify: true, appleMusic: false) == .spotify)
    }

    @Test func staysWithFollowedPlayerWhenBothPlay() {
        #expect(select(following: .spotify, spotify: true, appleMusic: true) == .spotify)
        #expect(select(following: .appleMusic, spotify: true, appleMusic: true) == .appleMusic)
    }

    @Test func staysWithFollowedPlayerWhenBothPaused() {
        #expect(select(following: .spotify, spotify: false, appleMusic: false) == .spotify)
        #expect(select(following: .appleMusic, spotify: false, appleMusic: false) == .appleMusic)
    }
}

struct PlayerOutputParsingTests {

    @Test func durationUnitsDifferPerPlayer() throws {
        let spotify = try #require(MusicPlayer.spotify.parse("Song|||Artist|||Album|||200000|||12|||playing"))
        let appleMusic = try #require(MusicPlayer.appleMusic.parse("Song|||Artist|||Album|||200|||12|||paused"))

        #expect(spotify.track == Track(name: "Song", artist: "Artist", album: "Album", duration: 200))
        #expect(appleMusic.track == spotify.track)
        #expect(spotify.position == 12)
        #expect(spotify.isPlaying)
        #expect(!appleMusic.isPlaying)
    }

    @Test func rejectsUnexpectedOutput() {
        #expect(MusicPlayer.appleMusic.parse("") == nil)
    }

    @Test func radioStreamWithoutDuration() throws {
        let snapshot = try #require(
            MusicPlayer.appleMusic.parse("Radio|||||||||missing value|||3|||playing")
        )
        #expect(snapshot.track.duration == 0)
        #expect(snapshot.isPlaying)
    }
}

@MainActor
struct LyricsMatcherTests {
    private let track = Track(name: "Closer", artist: "The Chainsmokers", album: "", duration: 245)

    private func lyrics(_ duration: TimeInterval?, title: String = "Closer", synced: Bool = true) -> LRCLIBResult {
        LRCLIBResult(
            trackName: title,
            duration: duration,
            syncedLyrics: synced ? "[00:01.00] Line" : nil,
            plainLyrics: "Line"
        )
    }

    @Test func prefersClosestLength() {
        let best = LyricsMatcher.best(of: [lyrics(300), lyrics(246), lyrics(nil)], for: track)
        #expect(best?.duration == 246)
    }

    @Test func prefersSyncedOverPlain() {
        let best = LyricsMatcher.best(of: [lyrics(245, synced: false), lyrics(300)], for: track)
        #expect(best?.duration == 300)
        #expect(LyricsMatcher.best(of: [lyrics(245, synced: false)], for: track) != nil)
        #expect(LyricsMatcher.best(of: [], for: track) == nil)
    }

    @Test func keepsSearchingUntilSyncedWithRightLength() {
        #expect(LyricsMatcher.isIdeal(lyrics(247), for: track))
        #expect(!LyricsMatcher.isIdeal(lyrics(263), for: track))
        #expect(!LyricsMatcher.isIdeal(lyrics(245, synced: false), for: track))
    }

    @Test func titleOnlyResultsNeedSameTitleAndLength() {
        func trusted(_ entry: LRCLIBResult) -> Bool {
            LyricsMatcher.isTrustworthy(entry, for: track, titleOnly: true)
        }
        #expect(trusted(lyrics(246, title: "CLOSER (Remastered)")))
        #expect(!trusted(lyrics(142, title: "Closer")))
        #expect(!trusted(lyrics(247, title: "Closer, Closer")))
        #expect(LyricsMatcher.isTrustworthy(lyrics(142, title: "Closer"), for: track, titleOnly: false))
    }

    @Test func unknownTrackLength() {
        let radio = Track(name: "Closer", artist: "The Chainsmokers", album: "", duration: 0)
        #expect(LyricsMatcher.isIdeal(lyrics(142), for: radio))
        #expect(!LyricsMatcher.isTrustworthy(lyrics(142), for: radio, titleOnly: true))
    }
}
