import AppKit
import SwiftUI

/// Draws the column of lyrics. Each line is drawn once, as a picture with its shadow.
/// Moving and fading only moves and fades the pictures, which costs next to nothing.
final class LyricsLayer: CALayer {
    struct Content: Equatable {
        var lines: [LyricLine] = []
        /// The column's place in the song, in lines. Fractional while moving.
        var position: Double = 0
        /// 1 while the user scrolls: brightens the other lines.
        var lift: Double = 0
        var style = LyricsStyle()
        var textColor: Color = .white
    }

    private struct Picture {
        let layer = CALayer()
        var weight: NSFont.Weight?
    }

    private(set) var content = Content()
    private var pictures: [Int: Picture] = [:]
    private var heights: [Int: CGFloat] = [:]
    private var drawnSize: CGSize = .zero
    private var drawnScale: CGFloat = 0

    /// Room around the text for its shadow.
    private static let shadowRoom: CGFloat = 8

    override init() {
        super.init()
        masksToBounds = true
    }

    override init(layer: Any) { super.init(layer: layer) }

    required init?(coder: NSCoder) { nil }

    func show(_ new: Content) {
        // Otherwise replaced pictures would fade out over the new ones
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        if new.lines != content.lines || new.style.lineCount != content.style.lineCount {
            clear()
        } else if new.textColor != content.textColor {
            pictures.values.forEach { $0.layer.removeFromSuperlayer() }
            pictures = [:]
        }
        content = new
        update()
    }

    override func layoutSublayers() {
        super.layoutSublayers()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        update()
        CATransaction.commit()
    }

    private func clear() {
        pictures.values.forEach { $0.layer.removeFromSuperlayer() }
        pictures = [:]
        heights = [:]
    }

    private func update() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        if bounds.size != drawnSize || contentsScale != drawnScale {
            clear()
            drawnSize = bounds.size
            drawnScale = contentsScale
        }

        guard !content.lines.isEmpty else {
            showWaiting()
            return
        }

        let style = content.style
        // One spare line on each side, so lines fade in and out as they pass the edge
        let lastLine = content.lines.count - 1
        let first = max(0, min(lastLine, Int(content.position.rounded(.down)) - style.linesBefore - 1))
        let last = min(lastLine, first + style.lineCount + 2)

        for (index, picture) in pictures where index < first || index > last {
            picture.layer.removeFromSuperlayer()
            pictures[index] = nil
        }

        let column = LyricsColumn(
            heights: (first...last).map(height),
            linesBefore: style.linesBefore,
            linesAfter: style.linesAfter,
            lineHeight: height(of: -1)
        )
        let top = bounds.midY - column.middle(at: content.position - Double(first))

