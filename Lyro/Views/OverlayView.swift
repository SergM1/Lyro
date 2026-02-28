import SwiftUI

struct OverlayView: View {
    var lines: [IndexedLine]
    var currentLineIndex: Int
    var textColor: Color = .white

    static func dynamicHPad(for width: CGFloat) -> CGFloat { max(width * 0.01, 2) }
    static func dynamicVPad(for height: CGFloat) -> CGFloat { max(height * 0.01, 2) + 5 }

    private func baseFontSize(width: CGFloat, height: CGFloat) -> CGFloat {
        let fromWidth = width * 0.045
        let lineCount = CGFloat(max(lines.count, 1))
        let verticalPad = height * 0.02
        let availableHeight = height - verticalPad * 2
        let fromHeight = availableHeight / (lineCount * 1.4)
        return max(min(fromWidth, fromHeight), 10)
    }

    private var shadowColor: Color {
        let lum = textColor.luminance
        if lum > 0.5 {
            return .black
        } else if lum < 0.15 && textColor.saturation < 0.3 {
            return .white
        } else {
            return textColor.interpolated(to: .black, t: 0.6)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let fontSize = baseFontSize(width: geo.size.width, height: geo.size.height)
            let hPad = Self.dynamicHPad(for: geo.size.width)
            let vPad = Self.dynamicVPad(for: geo.size.height)

            VStack(spacing: 6) {
                if lines.isEmpty {
                    Text("Waiting for lyrics...")
                        .font(.system(size: fontSize * 0.88, weight: .medium))
                        .foregroundStyle(textColor.opacity(0.5))
                        .shadow(color: shadowColor.opacity(0.8), radius: 2, x: 0, y: 1)
                } else {
                    ForEach(lines) { indexedLine in
                        let displayText = indexedLine.line.text.isEmpty ? "..." : indexedLine.line.text
                        Text(displayText)
                            .font(.system(size: fontSize, weight: .semibold))
                            .hidden()
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.center)
                            .overlay {
                                // Font/layout: no animation (snaps instantly on resize)
                                Text(displayText)
                                    .font(.system(size: fontSize, weight: indexedLine.fontWeight))
                                    .foregroundStyle(textColor)
                                    .shadow(color: shadowColor.opacity(0.8), radius: 2, x: 0, y: 1)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .multilineTextAlignment(.center)
                                    .transaction { t in t.animation = nil }
                            }
                            // Opacity fade: animated when current line changes
                            .opacity(indexedLine.opacity)
                            .animation(.easeInOut(duration: 0.25), value: indexedLine.offset)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, hPad)
            .padding(.vertical, vPad)
        }
    }
}
