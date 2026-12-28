import SwiftUI

/// Dashed outline of where the lyrics will glide to when let go near a screen edge.
struct LandingOutlineView: View {
    var size: CGSize = .zero

    var body: some View {
        RoundedRectangle(cornerRadius: 12)
            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .frame(width: size.width, height: size.height)
    }
}
