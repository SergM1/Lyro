import AppKit
import CoreGraphics

enum BackgroundLuminance {
    case dark
    case light
}

final class AdaptiveColorSampler {

    /// Captures the screen content behind the given panel and classifies its luminance.
    /// Uses hysteresis (0.45–0.55 band) to prevent flickering near the threshold.
    static func sampleBehindPanel(
        windowNumber: Int,
        panelFrame: NSRect,
        current: BackgroundLuminance?
    ) -> BackgroundLuminance? {
        // Convert AppKit coordinates (bottom-left origin) to CG coordinates (top-left origin)
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(panelFrame.origin) })
                ?? NSScreen.main else { return nil }
        let screenHeight = screen.frame.height
        let cgRect = CGRect(
            x: panelFrame.origin.x,
            y: screenHeight - panelFrame.maxY,
            width: panelFrame.width,
            height: panelFrame.height
        )

        // Capture everything below the overlay panel (excludes the panel itself)
        guard let cgImage = CGWindowListCreateImage(
            cgRect,
            .optionOnScreenBelowWindow,
            CGWindowID(windowNumber),
            [.nominalResolution]
        ) else { return nil }

        // Downscale to 1×1 pixel for average color
        var pixel: [UInt8] = [0, 0, 0, 0]
        guard let ctx = CGContext(
            data: &pixel,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .medium
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: 1, height: 1))

        let luminance = 0.2126 * Double(pixel[0]) / 255.0
                      + 0.7152 * Double(pixel[1]) / 255.0
                      + 0.0722 * Double(pixel[2]) / 255.0

        // Hysteresis to prevent flickering near the boundary
        switch current {
        case .dark:  return luminance >= 0.55 ? .light : .dark
        case .light: return luminance < 0.45 ? .dark : .light
        case nil:    return luminance < 0.5 ? .dark : .light
        }
    }
}
