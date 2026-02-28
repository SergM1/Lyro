import SwiftUI

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        var rgb: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&rgb)

        let r, g, b: Double
        switch cleaned.count {
        case 6:
            r = Double((rgb >> 16) & 0xFF) / 255.0
            g = Double((rgb >> 8) & 0xFF) / 255.0
            b = Double(rgb & 0xFF) / 255.0
        default:
            r = 1.0; g = 1.0; b = 1.0
        }
        self.init(red: r, green: g, blue: b)
    }

    var hexString: String {
        guard let components = NSColor(self).usingColorSpace(.sRGB) else { return "#FFFFFF" }
        let r = Int(round(components.redComponent * 255))
        let g = Int(round(components.greenComponent * 255))
        let b = Int(round(components.blueComponent * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    /// Relative luminance (0 = black, 1 = white) using sRGB coefficients.
    var luminance: Double {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return 1.0 }
        return 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
    }

    /// HSB saturation (0 = gray/black/white, 1 = fully saturated).
    var saturation: Double {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return 0.0 }
        let r = c.redComponent, g = c.greenComponent, b = c.blueComponent
        let maxC = max(r, g, b), minC = min(r, g, b)
        guard maxC > 0 else { return 0.0 }
        return (maxC - minC) / maxC
    }

    /// Linear interpolation between two colors in sRGB space.
    func interpolated(to other: Color, t: Double) -> Color {
        guard let c1 = NSColor(self).usingColorSpace(.sRGB),
              let c2 = NSColor(other).usingColorSpace(.sRGB) else { return other }
        let clamped = max(0.0, min(1.0, t))
        return Color(
            red: c1.redComponent + (c2.redComponent - c1.redComponent) * clamped,
            green: c1.greenComponent + (c2.greenComponent - c1.greenComponent) * clamped,
            blue: c1.blueComponent + (c2.blueComponent - c1.blueComponent) * clamped
        )
    }
}
