import Foundation

extension TimeInterval {
    /// 84 seconds is "1:24".
    nonisolated var clockText: String {
        let seconds = Int(max(0, self))
        return "\(seconds / 60):" + String(format: "%02d", seconds % 60)
    }
}
