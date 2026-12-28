import Foundation

/// Where the column of lyrics sits, measured in lines: 3.5 is halfway between lines 3 and 4.
/// Follows the song on its own, or the user's fingers while they scroll.
nonisolated struct LyricsMotion {
    private(set) var position: Double = 0
    private(set) var isScrolling = false
    /// 0 normally, 1 while scrolling. Brightens the other lines so they can be read.
    private(set) var lift: Double = 0

    private var target: Double = 0
    private var velocity: Double = 0
    private var lineCount = 0

    /// Higher is snappier. At 14, a line change takes about 0.35s.
    private static let stiffness: Double = 14
    private static let liftSpeed: Double = 9
    /// How far past the first and last line you can pull, in lines.
    private static let overscroll: Double = 0.6

    var isAtRest: Bool {
        !isScrolling && position == target && lift == 0
    }

    /// The line the song would move to if scrolling stopped now.
    var nearestLine: Int {
        max(0, min(lineCount - 1, Int(target.rounded())))
    }

    /// New lyrics: go straight to a line without animating.
    mutating func reset(lineCount: Int, line: Int) {
        self = LyricsMotion()
        self.lineCount = lineCount
        position = Double(line)
        target = position
    }

    /// Glides to the line being sung. Ignored while the user is scrolling.
    mutating func follow(line: Int, animated: Bool = true) {
        guard !isScrolling else { return }
        target = Double(line)
        if !animated {
            position = target
            velocity = 0
        }
    }

    /// `direct` keeps the lines under the fingers (trackpad). Otherwise they glide (mouse wheel).
    mutating func scroll(byLines delta: Double, direct: Bool) {
        guard lineCount > 0 else { return }
        if !isScrolling {
            isScrolling = true
            target = position
        }
        let last = Double(lineCount - 1)
        let isPastEnd = (target <= 0 && delta < 0) || (target >= last && delta > 0)
        target += isPastEnd ? delta * 0.15 : delta
        target = max(-Self.overscroll, min(last + Self.overscroll, target))
        if direct {
            position = target
            velocity = 0
        }
    }

    /// Settles on the nearest line and returns it.
    mutating func endScrolling() -> Int {
        let line = nearestLine
        isScrolling = false
        target = Double(line)
        return line
    }

    /// Moves everything on by `dt` seconds.
    mutating func advance(by dt: Double) {
        // Critically damped spring: starts and stops softly and never overshoots
        let offset = position - target
        let change = (velocity + Self.stiffness * offset) * dt
        let decay = exp(-Self.stiffness * dt)
        position = target + (offset + change) * decay
        velocity = (velocity - Self.stiffness * change) * decay
        if abs(position - target) < 0.001, abs(velocity) < 0.01 {
            position = target
            velocity = 0
        }

        let liftTarget: Double = isScrolling ? 1 : 0
        lift += (liftTarget - lift) * (1 - exp(-Self.liftSpeed * dt))
        if abs(lift - liftTarget) < 0.005 { lift = liftTarget }
    }
}
