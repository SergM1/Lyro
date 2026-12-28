import Foundation

/// Guesses when each line is sung, for lyrics without timings.
nonisolated struct LyricsPacing {
    /// The user scrolled to `line` when the song was at `time`.
    struct Correction: Equatable {
        let time: TimeInterval
        let line: Int
    }

    /// Lines share the song by how long they are, between a short intro and outro.
    /// Corrected lines are fixed points, and the lines between them spread out evenly.
    static func timestamps(
        for lines: [String], duration: TimeInterval, corrections: [Correction] = []
    ) -> [TimeInterval] {
        guard !lines.isEmpty else { return [] }
        // How much of the lyrics comes before each line, and in all
        var before: [Double] = []
        var total = 0.0
        for line in lines {
            before.append(total)
            total += weight(of: line)
        }

        // Radio doesn't say how long a song is
        let length = duration > 0 ? duration : Double(lines.count) * 4
        let corrections = corrections.filter { lines.indices.contains($0.line) }.sorted { $0.line < $1.line }

        var points = corrections.map { (time: $0.time, weight: before[$0.line]) }
        if corrections.first?.line != 0 {
            let intro = min(15, length * 0.08)
            points.insert((min(intro, (points.first?.time ?? intro) / 2), 0), at: 0)
        }
        // Near the end there may be less song left than lyrics: then finish at a brisk pace, late
        let last = points[points.count - 1]
        let linesLeft = Double(lines.count - (corrections.last?.line ?? 0))
        let outro = min(12, length * 0.06)
        points.append((max(length - outro, last.time + linesLeft), total))

        var segment = 0
        return before.map { weight in
            while segment < points.count - 2, weight >= points[segment + 1].weight { segment += 1 }
            let from = points[segment], to = points[segment + 1]
            return from.time + (to.time - from.time) * (weight - from.weight) / (to.weight - from.weight)
        }
    }

    /// The newest correction wins: older ones that contradict it, or sit right beside it, go.
    static func adding(_ new: Correction, to corrections: [Correction]) -> [Correction] {
        let kept = corrections.filter {
            abs($0.line - new.line) >= 3 && ($0.line < new.line) == ($0.time < new.time)
        }
        return (kept + [new]).sorted { $0.line < $1.line }
    }

    /// Singing time grows with the text, plus a breath. An empty line is a short break.
    private static func weight(of line: String) -> Double {
        Double(line.filter { $0.isLetter || $0.isNumber }.count) + 8
    }
}
