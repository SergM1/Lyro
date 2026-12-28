import AppKit

/// What the welcome window shows: picking a music app, permissions, then trying out the real lyrics.
/// Each lesson ticks itself off once the user has done it.
@Observable
final class OnboardingGuide {
    enum Page: Equatable {
        case player
        case permissions(MusicPlayer)
        case lessons(MusicPlayer)
    }

    /// Reading the music app. The only permission Lyro can't do without.
    enum PlayerAccess {
        case notAsked
        /// Waiting for the app to open, or for the answer to macOS's question.
        case asking
        case refused
        case allowed
    }

    enum Lesson: CaseIterable {
        case rest, point, move, scroll, hide
    }

    private(set) var page: Page = .player
    private(set) var playerAccess: PlayerAccess = .notAsked
    private(set) var passesClicksOn = false
    private(set) var seesColors = false
    private(set) var learned: Set<Lesson> = []
    /// The lyrics are hidden, so the last lesson is halfway.
    private(set) var areLyricsHidden = false

    /// The permissions page is done. Says whether Lyro may look at the colors behind the lyrics.
    @ObservationIgnored var onPermissionsDone: ((_ seesColors: Bool) -> Void)?

    @ObservationIgnored private var attempt: Task<Void, Never>?
    @ObservationIgnored private var hasAskedForColors = false
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let askPlayer: (MusicPlayer, _ prompt: Bool) async -> Bool

    init(
        defaults: UserDefaults = .standard,
        askPlayer: @escaping (MusicPlayer, _ prompt: Bool) async -> Bool = OnboardingGuide.hasPermission
    ) {
        self.defaults = defaults
        self.askPlayer = askPlayer
        // macOS restarts Lyro after Screen Recording is turned on. Go on where the user was.
        if let saved = defaults.string(forKey: SettingsKey.onboardingPlayer),
           let player = MusicPlayer.allCases.first(where: { $0.bundleIdentifier == saved }) {
            choose(player)
        }
    }

    /// The first lesson not done yet, or nil when all are.
    var lesson: Lesson? { Lesson.allCases.first { !learned.contains($0) } }

    // MARK: - Music app and permissions

    func choose(_ player: MusicPlayer) {
        defaults.set(player.bundleIdentifier, forKey: SettingsKey.onboardingPlayer)
        page = .permissions(player)
        playerAccess = .notAsked
        refreshPermissions()
        // Maybe allowed before
        attempt = Task { [weak self, askPlayer] in
            guard await askPlayer(player, false), !Task.isCancelled else { return }
            self?.playerAccess = .allowed
        }
    }

    func chooseAgain() {
        attempt?.cancel()
        defaults.removeObject(forKey: SettingsKey.onboardingPlayer)
        page = .player
    }

    func askForPlayer() {
        guard case .permissions(let player) = page else { return }
        attempt?.cancel()
        playerAccess = .asking
        attempt = Task { [weak self, askPlayer] in
            await player.openIfNeeded()
            var isAllowed = await askPlayer(player, true)
            // After a refusal macOS doesn't ask again, so wait for the switch in System Settings
            while !isAllowed {
                guard !Task.isCancelled, self != nil else { return }
                self?.playerAccess = .refused
                try? await Task.sleep(for: .seconds(1))
                isAllowed = await askPlayer(player, false)
            }
            guard !Task.isCancelled else { return }
            self?.playerAccess = .allowed
        }
    }

    func askForColors() {
        // macOS asks only once. After that, the switch is in System Settings.
        if hasAskedForColors {
            ScreenRecordingPermission.openSystemSettings()
        } else {
            hasAskedForColors = true
            ScreenRecordingPermission.request()
        }
    }

    /// macOS doesn't say when these change, so the permissions page asks every second.
    func refreshPermissions() {
        passesClicksOn = ClickForwarder.isAllowed
        seesColors = ScreenRecordingPermission.isAllowed
    }

    func startLessons() {
        guard case .permissions(let player) = page, playerAccess == .allowed else { return }
        page = .lessons(player)
        onPermissionsDone?(seesColors)
    }

    func finish() {
        attempt?.cancel()
        defaults.removeObject(forKey: SettingsKey.onboardingPlayer)
    }

    /// macOS's question blocks until it is answered, so it's asked off the main thread.
    private static func hasPermission(_ player: MusicPlayer, prompt: Bool) async -> Bool {
        await Task.detached(priority: .userInitiated) {
            player.hasAutomationPermission(prompt: prompt)
        }.value
    }

    // MARK: - Lessons

    func learn(_ lesson: Lesson) {
        guard case .lessons = page else { return }
        learned.insert(lesson)
    }

    func lyricsChanged(hidden: Bool) {
        // Hiding them and bringing them back is one lesson
        if areLyricsHidden, !hidden { learn(.hide) }
        areLyricsHidden = hidden
    }
}
