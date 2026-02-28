import SwiftUI

struct OverlayView: View {
    var lines: [IndexedLine]
    var currentLineIndex: Int
    var isHovering: Bool = false
    var backgroundStyle: BackgroundStyle = .none
    var panelWidth: CGFloat = 400
    var panelHeight: CGFloat = 200
    var textColor: Color = .white
    var blurOpacity: CGFloat = 1.0
    var tintOpacity: CGFloat = 0.4
    var isPreview: Bool = false

    private var baseFontSize: CGFloat {
        let fromWidth = panelWidth * 0.045
        let lineCount = CGFloat(max(lines.count, 1))
        let verticalPad = panelHeight * 0.02
        let availableHeight = panelHeight - verticalPad * 2
        let fromHeight = availableHeight / (lineCount * 1.4)
        return max(min(fromWidth, fromHeight), 10)
    }

    static func dynamicHPad(for width: CGFloat) -> CGFloat { max(width * 0.01, 2) }
    static func dynamicVPad(for height: CGFloat) -> CGFloat { max(height * 0.01, 2) + 5 }

    private var dynamicHPad: CGFloat { Self.dynamicHPad(for: panelWidth) }
    private var dynamicVPad: CGFloat { Self.dynamicVPad(for: panelHeight) }

    private var shadowColor: Color {
        textColor.luminance > 0.5
            ? .black
            : .white
    }

    var body: some View {
        ZStack {
            // Lyrics content
            VStack(spacing: 6) {
                if lines.isEmpty {
                    Text("Waiting for lyrics...")
                        .font(.system(size: baseFontSize * 0.88, weight: .medium))
                        .foregroundStyle(textColor.opacity(0.5))
                        .shadow(color: shadowColor.opacity(0.8), radius: 2, x: 0, y: 1)
                } else {
                    ForEach(lines) { indexedLine in
                        let displayText = indexedLine.line.text.isEmpty ? "..." : indexedLine.line.text
                        // Hidden semibold copy determines the layout size,
                        // preventing jumps when weight changes to semibold.
                        Text(displayText)
                            .font(.system(size: baseFontSize, weight: .semibold))
                            .hidden()
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.center)
                            .overlay {
                                Text(displayText)
                                    .font(.system(size: baseFontSize, weight: indexedLine.fontWeight))
                                    .foregroundStyle(textColor.opacity(indexedLine.opacity))
                                    .shadow(color: shadowColor.opacity(0.8), radius: 2, x: 0, y: 1)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .multilineTextAlignment(.center)
                            }
                            .animation(.easeInOut(duration: 0.25), value: indexedLine.offset)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, dynamicHPad)
            .padding(.vertical, dynamicVPad)
            .background {
                switch backgroundStyle {
                case .none:
                    Color.clear
                case .vibrancyBlur:
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.ultraThinMaterial)
                        .opacity(blurOpacity)
                case .darkTint:
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.black.opacity(tintOpacity))
                }
            }

            // Grab handle indicators
            if !isPreview {
                GrabHandleOverlay(isHovering: isHovering)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
