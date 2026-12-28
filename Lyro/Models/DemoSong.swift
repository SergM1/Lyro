import Foundation

/// The song that plays in the welcome window. It has words but no sound.
enum DemoSong {
    private static let words = [
        "Every song you play",
        "Floats above your day",
        "Over all your windows",
        "Never in the way",
        "Line by line it follows",
        "Every word in time",
        "Scroll to where you want to be",
        "And it finds the line",
    ]
    private static let secondsPerLine = 2.6

    /// Long enough that nobody reaches the end.
    static let lines = (0..<400).map { index in
        LyricLine(timestamp: Double(index) * secondsPerLine, text: words[index % words.count])
    }
    /// The second time through, so there is something to scroll back to.
    static let start = Double(words.count) * secondsPerLine
}
