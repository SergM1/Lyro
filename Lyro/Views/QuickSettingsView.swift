import SwiftUI

/// The settings you change most, next to the lyrics so you see the effect.
struct QuickSettingsView: View {
    var onOpenSettings: () -> Void = {}

    @AppStorage(SettingsKey.visibleLineCount) private var visibleLineCount: Int = 5
    @AppStorage(SettingsKey.fadedLineBrightness) private var fadedLineBrightness: Double = 0.4
    @AppStorage(SettingsKey.textColorHex) private var textColorHex: String = "#FFFFFF"
    @AppStorage(SettingsKey.adaptiveTextColor) private var adaptiveTextColor: Bool = false

    private static let white = "#FFFFFF"
    private static let black = "#1A1A1A"

    private var isCustomColor: Bool {
        !adaptiveTextColor && ![Self.white, Self.black].contains(textColorHex.uppercased())
    }

    private var customColor: Binding<Color> {
        Binding(
            get: { Color(hex: textColorHex) },
            set: { chooseColor($0.hexString) }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            row("Lines") {
                Text("\(visibleLineCount)").monospacedDigit()
                Stepper("Lines", value: $visibleLineCount, in: 1...10).labelsHidden()
            }
            Divider()
            row("Color") {
                Button("Auto", action: chooseAutomaticColor)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .padding(.horizontal, 10)
                    .frame(height: 22)
                    .background(Capsule().fill(.primary.opacity(0.1)))
                    .overlay(ring(isSelected: adaptiveTextColor))
                    .help("Picks light or dark text from what is behind the lyrics")
                swatch("White", hex: Self.white)
                swatch("Black", hex: Self.black)
                ColorPicker("Your own color", selection: customColor, supportsOpacity: false)
                    .labelsHidden()
                    .overlay(alignment: .bottom) {
                        if isCustomColor {
                            Capsule().fill(Color.accentColor).frame(width: 18, height: 2).offset(y: 5)
                        }
                    }
                    .help("Your own color")
            }
            Divider()
            row("Other lines") {
                Slider(value: $fadedLineBrightness, in: 0...1)
                    .frame(width: 140)
                    .accessibilityLabel("Brightness of the other lines")
            }
            Divider()
            Button(action: onOpenSettings) {
                Text("All Settings…")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 38)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .font(.system(size: 13))
        .padding(.horizontal, 16)
        .frame(width: 300)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color(nsColor: .windowBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.15)))
    }

    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 10) {
            Text(title)
            Spacer()
            control()
        }
        .frame(height: 44)
    }

    private func swatch(_ name: String, hex: String) -> some View {
        Button { chooseColor(hex) } label: {
            Circle()
                .fill(Color(hex: hex))
                .overlay(Circle().strokeBorder(.primary.opacity(0.25)))
                .frame(width: 22, height: 22)
        }
        .buttonStyle(.plain)
        .overlay(ring(isSelected: !adaptiveTextColor && textColorHex.uppercased() == hex))
        .help(name)
        .accessibilityLabel(name)
    }

    private func ring(isSelected: Bool) -> some View {
        Capsule()
            .strokeBorder(Color.accentColor, lineWidth: 2)
            .padding(-4)
            .opacity(isSelected ? 1 : 0)
    }

    private func chooseColor(_ hex: String) {
        adaptiveTextColor = false
        textColorHex = hex
    }

    private func chooseAutomaticColor() {
        if ScreenRecordingPermission.isAllowed {
            adaptiveTextColor = true
        } else {
            ScreenRecordingPermission.explain()
        }
    }
}
