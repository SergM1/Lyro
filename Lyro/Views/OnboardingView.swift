import SwiftUI
import AppKit

struct OnboardingView: View {
    @State private var currentStep = 0
    @State private var automationGranted = false
    @State private var automationCheckTimer: Timer?
    @State private var automationWaitElapsed: TimeInterval = 0
    @State private var spotifyPlaying = false
    @State private var spotifyCheckTimer: Timer?

    var onComplete: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Step indicator
            HStack(spacing: 8) {
                ForEach(0..<4) { index in
                    Circle()
                        .fill(index <= currentStep ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: 8, height: 8)
                }
            }
            .padding(.top, 24)

            Spacer()

            // Step content
            Group {
                switch currentStep {
                case 0: welcomeStep
                case 1: automationStep
                case 2: spotifyStep
                case 3: allSetStep
                default: EmptyView()
                }
            }
            .frame(maxWidth: .infinity)

            Spacer()
        }
        .frame(width: 480, height: 360)
        .onDisappear {
            automationCheckTimer?.invalidate()
            spotifyCheckTimer?.invalidate()
        }
    }

    // MARK: - Step 1: Welcome

    private var welcomeStep: some View {
        VStack(spacing: 20) {
            Image(systemName: "music.note")
                .font(.system(size: 48))
                .foregroundStyle(.blue)

            Text("Welcome to Lyro")
                .font(.title)
                .fontWeight(.semibold)

            Text("Lyro floats time-synced lyrics on your desktop,\nright on top of everything.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            Button("Get Started") {
                withAnimation { currentStep = 1 }
                startAutomationCheck()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(.horizontal, 40)
    }

    // MARK: - Step 2: Automation Permission

    private var automationStep: some View {
        VStack(spacing: 20) {
            Image(systemName: automationGranted ? "checkmark.circle.fill" : "gearshape.2")
                .font(.system(size: 48))
                .foregroundStyle(automationGranted ? .green : .blue)

            Text("Automation Permission")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Lyro needs permission to talk to Spotify\nso it can read the currently playing track.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            if !automationGranted {
                Button("Grant Permission") {
                    triggerAutomationPrompt()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                if automationWaitElapsed >= 10 {
                    VStack(spacing: 8) {
                        Text("If you clicked \"Don't Allow\", go to\nSystem Settings > Privacy & Security > Automation\nand enable Spotify for Lyro.")
                            .font(.caption)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)

                        Button("Open System Settings") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .controlSize(.small)
                    }
                }
            }

            Button("Continue") {
                automationCheckTimer?.invalidate()
                withAnimation { currentStep = 2 }
                startSpotifyCheck()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!automationGranted)
        }
        .padding(.horizontal, 40)
    }

    // MARK: - Step 3: Spotify Check

    private var spotifyStep: some View {
        VStack(spacing: 20) {
            Image(systemName: spotifyPlaying ? "checkmark.circle.fill" : "play.circle")
                .font(.system(size: 48))
                .foregroundStyle(spotifyPlaying ? .green : .blue)

            Text("Play Something")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Open Spotify and play a song.\nLyro will detect it automatically.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            if spotifyPlaying {
                Text("Spotify is playing!")
                    .foregroundStyle(.green)
                    .fontWeight(.medium)
            } else {
                ProgressView()
                    .controlSize(.small)
                Text("Waiting for Spotify...")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button("Continue") {
                spotifyCheckTimer?.invalidate()
                withAnimation { currentStep = 3 }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!spotifyPlaying)
        }
        .padding(.horizontal, 40)
    }

    // MARK: - Step 4: All Set

    private var allSetStep: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 48))
                .foregroundStyle(.green)

            Text("You're All Set!")
                .font(.title)
                .fontWeight(.semibold)

            Text("Your lyrics will float on screen.\nDrag the corners to resize, drag the top edge to move.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            Button("Start Lyro") {
                onComplete()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(.horizontal, 40)
    }

    // MARK: - Automation check

    private func triggerAutomationPrompt() {
        DispatchQueue.global(qos: .userInitiated).async {
            let script = NSAppleScript(source: "tell application \"Spotify\" to name")
            var error: NSDictionary?
            _ = script?.executeAndReturnError(&error)
            DispatchQueue.main.async {
                if error == nil {
                    automationGranted = true
                }
            }
        }
    }

    private func startAutomationCheck() {
        automationWaitElapsed = 0
        automationCheckTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            automationWaitElapsed += 1
            checkAutomationPermission()
        }
    }

    private func checkAutomationPermission() {
        DispatchQueue.global(qos: .userInitiated).async {
            let script = NSAppleScript(source: "tell application \"Spotify\" to name")
            var error: NSDictionary?
            _ = script?.executeAndReturnError(&error)
            DispatchQueue.main.async {
                if error == nil {
                    automationGranted = true
                }
            }
        }
    }

    // MARK: - Spotify check

    private func startSpotifyCheck() {
        spotifyCheckTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            checkSpotifyPlaying()
        }
        checkSpotifyPlaying()
    }

    private func checkSpotifyPlaying() {
        DispatchQueue.global(qos: .userInitiated).async {
            let script = NSAppleScript(source: """
                tell application "System Events"
                    if not (exists process "Spotify") then return "not_running"
                end tell
                tell application "Spotify"
                    if player state is playing then return "playing"
                    return "paused"
                end tell
                """)
            var error: NSDictionary?
            let result = script?.executeAndReturnError(&error)
            DispatchQueue.main.async {
                if let value = result?.stringValue, value == "playing" {
                    spotifyPlaying = true
                }
            }
        }
    }
}
