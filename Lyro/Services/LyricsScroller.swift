import AppKit
import QuartzCore

/// Runs `LyricsMotion` at the screen's refresh rate, only while something is moving.
final class LyricsScroller: NSObject {
    private(set) var motion = LyricsMotion()

    /// Called for every frame in which the lyrics moved.
    var onFrame: (() -> Void)?
    /// Called with the chosen line once the user stops scrolling.
    var onSettle: ((Int) -> Void)?

    private var displayLink: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0
    private var lastScroll: CFTimeInterval = 0

    /// How long without scrolling counts as having stopped.
    private let settleDelay: CFTimeInterval = 0.28

    func attach(to view: NSView) {
        let link = view.displayLink(target: self, selector: #selector(step))
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func reset(lineCount: Int, line: Int) {
        motion.reset(lineCount: lineCount, line: line)
        onFrame?()
    }

    func follow(line: Int) {
        motion.follow(
            line: line,
            animated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        )
        onFrame?()
        run()
    }

    func scroll(byLines delta: Double, direct: Bool) {
        lastScroll = CACurrentMediaTime()
        motion.scroll(byLines: delta, direct: direct)
        run()
    }

    func finishScrolling() {
        guard motion.isScrolling else { return }
        onSettle?(motion.endScrolling())
        run()
    }

    private func run() {
        guard let displayLink, displayLink.isPaused, !motion.isAtRest else { return }
        lastFrame = CACurrentMediaTime()
        displayLink.isPaused = false
    }

    @objc private func step(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        // A late frame shouldn't make the lyrics leap
        motion.advance(by: min(0.05, max(0, now - lastFrame)))
        lastFrame = now

        if motion.isScrolling, now - lastScroll > settleDelay {
            finishScrolling()
        }
        onFrame?()
        if motion.isAtRest { link.isPaused = true }
    }
}
