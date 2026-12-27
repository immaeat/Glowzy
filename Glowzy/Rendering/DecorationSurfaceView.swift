import AppKit
import SpriteKit

/// Hosts the SpriteKit scene used by both an overlay panel and the settings preview.
@MainActor
class DecorationSurfaceView: NSView, SKViewDelegate {
    private static let fallbackDisplayFramesPerSecond = 120
    /// Enough for slow lights. It divides 60, 100 and 120 Hz evenly, so the frames are evenly spaced.
    private static let restingFramesPerSecond = 20.0
    private static let lowPowerAnimationFramesPerSecond = 15.0
    private static let frameTimingTolerance: TimeInterval = 0.001

    let spriteView = SKView(frame: .zero)
    let decorationScene: DecorationScene
    private var needsFrame = true
    private var continuous = true
    private var lastRenderedTime: TimeInterval?
    private var previousConfiguration: Configuration?

    private struct Configuration: Equatable {
        var arrangement: DecorationArrangement
        var targetRect: CGRect
        var regions: [CGRect]
        var paused: Bool
        var reduceMotion: Bool
        var reduceTransparency: Bool
        var obstacles: [CGRect]
    }

    let styles: StyleRegistry

    init(frame: NSRect, styles: StyleRegistry) {
        self.styles = styles
        decorationScene = DecorationScene(size: CGSize(width: 100, height: 100), styles: styles)
        super.init(frame: frame)
        spriteView.frame = bounds
        spriteView.autoresizingMask = [.width, .height]
        spriteView.allowsTransparency = true
        spriteView.isAsynchronous = false
        spriteView.ignoresSiblingOrder = true
        spriteView.shouldCullNonVisibleNodes = true
        spriteView.preferredFramesPerSecond = Self.fallbackDisplayFramesPerSecond
        spriteView.delegate = self
        spriteView.presentScene(decorationScene)
        addSubview(spriteView)
    }

    required init?(coder: NSCoder) { nil }

    func configure(
        _ arrangement: DecorationArrangement, targetRect: CGRect, regions: [CGRect], paused: Bool,
        obstacles: [CGRect] = []
    ) {
        let workspace = NSWorkspace.shared
        let reduceMotion = workspace.accessibilityDisplayShouldReduceMotion
        let configuration = Configuration(
            arrangement: arrangement, targetRect: targetRect, regions: regions,
            paused: paused, reduceMotion: reduceMotion,
            reduceTransparency: workspace.accessibilityDisplayShouldReduceTransparency,
            obstacles: paused || reduceMotion ? [] : obstacles)
        continuous = !paused && !configuration.reduceMotion
        // Geometry changes can render every display frame, while decorative animation keeps its lower cadence.
        spriteView.preferredFramesPerSecond = max(
            1, window?.screen?.maximumFramesPerSecond ?? Self.fallbackDisplayFramesPerSecond)
        guard previousConfiguration != configuration || decorationScene.size != bounds.size else { return }
        previousConfiguration = configuration
        decorationScene.size = bounds.size
        decorationScene.animationsPaused = paused
        decorationScene.reduceMotion = configuration.reduceMotion
        decorationScene.reduceTransparency = configuration.reduceTransparency
        decorationScene.configure(
            arrangement, targetRect: targetRect, visibleRegions: regions, obstacles: configuration.obstacles)
        needsFrame = true
    }

    func view(_ view: SKView, shouldRenderAtTime time: TimeInterval) -> Bool {
        guard let window, window.isVisible, window.occlusionState.contains(.visible) else { return false }
        let isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        // A strand that is pushed or carried moves with its window, so it is drawn as often as the display allows.
        let followsDisplay = continuous && !isLowPower && decorationScene.isInMotion
        let framesPerSecond = isLowPower ? Self.lowPowerAnimationFramesPerSecond : Self.restingFramesPerSecond
        let interval = 1 / framesPerSecond
        let elapsed = time - (lastRenderedTime ?? time - interval)
        let animationDue = continuous && elapsed >= interval - Self.frameTimingTolerance
        guard needsFrame || followsDisplay || animationDue else { return false }
        needsFrame = false
        lastRenderedTime = time
        return true
    }

    func stopRendering() {
        spriteView.isPaused = true
        spriteView.presentScene(nil)
    }
}
