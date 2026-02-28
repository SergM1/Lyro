import Foundation

enum LRCParser {
    private static let pattern = #"\[(\d{2}):(\d{2})\.(\d{2,3})\]\s*(.*)"#

    static func parse(_ lrcString: String) -> [LyricLine] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        var lines: [LyricLine] = []

        for line in lrcString.components(separatedBy: .newlines) {
            let nsLine = line as NSString
            let range = NSRange(location: 0, length: nsLine.length)

            guard let match = regex.firstMatch(in: line, range: range) else { continue }

            let minutes = Double(nsLine.substring(with: match.range(at: 1))) ?? 0
            let seconds = Double(nsLine.substring(with: match.range(at: 2))) ?? 0
            let fractionalStr = nsLine.substring(with: match.range(at: 3))
            let fractional: Double
            if fractionalStr.count == 2 {
                fractional = (Double(fractionalStr) ?? 0) / 100.0
            } else {
                fractional = (Double(fractionalStr) ?? 0) / 1000.0
            }
            let text = nsLine.substring(with: match.range(at: 4))

            let timestamp = minutes * 60 + seconds + fractional
            lines.append(LyricLine(timestamp: timestamp, text: text))
        }

        return lines.sorted { $0.timestamp < $1.timestamp }
    }
}
