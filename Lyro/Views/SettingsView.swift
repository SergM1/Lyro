import SwiftUI

struct SettingsView: View {
    @AppStorage(SettingsKey.visibleLineCount) private var visibleLineCount: Int = 5
    @AppStorage(SettingsKey.backgroundStyle) private var backgroundStyleRaw: String = BackgroundStyle.none.rawValue
    @AppStorage(SettingsKey.pauseBehavior) private var pauseBehaviorRaw: String = PauseBehavior.freeze.rawValue
    @AppStorage(SettingsKey.currentLineBrightness) private var currentLineBrightness: Double = 1.0
    @AppStorage(SettingsKey.fadedLineBrightness) private var fadedLineBrightness: Double = 0.4
    @AppStorage(SettingsKey.textColorHex) private var textColorHex: String = "#FFFFFF"
    @AppStorage(SettingsKey.blurOpacity) private var blurOpacity: Double = 1.0
    @AppStorage(SettingsKey.tintOpacity) private var tintOpacity: Double = 0.4

    @State private var pickerColor: Color = .white

    private var backgroundStyle: Binding<BackgroundStyle> {
        Binding(
            get: { BackgroundStyle(rawValue: backgroundStyleRaw) ?? .none },
            set: { backgroundStyleRaw = $0.rawValue }
        )
    }

    private var pauseBehavior: Binding<PauseBehavior> {
        Binding(
            get: { PauseBehavior(rawValue: pauseBehaviorRaw) ?? .freeze },
            set: { pauseBehaviorRaw = $0.rawValue }
        )
    }

    private var currentBackgroundStyle: BackgroundStyle {
        BackgroundStyle(rawValue: backgroundStyleRaw) ?? .none
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("Appearance") {
                    Picker("Background Style", selection: backgroundStyle) {
                        ForEach(BackgroundStyle.allCases, id: \.self) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)

                    if currentBackgroundStyle == .vibrancyBlur {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Blur Intensity: \(Int(blurOpacity * 100))%")
                            Slider(value: $blurOpacity, in: 0.1...1.0, step: 0.05)
                        }
                    }

                    if currentBackgroundStyle == .darkTint {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Tint Opacity: \(Int(tintOpacity * 100))%")
                            Slider(value: $tintOpacity, in: 0.1...0.9, step: 0.05)
                        }
                    }

                    Stepper("Visible Lines: \(visibleLineCount)", value: $visibleLineCount, in: 1...10)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Current Line Brightness: \(Int(currentLineBrightness * 100))%")
                        Slider(value: $currentLineBrightness, in: 0.1...1.0, step: 0.05)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Faded Lines Brightness: \(Int(fadedLineBrightness * 100))%")
                        Slider(value: $fadedLineBrightness, in: 0.0...1.0, step: 0.05)
                    }

                    HStack {
                        Text("Text Color:")
                        Spacer()
                        ColorPicker("Pick color:", selection: $pickerColor, supportsOpacity: false)
                            .onChange(of: pickerColor) { _, newColor in
                                textColorHex = newColor.hexString
                            }
                    }
                }

                Section("Behavior") {
                    Picker("When Paused", selection: pauseBehavior) {
                        ForEach(PauseBehavior.allCases, id: \.self) { behavior in
                            Text(behavior.displayName).tag(behavior)
                        }
                    }
                    .pickerStyle(.radioGroup)
                }

                Section {
                    HStack {
                        Spacer()
                        Button(role: .destructive) {
                            confirmReset()
                        } label: {
                            Text("Reset All to Defaults")
                        }
                        Spacer()
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 420)
        .onAppear {
            pickerColor = Color(hex: textColorHex)
        }
    }

    // MARK: - Actions

    private func confirmReset() {
        let alert = NSAlert()
        alert.messageText = "Reset All Settings?"
        alert.informativeText = "This will reset all settings to their default values. This cannot be undone."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Cancel")

        if alert.runModal() == .alertFirstButtonReturn {
            resetToDefaults()
        }
    }

    private func resetToDefaults() {
        visibleLineCount = 5
        backgroundStyleRaw = BackgroundStyle.none.rawValue
        pauseBehaviorRaw = PauseBehavior.freeze.rawValue
        currentLineBrightness = 1.0
        fadedLineBrightness = 0.4
        textColorHex = "#FFFFFF"
        blurOpacity = 1.0
        tintOpacity = 0.4

        pickerColor = .white
    }
}
