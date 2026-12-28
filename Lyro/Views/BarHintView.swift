import SwiftUI

struct BarHintView: View {
    var hint = BarHint(title: "", detail: "")

    var body: some View {
        VStack(spacing: 1) {
            Text(hint.title).fontWeight(.semibold)
            Text(hint.detail).foregroundStyle(.white.opacity(0.75))
        }
        .font(.system(size: 12))
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.17)))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.22)))
        .fixedSize()
    }
}
