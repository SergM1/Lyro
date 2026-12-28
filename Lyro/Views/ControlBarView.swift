import SwiftUI

/// The small bar by the frame: go back (after moving the song), auto-scroll (for lyrics without
/// timings), wrong lyrics, settings, hide.
struct ControlBarView: View {
    /// Where the song was before it was moved, or nil if there is nothing to go back to.
    var returnPoint: TimeInterval?
    /// Whether auto-scroll is on, or nil when the lyrics have timings and don't need it.
    var isAutoScrolling: Bool?
    var hasLyrics = false
    var isSettingsOpen = false
    var onReturn: () -> Void = {}
    var onAutoScroll: () -> Void = {}
    var onWrongLyrics: () -> Void = {}
    var onSettings: () -> Void = {}
    var onHide: () -> Void = {}
    /// The pointer came to a button, or left it (nil).
    var onPoint: (BarHint?) -> Void = { _ in }
    var shortcut: KeyShortcut?

    var body: some View {
        HStack(spacing: 2) {
            if let returnPoint {
                Button(action: onReturn) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.uturn.backward")
                        Text(returnPoint.clockText).monospacedDigit()
                    }
                    .padding(.horizontal, 9)
                }
                .onHoverAlways { onPoint($0 ? .goBack : nil) }
                .accessibilityLabel("Go back to \(returnPoint.clockText)")
            }

            if let isAutoScrolling {
                Button(action: onAutoScroll) {
                    Image(systemName: "arrow.up.and.down.text.horizontal").frame(width: 34)
                }
                .background(Capsule().fill(isAutoScrolling ? Color.accentColor : .clear))
                .onHoverAlways { onPoint($0 ? .autoScroll(isOn: isAutoScrolling) : nil) }
                .accessibilityLabel("Auto-scroll")
                .accessibilityAddTraits(isAutoScrolling ? .isSelected : [])
            }

            if hasLyrics {
                Button(action: onWrongLyrics) {
                    Image(systemName: "text.badge.xmark").frame(width: 34)
                }
                .onHoverAlways { onPoint($0 ? .wrongLyrics : nil) }
                .accessibilityLabel("Wrong lyrics")
            }

            Button(action: onSettings) {
                Image(systemName: "slider.horizontal.3").frame(width: 34)
            }
            .background(Capsule().fill(.white.opacity(isSettingsOpen ? 0.22 : 0)))
            .onHoverAlways { onPoint($0 ? .settings : nil) }
            .accessibilityLabel("Settings")

            Button(action: onHide) {
                Image(systemName: "eye.slash").frame(width: 34)
            }
            .onHoverAlways { onPoint($0 ? .hide(shortcut: shortcut) : nil) }
            .accessibilityLabel("Hide lyrics")
        }
        .buttonStyle(ControlBarButtonStyle())
        .padding(4)
        .background(Capsule().fill(Color(white: 0.17)))
        .overlay(Capsule().strokeBorder(.white.opacity(0.22)))
        .fixedSize()
    }
}

private struct ControlBarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ControlBarButton(configuration: configuration)
    }
}

private struct ControlBarButton: View {
    let configuration: ButtonStyleConfiguration
    @State private var isHovering = false

    var body: some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .frame(height: 26)
            .background(Capsule().fill(.white.opacity(configuration.isPressed ? 0.3 : isHovering ? 0.18 : 0)))
            .contentShape(Capsule())
            .onHoverAlways { isHovering = $0 }
    }
}
