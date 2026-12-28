import Foundation

/// Stacks lines of different heights and finds the middle of the visible ones.
struct LyricsColumn {
    static let spacing: CGFloat = 6

    let tops: [CGFloat]
    private let bottoms: [CGFloat]
    private let linesBefore: Int
    private let linesAfter: Int
    /// Height of a line that doesn't wrap. Stands in for the missing ones at the ends of the song.
    private let pitch: CGFloat

    init(heights: [CGFloat], linesBefore: Int, linesAfter: Int, lineHeight: CGFloat) {
        var tops: [CGFloat] = []
        var bottoms: [CGFloat] = []
        var top: CGFloat = 0
        for height in heights {
            tops.append(top)
            bottoms.append(top + height)
            top += height + Self.spacing
        }
        self.tops = tops
        self.bottoms = bottoms
        self.linesBefore = linesBefore
        self.linesAfter = linesAfter
        pitch = lineHeight + Self.spacing
    }

    /// Middle of the visible lines. `position` is in lines and can be fractional.
    func middle(at position: Double) -> CGFloat {
        let last = tops.count - 1
        let lower = max(0, min(last, Int(position.rounded(.down))))
        let fraction = position - Double(lower)
        // Past the first or last line there is no next one to move towards
        let step = lower < last && fraction >= 0 ? middle(atLine: lower + 1) - middle(atLine: lower) : pitch
        return middle(atLine: lower) + step * fraction
    }

    private func middle(atLine line: Int) -> CGFloat {
        let last = tops.count - 1
        let first = line - linesBefore, final = line + linesAfter
        let start = first < 0 ? CGFloat(first) * pitch : tops[min(first, last)]
        let end = final > last ? bottoms[last] + CGFloat(final - last) * pitch : bottoms[max(final, 0)]
        return (start + end) / 2
    }
}
