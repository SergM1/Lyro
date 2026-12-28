import SwiftUI

/// A short message that goes away on its own. Sits under the lyrics or under the menu bar.
struct NoticeView: View {
    struct Action {
        let title: String
        var isProminent = false
        let run: () -> Void
    }

    var text = Text(verbatim: "")
    var keys: [String] = []
    var actions: [Action] = []

    var body: some View {
        HStack(spacing: 8) {
            text
            if !keys.isEmpty {
                KeyCapsView(keys: keys)
            }
            if !actions.isEmpty {
                HStack(spacing: 6) {
                    ForEach(actions, id: \.title) { action in
                        Button(action.title, action: action.run)
                            .buttonStyle(NoticeButtonStyle(isProminent: action.isProminent))
                    }
                }
                .padding(.vertical, -4)
                .padding(.trailing, -8)
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(white: 0.17)))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.22)))
        .fixedSize()
    }
}

private struct NoticeButtonStyle: ButtonStyle {
    let isProminent: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 7).fill(isProminent ? Color.accentColor : .white.opacity(0.18)))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 7))
    }
}
