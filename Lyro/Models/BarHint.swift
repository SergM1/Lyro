import Foundation

/// What a button on the bar does, shown while the pointer is on it.
struct BarHint: Equatable {
    let title: String
    let detail: String

    static let goBack = BarHint(title: "Go back", detail: "To where the song was")
    static let wrongLyrics = BarHint(title: "Wrong lyrics?", detail: "Shows the next best match")
    static let settings = BarHint(title: "Quick settings", detail: "Lines, color and brightness")

    static func autoScroll(isOn: Bool) -> BarHint {
        isOn
            ? BarHint(title: "Auto-scroll is on", detail: "Click to stop the lyrics")
            : BarHint(title: "Auto-scroll", detail: "This song has no timings, so the pace is a guess")
    }

    static func hide(shortcut: KeyShortcut?) -> BarHint {
        BarHint(
            title: "Hide lyrics",
            detail: shortcut.map { "\($0.keys.joined()) brings them back" } ?? "The menu bar brings them back"
        )
    }

    /// The user can turn hints off in Settings.
    static var areOn: Bool {
        UserDefaults.standard.object(forKey: SettingsKey.showsButtonHints) as? Bool ?? true
    }
}
