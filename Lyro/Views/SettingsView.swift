import Combine
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @AppStorage(SettingsKey.visibleLineCount) private var visibleLineCount: Int = 5
    @AppStorage(SettingsKey.pauseBehavior) private var pauseBehaviorRaw: String = PauseBehavior.freeze.rawValue
    @AppStorage(SettingsKey.currentLineBrightness) private var currentLineBrightness: Double = 1.0
    @AppStorage(SettingsKey.fadedLineBrightness) private var fadedLineBrightness: Double = 0.4
    @AppStorage(SettingsKey.textColorHex) private var textColorHex: String = "#FFFFFF"

    @AppStorage(SettingsKey.showsButtonHints) private var showsButtonHints: Bool = true
    @AppStorage(SettingsKey.adaptiveTextColor) private var adaptiveTextColor: Bool = false

    @State private var pickerColor: Color = .white
    @State private var showResetConfirmation = false
    @State private var showScreenRecordingAlert = false
    @State private var shortcut = KeyShortcut.saved
    @State private var passesClicksOn = ClickForwarder.isAllowed
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    private var pauseBehavior: Binding<PauseBehavior> {
        Binding(
            get: { PauseBehavior(rawValue: pauseBehaviorRaw) ?? .freeze },
            set: { pauseBehaviorRaw = $0.rawValue }
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section("General") {
                    Toggle("Launch at Login", isOn: $launchAtLogin)
                        .onChange(of: launchAtLogin) { _, enabled in
                            do {
                                if enabled {
                                    try SMAppService.mainApp.register()
                                } else {
                                    try SMAppService.mainApp.unregister()
                                }
                            } catch {
                                launchAtLogin = SMAppService.mainApp.status == .enabled
                            }
                        }

                    LabeledContent("Show or Hide Lyrics") {
                        ShortcutRecorderView(shortcut: $shortcut)
                    }
                    .onChange(of: shortcut) { _, newShortcut in
                        KeyShortcut.saved = newShortcut
                    }

                    Toggle(isOn: $showsButtonHints) {
                        Text("Button Hints")
                        Text("Point at a button on the lyrics’ bar to see what it does.")
                    }

                    LabeledContent {
                        if passesClicksOn {
                            Text("Allowed")
                        } else {
                            Button("Allow…") { ClickForwarder.requestPermission() }
                        }
                    } label: {
                        Text("Pass Clicks Through")
                        Text("While the frame shows, a click on the lyrics goes to the app behind. Requires Accessibility permission. Without it, Lyro catches the first click and lets the next one through.")
                    }
                    // macOS doesn't say when permission is given
                    .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
                        passesClicksOn = ClickForwarder.isAllowed
                    }
                }

                Section("Appearance") {
                    Stepper("Visible Lines: \(visibleLineCount)", value: $visibleLineCount, in: 1...10)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Current Line Brightness: \(Int(currentLineBrightness * 100))%")
                        Slider(value: $currentLineBrightness, in: 0.1...1.0, step: 0.05)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Faded Lines Brightness: \(Int(fadedLineBrightness * 100))%")
                        Slider(value: $fadedLineBrightness, in: 0.0...1.0, step: 0.05)
                    }

                    ColorPicker("Pick text color:", selection: $pickerColor, supportsOpacity: false)
                        .onChange(of: pickerColor) { _, newColor in
                            textColorHex = newColor.hexString
                        }
                        .disabled(adaptiveTextColor)
                        .opacity(adaptiveTextColor ? 0.5 : 1.0)

                    Toggle(isOn: $adaptiveTextColor) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Adaptive Text Color")
                            Text("Automatically adjusts text color based on what's behind the lyrics. Requires Screen Recording permission.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .onChange(of: adaptiveTextColor) { _, enabled in
                        if enabled && !ScreenRecordingPermission.isAllowed {
                            adaptiveTextColor = false
                            showScreenRecordingAlert = true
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
                            showResetConfirmation = true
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
        .alert("Reset All Settings?", isPresented: $showResetConfirmation) {
            Button("Reset", role: .destructive) { resetToDefaults() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This will reset all settings to their default values. This cannot be undone.")
        }
        .alert(ScreenRecordingPermission.title, isPresented: $showScreenRecordingAlert) {
            Button("Open System Settings") { ScreenRecordingPermission.openSystemSettings() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text(ScreenRecordingPermission.explanation)
        }
    }

    private func resetToDefaults() {
        visibleLineCount = 5
        pauseBehaviorRaw = PauseBehavior.freeze.rawValue
        currentLineBrightness = 1.0
        fadedLineBrightness = 0.4
        textColorHex = "#FFFFFF"
        adaptiveTextColor = false
        shortcut = .standard
        showsButtonHints = true
        UserDefaults.standard.removeObject(forKey: SettingsKey.autoScroll)

        pickerColor = .white
    }
}
