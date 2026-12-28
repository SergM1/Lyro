import Combine
import SwiftUI

/// The welcome window: a small desktop that the real lyrics float over, and one thing to do at a time.
struct OnboardingView: View {
    let guide: OnboardingGuide
    var shortcut: KeyShortcut?
    var onFinish: () -> Void

    static let size = CGSize(width: 560, height: 530)
    static let desktopHeight: CGFloat = 270

    var body: some View {
        VStack(spacing: 0) {
            DesktopPicture()
                .frame(height: Self.desktopHeight)

            VStack(spacing: 8) {
                content
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 48)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) { footer }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.25), value: guide.page)
        .animation(.easeOut(duration: 0.25), value: guide.learned)
        .animation(.easeOut(duration: 0.25), value: guide.areLyricsHidden)
    }

    @ViewBuilder private var content: some View {
        switch guide.page {
        case .player: choosePlayer
        case .permissions(let player): permissions(player)
        case .lessons(let player):
            if let lesson = guide.lesson {
                teach(lesson).id(lesson).transition(.opacity)
            } else {
                ready(player)
            }
        }
    }

    // MARK: - Music app and permissions

    @ViewBuilder private var choosePlayer: some View {
        heading("Lyrics that float over everything", "Where do you listen to music?")
        HStack(spacing: 12) {
            ForEach(MusicPlayer.allCases.filter(\.isInstalled), id: \.self) { player in
                Button { guide.choose(player) } label: {
                    HStack(spacing: 8) {
                        if let icon = player.icon {
                            Image(nsImage: icon).resizable().frame(width: 28, height: 28)
                        }
                        Text(player.displayName).fontWeight(.medium)
                    }
                    .padding(.horizontal, 6)
                    .frame(minWidth: 140, minHeight: 36)
                }
                .controlSize(.large)
            }
        }
        .padding(.top, 10)
    }

    @ViewBuilder private func permissions(_ player: MusicPlayer) -> some View {
        heading("What Lyro asks for, and why", "Only the first one is needed. The rest can wait.")

        VStack(spacing: 10) {
            PermissionRow(
                symbol: "music.note",
                title: "See what’s playing",
                systemName: "Automation",
                reason: guide.playerAccess == .refused
                    ? "Turn on \(player.settingsName) under Lyro in System Settings."
                    : "To find the words, and move the song when you scroll.",
                button: guide.playerAccess == .refused ? "Open Settings" : "Allow",
                isAllowed: guide.playerAccess == .allowed,
                isWaiting: guide.playerAccess == .asking,
                isProminent: true
            ) {
                if guide.playerAccess == .refused {
                    openAutomationSettings()
                } else {
                    guide.askForPlayer()
                }
            }
            PermissionRow(
                symbol: "cursorarrow.click",
                title: "Let clicks through",
                systemName: "Accessibility",
                reason: "So a click on the lyrics reaches the app behind them.",
                isAllowed: guide.passesClicksOn,
                action: ClickForwarder.requestPermission
            )
            PermissionRow(
                symbol: "circle.lefthalf.filled",
                title: "Stay readable",
                systemName: "Screen Recording",
                reason: "To match the text color to what’s behind. Nothing is saved.",
                isAllowed: guide.seesColors,
                action: guide.askForColors
            )
        }
        .padding(.top, 8)
        // macOS doesn't say when permission is given
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            guide.refreshPermissions()
        }

        HStack {
            Button("Back") { guide.chooseAgain() }
            Spacer()
            Button("Continue") { guide.startLessons() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(guide.playerAccess != .allowed)
        }
        .controlSize(.large)
        .padding(.top, 8)
    }

    private func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Lessons

    @ViewBuilder private func teach(_ lesson: OnboardingGuide.Lesson) -> some View {
        switch lesson {
        case .rest:
            heading("Rest your pointer on the lyrics", "A frame and a few buttons appear.")
        case .point:
            heading("Point at a button on the bar", "A hint says what it does. You can turn hints off in Settings.")
        case .move:
            heading("Now drag the lyrics somewhere", "Anywhere on your screen. Pull an edge to resize them.")
        case .scroll:
            heading("Scroll on the lyrics", "The song jumps to the line you stop on.")
        case .hide:
            if guide.areLyricsHidden {
                heading("Now bring them back", shortcut == nil ? "Use the note icon in the menu bar." : "Press the same keys again.")
            } else {
                heading("Hide them when you need to", shortcut == nil ? "Use the crossed eye on their bar." : "Press these keys in any app.")
            }
            if let shortcut {
                KeyCapsView(keys: shortcut.keys).scaleEffect(1.3).padding(.top, 12)
            }
        }
    }

    @ViewBuilder private func ready(_ player: MusicPlayer) -> some View {
        heading("That’s all there is to it", "Play a song in \(player.displayName) and its words appear.\nLyro lives in the menu bar, under the note icon.")
        Button(action: onFinish) { Text("Start Lyro").padding(.horizontal, 12) }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .padding(.top, 10)
    }

    /// How far along the lessons are, and a way past them.
    @ViewBuilder private var footer: some View {
        if case .lessons = guide.page, guide.lesson != nil {
            HStack(spacing: 6) {
                ForEach(OnboardingGuide.Lesson.allCases, id: \.self) { lesson in
                    Capsule()
                        .fill(guide.learned.contains(lesson) ? Color.accentColor : .secondary.opacity(0.25))
                        .frame(width: 22, height: 4)
                }
            }
            .frame(maxWidth: .infinity)
            .overlay(alignment: .trailing) {
                Button("Skip", action: onFinish).buttonStyle(.link)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
    }

    @ViewBuilder private func heading(_ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        Text(title).font(.system(size: 22, weight: .semibold))
        Text(detail)
            .font(.system(size: 14))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// One permission: what it's for in plain words, and what macOS calls it.
private struct PermissionRow: View {
    let symbol: String
    let title: String
    let systemName: String
    let reason: String
    var button = "Allow"
    let isAllowed: Bool
    var isWaiting = false
    var isProminent = false
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .frame(width: 32, height: 32)
                .background(Color.accentColor.opacity(0.15), in: .rect(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(title).fontWeight(.semibold)
                    Text(systemName).font(.system(size: 11)).foregroundStyle(.tertiary)
                }
                Text(reason).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)

            if isAllowed {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.green)
            } else if isWaiting {
                ProgressView().controlSize(.small)
            } else if isProminent {
                Button(button, action: action).buttonStyle(.borderedProminent)
            } else {
                Button(button, action: action)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A desktop with a window on it, for the lyrics to float over.
private struct DesktopPicture: View {
    var body: some View {
        LinearGradient(
            colors: [Color(hex: "#1B2A4A"), Color(hex: "#3B3F73"), Color(hex: "#7A4E7E")],
            startPoint: .topLeading, endPoint: .bottomTrailing
        )
        .overlay(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 11) {
                ForEach([0.55, 0.8, 0.7, 0.35, 0.75, 0.6, 0.8, 0.5], id: \.self) { width in
                    Capsule().fill(.white.opacity(0.045)).frame(width: 440 * width, height: 7)
                }
            }
            .padding(24)
            .frame(width: 488, height: 212, alignment: .topLeading)
            .background(.black.opacity(0.22), in: .rect(topLeadingRadius: 12, topTrailingRadius: 12))
        }
        .clipped()
        .accessibilityHidden(true)
    }
}
