import Foundation

/// How many lines show and how bright each one is.
struct LyricsStyle: Equatable {
    enum Emphasis {
        /// Only the line being sung.
        case line
        /// The lines around it, because its place is a guess.
        case around
        /// All the same, because nothing says where the song is.
        case even
    }

    var emphasis = Emphasis.line
    var lineCount = 5
    var currentBrightness = 1.0
    var fadedBrightness = 0.4

    /// Lines shown above the current one: 0 for 1-2 lines, 1 for 3-4, 2 for 5-6, etc.
    var linesBefore: Int { (lineCount - 1) / 2 }
    var linesAfter: Int { lineCount - 1 - linesBefore }

    static var saved: LyricsStyle {
        let defaults = UserDefaults.standard
        var style = LyricsStyle()
        if defaults.object(forKey: SettingsKey.visibleLineCount) != nil {
            style.lineCount = max(1, min(10, defaults.integer(forKey: SettingsKey.visibleLineCount)))
        }
        if defaults.object(forKey: SettingsKey.currentLineBrightness) != nil {
            style.currentBrightness = defaults.double(forKey: SettingsKey.currentLineBrightness)
        }
        if defaults.object(forKey: SettingsKey.fadedLineBrightness) != nil {
            style.fadedBrightness = defaults.double(forKey: SettingsKey.fadedLineBrightness)
        }
        return style
    }

    /// `offset` from the current line, in lines. Can be fractional, so brightness changes smoothly.
    func opacity(distance offset: Double, lift: Double) -> Double {
        let faded = fadedBrightness + max(0, 0.75 - fadedBrightness) * lift
        let distance = abs(offset)
        let brightness: Double
        switch emphasis {
        case .line:
            let near = faded + (currentBrightness - faded) * 0.33
            brightness = distance < 1
                ? currentBrightness + (near - currentBrightness) * distance
                : near + (faded - near) * (min(distance, 2) - 1)
        case .around:
            let bright = currentBrightness * 0.9
            brightness = bright + (faded - bright) * max(0, min(1, distance - 1.5))
        case .even:
            brightness = currentBrightness * 0.75
        }

        // Lines past the visible count fade out over one line's travel
        let outside = max(0, -Double(linesBefore) - offset, offset - Double(linesAfter))
        return brightness * max(0, 1 - outside)
    }
}
