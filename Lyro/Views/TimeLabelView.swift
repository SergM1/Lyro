import SwiftUI

/// Shows the time the song would move to, beside the lyrics, while scrolling.
struct TimeLabelView: View {
    var time: TimeInterval = 0

    var body: some View {
        Text(time.clockText)
            .font(.system(size: 13, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .background(Capsule().fill(Color.accentColor))
            .fixedSize()
    }
}
