//
//  LyroTests.swift
//  LyroTests
//
//

import AppKit
import CoreGraphics
import CryptoKit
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

    private func lyrics(
        _ duration: TimeInterval?, title: String = "Closer", artist: String = "The Chainsmokers", synced: Bool = true
    ) -> LRCLIBResult {
        LRCLIBResult(
            trackName: title,
            artistName: artist,
            duration: duration,
            syncedLyrics: synced ? "[00:01.00] Line" : nil,
            plainLyrics: "Line"
        )
    }

    /// Two artists, same title, same length. Only the wrong one has synced lyrics.
    @Test func anotherArtistsSyncedLyricsDoNotReplaceTheRightArtists() {
        let track = Track(name: "Паутина", artist: "Armich", album: "Смесь", duration: 173.2)
        let other = lyrics(173, title: "Паутина", artist: "Gudium")
        #expect(!LyricsMatcher.isTrustworthy(other, for: track, titleOnly: true, hasLyricsByArtist: true))

        let sameInCyrillic = lyrics(173, title: "Паутина", artist: "Армич")
        #expect(LyricsMatcher.isTrustworthy(sameInCyrillic, for: track, titleOnly: true, hasLyricsByArtist: true))
    }

    @Test func artistNamesWrittenDifferently() {
        #expect(LyricsMatcher.isSameArtist("Zemfira", "Земфира"))
        #expect(LyricsMatcher.isSameArtist("Chainsmokers", "The Chainsmokers feat. Halsey"))
        #expect(!LyricsMatcher.isSameArtist("The Beatles", "The Chainsmokers"))
        #expect(!LyricsMatcher.isSameArtist("", "The Chainsmokers"))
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

struct LyricsMotionTests {

    private func motion(line: Int = 5) -> LyricsMotion {
        var motion = LyricsMotion()
        motion.reset(lineCount: 20, line: line)
        return motion
    }

    private func run(_ motion: inout LyricsMotion, seconds: Double) {
        for _ in 0..<Int(seconds * 120) { motion.advance(by: 1.0 / 120) }
    }

    @Test func glidesToNextLineWithoutOvershooting() {
        var motion = motion()
        motion.follow(line: 6)
        #expect(motion.position == 5)

        var last = motion.position
        for _ in 0..<240 {
            motion.advance(by: 1.0 / 120)
            #expect(motion.position >= last && motion.position <= 6)
            last = motion.position
        }
        #expect(motion.position == 6)
        #expect(motion.isAtRest)
    }

    @Test func trackpadMovesLinesExactlyWithTheFingers() {
        var motion = motion()
        motion.scroll(byLines: 1.25, direct: true)
        #expect(motion.position == 6.25)
        motion.advance(by: 1.0 / 120)
        #expect(motion.position == 6.25)
    }

    @Test func mouseWheelGlides() {
        var motion = motion()
        motion.scroll(byLines: 1, direct: false)
        #expect(motion.position == 5)
        run(&motion, seconds: 1)
        #expect(motion.position == 6)
    }

    @Test func songDoesNotPullLinesAwayWhileScrolling() {
        var motion = motion()
        motion.scroll(byLines: 3, direct: true)
        motion.follow(line: 6)
        run(&motion, seconds: 1)
        #expect(motion.position == 8)
    }

    @Test func settlesOnNearestLine() {
        var motion = motion()
        motion.scroll(byLines: 2.6, direct: true)
        #expect(motion.endScrolling() == 8)
        run(&motion, seconds: 2)
        #expect(motion.position == 8)
        #expect(motion.isAtRest)
    }

    @Test func staysWithinTheSong() {
        var motion = motion()
        motion.scroll(byLines: 500, direct: true)
        #expect(motion.position < 20)
        #expect(motion.endScrolling() == 19)
        motion.scroll(byLines: -500, direct: true)
        #expect(motion.position > -1)
        #expect(motion.endScrolling() == 0)
    }
}

struct LyricsStyleTests {

    @Test func brightnessAtRest() {
        let style = LyricsStyle(lineCount: 5, currentBrightness: 1, fadedBrightness: 0.4)
        func opacity(_ offset: Double) -> Double {
            style.opacity(distance: offset, lift: 0)
        }
        #expect(opacity(0) == 1)
        #expect(abs(opacity(1) - 0.598) < 0.0001)
        #expect(abs(opacity(-2) - 0.4) < 0.0001)
        #expect(opacity(3) == 0)
        #expect(opacity(-3) == 0)
    }

    @Test func withoutTimingsNoSingleLineStandsOut() {
        var style = LyricsStyle(lineCount: 5, currentBrightness: 1, fadedBrightness: 0.4)
        style.emphasis = .even
        #expect(style.opacity(distance: 0, lift: 0) == style.opacity(distance: 2, lift: 0))
        style.emphasis = .around
        #expect(style.opacity(distance: 0, lift: 0) == style.opacity(distance: -1, lift: 0))
        #expect(style.opacity(distance: 1, lift: 0) > style.opacity(distance: 2, lift: 0))
    }

    @Test func evenCountsShowMoreLinesBelow() {
        let style = LyricsStyle(lineCount: 4)
        #expect(style.linesBefore == 1)
        #expect(style.opacity(distance: -2, lift: 0) == 0)
        #expect(style.opacity(distance: 2, lift: 0) > 0)
    }
}

struct LandingFrameTests {
    private let area = NSRect(x: 0, y: 0, width: 1000, height: 800)

    private func landing(_ x: CGFloat, _ y: CGFloat) -> NSRect? {
        OverlayHostingView.landingFrame(
            for: NSRect(x: x, y: y, width: 400, height: 200), in: area, distance: 40, margin: 16
        )
    }

    @Test func staysPutAwayFromEdges() {
        #expect(landing(300, 300) == nil)
        #expect(landing(300, 60) == nil)
    }

    @Test func glidesToNearbyEdges() {
        #expect(landing(10, 300)?.origin == NSPoint(x: 16, y: 300))
        #expect(landing(580, 590)?.origin == NSPoint(x: 584, y: 584))
        #expect(landing(-200, -50)?.origin == NSPoint(x: 16, y: 16))
    }

    @Test func alreadyLanded() {
        #expect(landing(16, 300) == nil)
    }
}

struct KeyShortcutTests {

    @Test func standardShortcut() {
        #expect(KeyShortcut.standard.keys == ["⌃", "⌘", "L"])
    }

    @Test func clockText() {
        #expect(TimeInterval(84.9).clockText == "1:24")
        #expect(TimeInterval(5).clockText == "0:05")
        #expect(TimeInterval(-1).clockText == "0:00")
    }
}

struct LyricsColumnTests {
    @Test func wrappedLineKeepsVisibleLinesCentered() {
        // Three visible lines around line 2; line 3 wraps to double height
        let column = LyricsColumn(
            heights: [20, 20, 20, 40, 20], linesBefore: 1, linesAfter: 1, lineHeight: 20
        )
        #expect(column.tops == [0, 26, 52, 78, 124])
        #expect(column.middle(at: 1) == 36)
        #expect(column.middle(at: 2) == 72)
        #expect(column.middle(at: 1.5) == 54)
        // Before the first line: as if one more line of normal height sat above it
        #expect(column.middle(at: 0) == 10)
    }
}

@MainActor
struct WrongLyricsTests {
    private let track = Track(name: "Паутина", artist: "Armich", album: "Смесь", duration: 173)
    private let defaults: UserDefaults
    private let memory: SongMemory

    init() {
        defaults = UserDefaults(suiteName: "LyroTests-\(UUID().uuidString)")!
        memory = SongMemory(defaults: defaults)
    }

    private func entry(_ id: Int, artist: String = "Armich", words: String, synced: Bool = false) -> LRCLIBResult {
        LRCLIBResult(
            id: id, trackName: "Паутина", artistName: artist, duration: 173,
            syncedLyrics: synced ? "[00:01.00] \(words)" : nil, plainLyrics: words
        )
    }

    /// Stands in for LRCLIB. Counts how often it is asked.
    private final class Library {
        var byArtist: [LRCLIBResult] = []
        var byTitle: [LRCLIBResult] = []
        var isReachable = true
        var asked = 0

        func search(_ query: LRCLIBQuery) async -> [LRCLIBResult]? {
            asked += 1
            guard isReachable else { return nil }
            return query.artistName == nil ? byTitle : byArtist
        }
    }

    private func service(_ library: Library) -> LyricsService {
        LyricsService(memory: memory, ask: library.search)
    }

    @Test func rejectingShowsTheNextBestAndIsRemembered() async {
        let library = Library()
        library.byArtist = [entry(1, words: "Wrong", synced: true), entry(2, words: "Right")]
        let lyrics = service(library)

        await lyrics.fetchLyrics(for: track)
        #expect(lyrics.currentResult?.entry.id == 1)
        await lyrics.rejectCurrentLyrics()
        #expect(lyrics.currentResult?.entry.id == 2)
        #expect(!lyrics.hasRejectedEverything)

        // After a restart
        let later = service(library)
        await later.fetchLyrics(for: track)
        #expect(later.currentResult?.entry.id == 2)
    }

    @Test func copiesOfWrongLyricsAreSkipped() async {
        let library = Library()
        library.byArtist = [
            entry(1, words: "One line\nAnother line\nLast line", synced: false),
            entry(2, words: "One line!\nAnother line\nlast line"),
            entry(3, words: "Something else"),
        ]
        let lyrics = service(library)
        await lyrics.fetchLyrics(for: track)
        await lyrics.rejectCurrentLyrics()
        #expect(lyrics.currentResult?.entry.id == 3)
        #expect(memory.rejectedLyrics(for: track) == [1, 2])
    }

    @Test func undoBringsThemBack() async {
        let library = Library()
        library.byArtist = [entry(1, words: "Only one")]
        let lyrics = service(library)
        await lyrics.fetchLyrics(for: track)
        await lyrics.rejectCurrentLyrics()
        #expect(lyrics.currentResult == nil && lyrics.hasRejectedEverything)

        await lyrics.undoRejection()
        #expect(lyrics.currentResult?.entry.id == 1)
        #expect(memory.rejectedLyrics(for: track).isEmpty)
    }

    /// With all lyrics by the artist rejected, the same title by someone else gets a chance.
    @Test func searchesOnWithFewerFieldsAfterRejecting() async {
        let library = Library()
        library.byArtist = [entry(1, words: "Wrong", synced: true)]
        library.byTitle = [entry(2, artist: "Gudium", words: "Other", synced: true)]
        let lyrics = service(library)
        await lyrics.fetchLyrics(for: track)
        #expect(library.asked == 1)
        await lyrics.rejectCurrentLyrics()
        #expect(lyrics.currentResult?.entry.id == 2)
    }

    @Test func rejectedSongIsNotSearchedAgainOnEveryPoll() async {
        let library = Library()
        library.byArtist = [entry(1, words: "Only one")]
        let lyrics = service(library)
        await lyrics.fetchLyrics(for: track)
        await lyrics.rejectCurrentLyrics()
        let asked = library.asked
        await lyrics.fetchLyrics(for: track)
        #expect(library.asked == asked)
        #expect(lyrics.hasRejectedEverything)
    }

    @Test func missingLyricsAreNotMistakenForRejectedOnes() async {
        let library = Library()
        library.isReachable = false
        let lyrics = service(library)
        await lyrics.fetchLyrics(for: track)
        #expect(lyrics.searchFailed)
        #expect(!lyrics.hasRejectedEverything)
    }

    @Test func onlyEntriesThatClaimToBeTheSongCanBeReported() {
        #expect(LyricsMatcher.claimsToBe(track, entry(1, artist: "Армич", words: "")))
        #expect(!LyricsMatcher.claimsToBe(track, entry(1, artist: "Gudium", words: "")))
    }

    @Test func correctionsBelongToOneSetOfLyrics() {
        memory.setCorrections([.init(time: 40, line: 9)], for: track, lyricsID: 1)
        #expect(memory.corrections(for: track, lyricsID: 1) == [.init(time: 40, line: 9)])
        #expect(memory.corrections(for: track, lyricsID: 2).isEmpty)
    }

    /// Never talks to LRCLIB: checks the answer the way LRCLIB does.
    @Test func reportPuzzle() throws {
        let target = "00FF" + String(repeating: "F", count: 60)
        let nonce = try #require(LRCLIBClient.solve(prefix: "abc", target: target))
        let hash = SHA256.hash(data: Data("abc\(nonce)".utf8)).map { String(format: "%02X", $0) }.joined()
        #expect(hash <= target)
        #expect(LRCLIBClient.solve(prefix: "abc", target: "nonsense") == nil)
    }
}

struct LyricsPacingTests {
    private let lines = Array(repeating: "Ten letters", count: 20)

    @Test func linesFillTheSongInOrder() {
        let times = LyricsPacing.timestamps(for: lines, duration: 180)
        #expect(times.count == 20)
        #expect(times == times.sorted())
        #expect(times[0] > 0 && times[0] <= 15)
        #expect(times[19] < 180)
    }

    @Test func longerLinesTakeLonger() {
        let times = LyricsPacing.timestamps(for: ["Oh", "A much longer line of lyrics", "Oh"], duration: 60)
        #expect(times[2] - times[1] > times[1] - times[0])
    }

    @Test func correctedLineIsExactAndMovesTheRest() {
        let guess = LyricsPacing.timestamps(for: lines, duration: 180)
        let times = LyricsPacing.timestamps(for: lines, duration: 180, corrections: [.init(time: 100, line: 8)])
        #expect(times[8] == 100)
        #expect(times == times.sorted())
        #expect(times[12] > guess[12])
        #expect(times[4] > guess[4])
    }

    @Test func lateCorrectionStillMovesOn() {
        let times = LyricsPacing.timestamps(for: lines, duration: 180, corrections: [.init(time: 179, line: 2)])
        #expect(times[3] > times[2])
    }

    @Test func edges() {
        #expect(LyricsPacing.timestamps(for: [], duration: 180).isEmpty)
        #expect(LyricsPacing.timestamps(for: lines, duration: 0).allSatisfy { $0.isFinite })
        let first = LyricsPacing.timestamps(for: lines, duration: 180, corrections: [.init(time: 30, line: 0)])
        #expect(first[0] == 30)
        let last = LyricsPacing.timestamps(for: lines, duration: 180, corrections: [.init(time: 90, line: 19)])
        #expect(last[19] == 90 && last.allSatisfy { $0.isFinite })
    }

    @Test func newCorrectionReplacesContradictingOnes() {
        let old = [LyricsPacing.Correction(time: 40, line: 5), .init(time: 90, line: 12)]
        // Line 14 at 60s can't be true if line 12 comes at 90s
        #expect(LyricsPacing.adding(.init(time: 60, line: 14), to: old) == [old[0], .init(time: 60, line: 14)])
        // Right beside an old one
        #expect(LyricsPacing.adding(.init(time: 44, line: 6), to: old) == [.init(time: 44, line: 6), old[1]])
    }
}

@MainActor
struct OnboardingGuideTests {
    /// Answers macOS's permission question. Never opens or asks a real player.
    private final class Answers {
        var isAllowed = false
        var prompts = 0

        func ask(_ player: MusicPlayer, prompt: Bool) async -> Bool {
            if prompt { prompts += 1 }
            return isAllowed
        }
    }

    private let defaults = UserDefaults(suiteName: "LyroTests-\(UUID().uuidString)")!

    private func guide(_ answers: Answers) -> OnboardingGuide {
        OnboardingGuide(defaults: defaults, askPlayer: answers.ask)
    }

    /// With the permission given before, choosing the app is enough.
    private func guideAtLessons() async -> OnboardingGuide {
        let answers = Answers()
        answers.isAllowed = true
        let guide = guide(answers)
        guide.choose(.appleMusic)
        for _ in 0..<100 where guide.playerAccess != .allowed { try? await Task.sleep(for: .milliseconds(5)) }
        guide.startLessons()
        return guide
    }

    @Test func lessonsComeOneAtATime() async {
        let guide = await guideAtLessons()
        #expect(guide.lesson == .rest)
        guide.learn(.rest)
        #expect(guide.lesson == .point)
        guide.learn(.point)
        #expect(guide.lesson == .move)
        // Out of order counts too
        guide.learn(.scroll)
        guide.learn(.move)
        #expect(guide.lesson == .hide)
    }

    @Test func hidingCountsOnceTheLyricsAreBack() async {
        let guide = await guideAtLessons()
        guide.lyricsChanged(hidden: true)
        #expect(!guide.learned.contains(.hide))
        guide.lyricsChanged(hidden: false)
        #expect(guide.learned.contains(.hide))
    }

    @Test func nothingIsAskedUntilTheUserClicksAllow() async {
        let answers = Answers()
        let guide = guide(answers)
        guide.choose(.appleMusic)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(answers.prompts == 0)
        guide.startLessons()
        guide.learn(.rest)
        #expect(guide.page == .permissions(.appleMusic) && guide.learned.isEmpty)
    }

    /// macOS restarts Lyro after Screen Recording is turned on.
    @Test func continuesAfterARestart() {
        guide(Answers()).choose(.appleMusic)
        let later = guide(Answers())
        #expect(later.page == .permissions(.appleMusic))
        later.finish()
        #expect(guide(Answers()).page == .player)
    }
}

@MainActor
struct LyricsWrappingTests {
    private let size = CGSize(width: 400, height: 200)
    private let line = "But I was never any good at keeping to the time"

    /// Rows are chosen once, so a line must not need other rows while it gets bolder.
    @Test func rowsFitAtEveryWeight() {
        let rows = LyricsLayer.wrap(line, in: size, lineCount: 4).text.components(separatedBy: "\n")
        #expect(rows.count == 2)
        let fontSize = LyricsLayer.fontSize(in: size, lineCount: 4)
        let available = size.width - LyricsLayer.dynamicHPad(for: size.width) * 2
        for weight in stride(from: CGFloat(400), through: 590, by: 10) {
            let font = LyricsLayer.font(ofSize: fontSize, weight: weight)
            for row in rows {
                #expect((row as NSString).size(withAttributes: [.font: font]).width <= available + 1)
            }
        }
    }

    @Test func noSingleWordIsLeftOnTheLastRow() {
        let rows = LyricsLayer.wrap(line, in: size, lineCount: 4).text.components(separatedBy: "\n")
        #expect(rows.last == "the time")
        #expect(rows.joined(separator: " ") == line)
    }

    @Test func boldnessGrowsGradually() {
        let widths = stride(from: CGFloat(400), through: 590, by: 19).map {
            (line as NSString).size(withAttributes: [.font: LyricsLayer.font(ofSize: 18, weight: $0)]).width
        }
        #expect(zip(widths, widths.dropFirst()).allSatisfy { $0 < $1 })
    }
}
