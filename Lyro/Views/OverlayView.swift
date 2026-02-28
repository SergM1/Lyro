import SwiftUI

struct OverlayView: View {
    var lines: [IndexedLine]
    var currentLineIndex: Int
    var isHovering: Bool = false
    var backgroundStyle: BackgroundStyle = .none
    var panelWidth: CGFloat = 400
    var panelHeight: CGFloat = 200

    private var baseFontSize: CGFloat {
        let fromWidth = panelWidth * 0.045
        let lineCount = CGFloat(max(lines.count, 1))
        let availableHeight = panelHeight - 24  // 12pt padding top + bottom
        let fromHeight = availableHeight / (lineCount * 1.4)
        return max(min(fromWidth, fromHeight), 10)
    }

    var body: some View {
        ZStack {
            // Background layer
            switch backgroundStyle {
            case .none:
                Color.clear
            case .vibrancyBlur:
                Color.clear
            case .darkTint:
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.black.opacity(0.4))
            }

            // Lyrics content
            VStack(spacing: 6) {
                if lines.isEmpty {
                    Text("Waiting for lyrics...")
                        .font(.system(size: baseFontSize * 0.88, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                        .shadow(color: .black.opacity(0.8), radius: 2, x: 0, y: 1)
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
                                    .foregroundStyle(.white.opacity(indexedLine.opacity))
                                    .shadow(color: .black.opacity(0.8), radius: 2, x: 0, y: 1)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .multilineTextAlignment(.center)
                            }
                            .animation(.easeInOut(duration: 0.25), value: indexedLine.offset)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            // Grab handle indicators
            GrabHandleOverlay(isHovering: isHovering)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
