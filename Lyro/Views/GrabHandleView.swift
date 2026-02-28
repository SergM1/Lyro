import SwiftUI

struct GrabHandleOverlay: View {
    var isHovering: Bool

    private let handleSize: CGFloat = 12
    private let pillWidth: CGFloat = 60
    private let pillHeight: CGFloat = 6

    var body: some View {
        ZStack {
            // Top center pill (drag handle)
            VStack {
                Capsule()
                    .fill(Color.white.opacity(isHovering ? 0.3 : 0))
                    .frame(width: pillWidth, height: pillHeight)
                    .padding(.top, 4)
                Spacer()
            }

            // Corner handles
            VStack {
                HStack {
                    cornerHandle()
                    Spacer()
                    cornerHandle()
                }
                Spacer()
                HStack {
                    cornerHandle()
                    Spacer()
                    cornerHandle()
                }
            }
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.2), value: isHovering)
    }

    private func cornerHandle() -> some View {
        Rectangle()
            .fill(Color.white.opacity(isHovering ? 0.3 : 0))
            .frame(width: handleSize, height: handleSize)
    }
}