        for index in first...last {
            let picture = picture(at: index)
            place(picture.layer, top: top + column.tops[index - first])
            picture.layer.opacity = Float(style.opacity(
                distance: Double(index) - content.position,
                lift: content.lift
            ))
        }
    }

    private func showWaiting() {
        guard pictures.isEmpty else { return }
        let size = Self.fontSize(in: bounds.size, lineCount: 1) * 0.88
        let picture = Picture()
        draw("Waiting for lyrics...", font: .systemFont(ofSize: size, weight: .medium), height: size * 1.3, into: picture.layer)
        place(picture.layer, top: bounds.midY - size * 0.65)
        picture.layer.opacity = 0.5
        addSublayer(picture.layer)
        pictures[-1] = picture
    }

    /// The line being sung, for VoiceOver.
    var currentText: String {
        let index = Int(content.position.rounded())
        return content.lines.indices.contains(index) ? content.lines[index].text : ""
    }

    // MARK: - Pictures

    private func picture(at index: Int) -> Picture {
        let isCurrent = abs(Double(index) - content.position) < 0.5
        let weight: NSFont.Weight = content.style.emphasis != .line ? .medium : isCurrent ? .semibold : .regular
        if let picture = pictures[index], picture.weight == weight { return picture }

        var picture = pictures[index] ?? Picture()
        picture.weight = weight
        let fontSize = Self.fontSize(in: bounds.size, lineCount: lineCount)
        draw(
            text(at: index),
            font: .systemFont(ofSize: fontSize, weight: weight),
            height: height(of: index),
            into: picture.layer
        )
        if picture.layer.superlayer == nil { addSublayer(picture.layer) }
        pictures[index] = picture
        return picture
    }

    /// `top` is the text's distance from the top. Lands on whole pixels, so the text stays sharp.
    private func place(_ layer: CALayer, top: CGFloat) {
        let y = bounds.height - (top - Self.shadowRoom)
        layer.position = CGPoint(x: 0, y: (y * contentsScale).rounded() / contentsScale)
    }

    private func draw(_ text: String, font: NSFont, height: CGFloat, into layer: CALayer) {
        let size = CGSize(width: bounds.width, height: height + Self.shadowRoom * 2)
        guard let context = CGContext(
            data: nil,
            width: Int((size.width * contentsScale).rounded(.up)),
            height: Int((size.height * contentsScale).rounded(.up)),
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }
        context.translateBy(x: 0, y: CGFloat(context.height))
        context.scaleBy(x: contentsScale, y: -contentsScale)

        let shadow = NSShadow()
        shadow.shadowColor = NSColor(lineShadow.opacity(0.8))
        // Shadows are measured in pixels, not points
        shadow.shadowOffset = CGSize(width: 0, height: -contentsScale)
        shadow.shadowBlurRadius = 4 * contentsScale

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        let margin = Self.dynamicHPad(for: size.width)
        NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: NSColor(content.textColor),
            .paragraphStyle: Self.paragraph(for: font), .shadow: shadow,
        ]).draw(
            with: CGRect(x: margin, y: Self.shadowRoom, width: size.width - margin * 2, height: height),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
        NSGraphicsContext.restoreGraphicsState()

        layer.anchorPoint = CGPoint(x: 0, y: 1)
        layer.contentsScale = contentsScale
        layer.bounds.size = CGSize(
            width: CGFloat(context.width) / contentsScale, height: CGFloat(context.height) / contentsScale
        )
        layer.contents = context.makeImage()
    }

    private var lineShadow: Color {
        let lum = content.textColor.luminance
        if lum > 0.5 {
            return .black
        } else if lum < 0.15 && content.textColor.saturation < 0.3 {
            return .white
        } else {
            return content.textColor.interpolated(to: .black, t: 0.6)
        }
    }

    // MARK: - Sizes

    private var lineCount: Int { min(content.style.lineCount, max(content.lines.count, 1)) }

    private func text(at index: Int) -> String {
        guard content.lines.indices.contains(index), !content.lines[index].text.isEmpty else { return "..." }
        return content.lines[index].text
    }

    /// Always measured in semibold, so a line keeps its height when its weight changes.
    private func height(of index: Int) -> CGFloat {
        if let height = heights[index] { return height }
        let height = Self.height(of: text(at: index), in: bounds.size, lineCount: lineCount)
        heights[index] = height
        return height
    }

    static func dynamicHPad(for width: CGFloat) -> CGFloat { max(width * 0.01, 2) }

    static func fontSize(in size: CGSize, lineCount: Int) -> CGFloat {
        let fromWidth = size.width * 0.045
        let fromHeight = size.height * 0.96 / (CGFloat(max(lineCount, 1)) * 1.4)
        return max(min(fromWidth, fromHeight), 10)
    }

    /// Height of a line of lyrics at this size, wrapped if it has to be.
    static func height(of text: String, in size: CGSize, lineCount: Int) -> CGFloat {
        let font = NSFont.systemFont(ofSize: fontSize(in: size, lineCount: lineCount), weight: .semibold)
        let width = size.width - dynamicHPad(for: size.width) * 2
        return NSAttributedString(
            string: text.isEmpty ? "..." : text,
            attributes: [.font: font, .paragraphStyle: paragraph(for: font)]
        ).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        ).height
    }

    /// Centered, with line heights in whole points.
    private static func paragraph(for font: NSFont) -> NSParagraphStyle {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.minimumLineHeight = (font.ascender - font.descender + font.leading).rounded(.up)
        return paragraph
    }

    /// Where the current line sits, from the top, when no visible line wraps.
    static func anchorY(in size: CGSize, lineCount: Int) -> CGFloat {
        let pitch = height(of: "", in: size, lineCount: lineCount) + LyricsColumn.spacing
        let before = CGFloat((lineCount - 1) / 2)
        return size.height / 2 + (before - CGFloat(lineCount - 1) / 2) * pitch
    }
}
