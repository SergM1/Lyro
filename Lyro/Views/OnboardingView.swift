import SwiftUI
import AppKit

struct OnboardingView: View {
    @State private var currentStep = 0
    @State private var automationGranted = false
    @State private var automationCheckTimer: Timer?
    @State private var automationWaitElapsed: TimeInterval = 0
    @State private var isAnyPlayerRunning = false
    @State private var playingPlayer: MusicPlayer?
    @State private var playerCheckTimer: Timer?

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
                case 2: playerStep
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
            playerCheckTimer?.invalidate()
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

            Text("Open Spotify or Apple Music, then let Lyro talk to it\nso it can read the currently playing track.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            if !automationGranted {
                Button("Grant Permission") {
                    triggerAutomationPrompt()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!isAnyPlayerRunning)

                if automationWaitElapsed >= 10 {
                    VStack(spacing: 8) {
                        Text("If you clicked \"Don't Allow\", go to\nSystem Settings > Privacy & Security > Automation\nand enable your music app for Lyro.")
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
                startPlayerCheck()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!automationGranted)
        }
        .padding(.horizontal, 40)
    }

    // MARK: - Step 3: Player Check

    private var playerStep: some View {
        VStack(spacing: 20) {
            Image(systemName: playingPlayer != nil ? "checkmark.circle.fill" : "play.circle")
                .font(.system(size: 48))
                .foregroundStyle(playingPlayer != nil ? .green : .blue)

            Text("Play Something")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Play a song in Spotify or Apple Music.\nLyro will detect it automatically.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            if let playingPlayer {
                Text("\(playingPlayer.displayName) is playing!")
                    .foregroundStyle(.green)
                    .fontWeight(.medium)
            } else {
                ProgressView()
                    .controlSize(.small)
                Text("Waiting for music...")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button("Continue") {
                playerCheckTimer?.invalidate()
                withAnimation { currentStep = 3 }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(playingPlayer == nil)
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

            Text("Your lyrics will float on screen.\nRest the pointer on them to move, resize or hide them,\nor scroll to move through the song.")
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
        updateAutomationPermission(prompt: true)
    }

    private func startAutomationCheck() {
        automationWaitElapsed = 0
        automationCheckTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            automationWaitElapsed += 1
            checkAutomationPermission()
        }
        checkAutomationPermission()
    }

    private func checkAutomationPermission() {
        updateAutomationPermission(prompt: false)
    }

    /// One allowed player is enough to continue. macOS asks about the other the first time Lyro reads it.
    private func updateAutomationPermission(prompt: Bool) {
        DispatchQueue.global(qos: .userInitiated).async {
            let running = MusicPlayer.allCases.filter(\.isRunning)
            let granted = running.contains { $0.hasAutomationPermission(prompt: prompt) }
            DispatchQueue.main.async {
                isAnyPlayerRunning = !running.isEmpty
                if granted {
                    automationGranted = true
                }
            }
        }
    }

    // MARK: - Player check

    private func startPlayerCheck() {
        playerCheckTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { _ in
            checkPlayerPlaying()
        }
        checkPlayerPlaying()
    }

    private func checkPlayerPlaying() {
        DispatchQueue.global(qos: .userInitiated).async {
            let playing = MusicPlayer.allCases.first { $0.readSnapshot()?.isPlaying == true }
            DispatchQueue.main.async {
                if let playing {
                    playingPlayer = playing
                }
            }
        }
    }
}
