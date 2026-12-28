import SwiftUI

/// A keyboard shortcut drawn as keys.
struct KeyCapsView: View {
    var keys: [String]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(keys, id: \.self) { key in
                Text(key)
                    .font(.system(size: 12, weight: .medium))
                    .frame(minWidth: 14)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(RoundedRectangle(cornerRadius: 5).fill(.primary.opacity(0.12)))
            }
        }
    }
}
