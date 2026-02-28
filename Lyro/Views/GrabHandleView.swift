import SwiftUI

struct GrabHandleOverlay: View {
    var isHovering: Bool
    var handleColor: Color = .white

    private let handleSize: CGFloat = 12
    private let pillWidth: CGFloat = 60
    private let pillHeight: CGFloat = 12

    var body: some View {
        GeometryReader { geo in
            ZStack {
                // Top center pill (drag handle)
                Capsule()
                    .fill(handleColor.opacity(isHovering ? 0.4 : 0))
                    .frame(width: pillWidth, height: pillHeight)
                    .position(x: geo.size.width / 2, y: 4 + pillHeight / 2)

                // Corner handles — absolute positioning
                cornerHandle()
                    .position(x: handleSize / 2, y: handleSize / 2)
                cornerHandle()
                    .position(x: geo.size.width - handleSize / 2, y: handleSize / 2)
                cornerHandle()
                    .position(x: handleSize / 2, y: geo.size.height - handleSize / 2)
                cornerHandle()
                    .position(x: geo.size.width - handleSize / 2, y: geo.size.height - handleSize / 2)
            }
        }
        .allowsHitTesting(false)
        .animation(.easeInOut(duration: 0.2), value: isHovering)
    }

    private func cornerHandle() -> some View {
        Rectangle()
            .fill(handleColor.opacity(isHovering ? 0.4 : 0))
            .frame(width: handleSize, height: handleSize)
    }
}
