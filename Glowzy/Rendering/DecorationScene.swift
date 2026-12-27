import AppKit
import SpriteKit

extension OrnamentColor {
    var nsColor: NSColor { NSColor(srgbRed: red, green: green, blue: blue, alpha: 1) }
}

/// Renders a single garland, connecting the cable simulation, pendants, light effect and strand style.
@MainActor
final class DecorationScene: SKScene {
    private static let contourSmoothingPasses = 12
    private static let maximumReactionStrength: CGFloat = 8
    private static let maximumFrameDelta: TimeInterval = 1.0 / 15
    private static let cursorHistoryTimeout: TimeInterval = 0.1
    /// How long a strand counts as moving after the last push, so that it comes to rest smoothly.
    private static let motionDuration: TimeInterval = 1.5
    /// Panels have whole sizes, so a region may be a little smaller than the scene it covers.
    private static let maskTolerance: CGFloat = 1

    private var arrangement: DecorationArrangement?
    private var targetRect = CGRect.zero
    private var crop = SKCropNode()
    private var content = SKNode()
    private var pendants: [Pendant] = []
    private let styles: StyleRegistry
    private var paletteColors: [NSColor] = []
    private struct OrnamentAppearance: Equatable {
        var id: OrnamentStyleID
        var parameters: [String: StyleParameterValue]?
        var colors: [OrnamentColor]
        var brightnessBoost: Double
    }

    private var ornamentAppearance: OrnamentAppearance?
    private struct StrandKey: Equatable {
        var id: StrandStyleID
        var parameters: [String: StyleParameterValue]?
    }

    private var strandKey: StrandKey?
    private var strand: (any StrandVisual)?
    private var strandContactRadius: CGFloat = 0
    private var strandIsElastic = true
    private var cable = CableSimulation()
    private var surfaceMotion = SurfaceMotion()
    private var obstacles: [CGRect] = []
    private var previousTime: TimeInterval?
    private var previousCursor: CGPoint?
    private var animationTime: TimeInterval = 0
    private var lastMotion: TimeInterval?
    /// Whether something pushes or carries the strand. Otherwise only the lights change, slowly.
    private(set) var isInMotion = false
    private var lastMask: [CGRect] = []
    var cursorProvider: (() -> CGPoint?)?
    var cursorOrigin = CGPoint.zero {
        didSet {
            guard arrangement?.behavior.movesUnderPointer == true, oldValue != cursorOrigin, let previousCursor else {
                return
            }
            // Keep the pointer sweep in screen coordinates when the surface moves its overlay.
            self.previousCursor = CGPoint(
                x: previousCursor.x + oldValue.x - cursorOrigin.x,
                y: previousCursor.y + oldValue.y - cursorOrigin.y)
        }
    }
    var animationsPaused = false
    var reduceMotion = false
    var reduceTransparency = false

    init(size: CGSize, styles: StyleRegistry) {
        self.styles = styles
        super.init(size: size)
        backgroundColor = .clear
        scaleMode = .resizeFill
        crop.addChild(content)
        addChild(crop)
    }

    required init?(coder: NSCoder) { nil }

    /// Updates the scene in local coordinates. Moving the target preserves the ornaments and their motion.
    func configure(
        _ arrangement: DecorationArrangement, targetRect: CGRect, visibleRegions: [CGRect], obstacles: [CGRect] = []
    ) {
        let obstacleContactChanged =
            self.obstacles != obstacles || (!obstacles.isEmpty && self.targetRect != targetRect)
        self.obstacles = obstacles
        let surfaceChanged =
            self.arrangement?.edge != arrangement.edge || self.arrangement?.behavior != arrangement.behavior
        if surfaceChanged
            || (!arrangement.behavior.movesUnderPointer
                && (self.arrangement != arrangement || self.targetRect != targetRect))
        {
            previousCursor = nil
        }
        if self.arrangement != arrangement || self.targetRect.size != targetRect.size {
            if surfaceChanged {
                cable.reset()
                surfaceMotion.reset()
            }
            self.arrangement = arrangement
            self.targetRect = targetRect
            rebuild()
        } else {
            content.position.x += targetRect.minX - self.targetRect.minX
            content.position.y += targetRect.minY - self.targetRect.minY
            self.targetRect = targetRect
            if obstacleContactChanged {
                updateContour()
                applyCableGeometry()
            }
        }
        // Masking takes an extra rendering pass, so an uncovered strand goes without it.
        let isUncovered =
            visibleRegions.count == 1
            && visibleRegions[0].insetBy(dx: -Self.maskTolerance, dy: -Self.maskTolerance)
                .contains(CGRect(origin: .zero, size: size))
        if isUncovered {
            if crop.maskNode != nil { crop.maskNode = nil }
            lastMask = []
        } else if lastMask != visibleRegions || crop.maskNode == nil {
            let path = CGMutablePath()
            for region in visibleRegions { path.addRect(region) }
            let mask = SKShapeNode(path: path)
            mask.fillColor = .white
            mask.strokeColor = .clear
            crop.maskNode = mask
            lastMask = visibleRegions
        }
    }

    private func rebuild() {
        let previous = pendants
        content.removeAllChildren()
        content.position = .zero
        pendants.removeAll()
        guard let arrangement else { return }
        let decoration = arrangement.decoration
        let wireColor = decoration.wireColor.nsColor
        let colors = styles.colors(for: decoration)
        paletteColors = colors.map(\.nsColor)
        let strandStyle = styles.strand(for: decoration)
        let key = StrandKey(id: strandStyle.id, parameters: decoration.strandParameters[strandStyle.id.rawValue])
        // A visual is made for one set of parameters. Changing them makes a new one.
        if strandKey != key {
            strand = strandStyle.makeVisual()
            strandKey = key
        }
        strandContactRadius = strandStyle.contactRadius * decoration.strandScale
        strandIsElastic = arrangement.behavior.swings && strandStyle.isElastic
        cable.physics = strandStyle.physics
        cable.reshape(
            DecorationLayout.restingPath(in: targetRect, arrangement: arrangement, styles: styles),
            keepingMotion: strandIsElastic)
        strand?.attach(to: content)
        strand?.configure(
            StrandAppearance(
                color: wireColor, palette: paletteColors, brightness: decoration.brightness,
                scale: decoration.strandScale))
        if let ornament = styles.ornament(for: decoration) {
            let variants = ornament.variants
            let metrics = variants.map { $0.metrics(brightnessBoost: decoration.brightnessBoost) }
            let appearance = OrnamentAppearance(
                id: ornament.id, parameters: decoration.ornamentParameters[ornament.id.rawValue], colors: colors,
                brightnessBoost: decoration.brightnessBoost)
            for index in 0..<arrangement.ornamentCount {
                // Keep the same ornaments and their motion during geometry changes.
                let reuse =
                    ornamentAppearance?.id == ornament.id && ornamentAppearance?.parameters == appearance.parameters
                    && index < previous.count
                let variant = index % variants.count
                var pendant =
                    reuse ? previous[index] : Pendant(style: variants[variant], metrics: metrics[variant])
                pendant.metrics = metrics[variant]
                pendant.string.strokeColor = wireColor
                if !reuse || ornamentAppearance != appearance {
                    pendant.visual.configure(
                        color: colors[index % colors.count], brightnessBoost: appearance.brightnessBoost)
                }
                pendant.updateSuspension(automaticDrop: arrangement.drop)
                pendant.pivot.setScale(decoration.ornamentScale)
                content.addChild(pendant.pivot)
                pendants.append(pendant)
            }
            ornamentAppearance = appearance
        } else {
            ornamentAppearance = nil
        }
        if !obstacles.isEmpty { updateContour() }
        applyCableGeometry()
    }

    /// Drops elapsed time and pointer history when an overlay becomes visible again.
    func resetAnimationClock() {
        previousTime = nil
        previousCursor = nil
        surfaceMotion.reset()
    }

    /// Shapes a cable that does not swing around the obstacles of its surface.
    private func updateContour() {
        guard let arrangement, !arrangement.behavior.swings else { return }
        let contour = ObstacleContour(surfaceFrame: targetRect, edge: arrangement.edge, obstacles: obstacles)
        cable.displace { restingPoints in
            let minimum = restingPoints.map { rest in
                contour.minimumLift(at: CGPoint(x: rest.x + content.position.x, y: rest.y + content.position.y))
            }
            var lifts = minimum
            if lifts.contains(where: { $0 > 0 }) {
                // Round the shoulders and bridge nearby tiles from the geometry of this frame alone.
                for _ in 0..<Self.contourSmoothingPasses {
                    let previous = lifts
                    for index in lifts.indices {
                        let before = previous[max(0, index - 1)]
                        let after = previous[min(previous.count - 1, index + 1)]
                        lifts[index] = max(minimum[index], (before + 2 * previous[index] + after) / 4)
                    }
                }
            }
            return lifts.map { CGVector(dx: contour.direction.dx * $0, dy: contour.direction.dy * $0) }
        }
    }

    private func applyCableGeometry() {
        strand?.update(cable.path)
        for index in pendants.indices {
            pendants[index].pivot.position = cable.point(at: fraction(ofPendant: index))
        }
    }

    /// Where a pendant hangs, as a share of the cable's length.
    private func fraction(ofPendant index: Int) -> Double {
        pendants.count == 1 ? 0.5 : Double(index) / Double(pendants.count - 1)
    }

    private func updateCable(delta: TimeInterval, staticMode: Bool, cursor: CGPoint?, reactionStrength: CGFloat) {
        guard let arrangement else { return }
        if staticMode {
            let needsReset = cable.isMoving
            cable.reset()
            if needsReset { applyCableGeometry() }
            return
        }
        let scale = arrangement.decoration.strandScale
        cable.carry(by: surfaceMotion, scale: scale)
        cable.collide(
            from: previousCursor, to: cursor, radius: 4 + strandContactRadius, delta: delta,
            strength: reactionStrength, scale: scale
        ) { content.convert($0, to: self) }
        if cable.advance(delta: delta, stiffness: arrangement.decoration.cableStiffness, scale: scale) {
            applyCableGeometry()
        }
    }

    /// Follows the strand's ends across the screen while the surface lets it swing.
    private func trackSurface(elapsed: TimeInterval, staticMode: Bool) {
        guard let arrangement, arrangement.behavior.swings, !staticMode, let ends = cable.ends else {
            surfaceMotion.reset()
            return
        }
        // After a gap in rendering the old position says nothing about the speed.
        if elapsed > Self.cursorHistoryTimeout { surfaceMotion.reset() }
        let origin = CGPoint(x: cursorOrigin.x + content.position.x, y: cursorOrigin.y + content.position.y)
        surfaceMotion.track(
            start: CGPoint(x: origin.x + ends.start.x, y: origin.y + ends.start.y),
            end: CGPoint(x: origin.x + ends.end.x, y: origin.y + ends.end.y), elapsed: elapsed)
    }

    /// Lets neighboring ornaments bounce off each other instead of passing through.
    private func knockNeighbors(centers: [CGPoint], levers: [CGVector]) {
        for index in pendants.indices.dropLast() {
            let first = pendants[index]
            let second = pendants[index + 1]
            let push = Pendant.knock(
                from: centers[index], velocity: first.contactVelocity(lever: levers[index]),
                to: centers[index + 1], velocity: second.contactVelocity(lever: levers[index + 1]),
                contactDistance: first.metrics.contactRadius * first.pivot.xScale
                    + second.metrics.contactRadius * second.pivot.xScale,
                restingDistance: hypot(
                    second.pivot.position.x - first.pivot.position.x, second.pivot.position.y - first.pivot.position.y))
            guard push != .zero else { continue }
            pendants[index].applyImpulse(push, lever: levers[index])
            pendants[index + 1].applyImpulse(CGVector(dx: -push.dx, dy: -push.dy), lever: levers[index + 1])
        }
    }

    private func updateMotionState(at time: TimeInterval, cursor: CGPoint?) {
        let bounds = CGRect(origin: .zero, size: size)
        let isTouched = cursor != previousCursor && cursor.map(bounds.contains) == true
        if isTouched || cable.isMoving || surfaceMotion.isChanging { lastMotion = time }
        isInMotion = lastMotion.map { time - $0 < Self.motionDuration } ?? false
    }

    override func update(_ currentTime: TimeInterval) {
        guard let arrangement else { return }
        let elapsed = max(0, currentTime - (previousTime ?? currentTime))
        let delta = min(Self.maximumFrameDelta, elapsed)
        if elapsed > Self.cursorHistoryTimeout { previousCursor = nil }
        previousTime = currentTime
        let staticMode = animationsPaused || reduceMotion
        let animationDelta = staticMode ? 0 : delta * arrangement.decoration.speed
        animationTime += animationDelta
        let cursor = staticMode ? nil : cursorProvider?()
        let behavior = arrangement.behavior
        let effect: any LightEffect =
            staticMode ? SteadyLightEffect() : styles.lightEffects[arrangement.decoration.lightEffect]
        let suspensionStiffness = behavior.swings ? arrangement.decoration.suspensionStiffness : 1
        let suspensionDamping = sqrt(suspensionStiffness)
        let reactionStrength = 1 + arrangement.decoration.reaction * (Self.maximumReactionStrength - 1)
        let lighting = OrnamentLighting(
            brightnessSetting: arrangement.decoration.brightness,
            brightnessBoost: arrangement.decoration.brightnessBoost, allowsGlow: !reduceTransparency)
        defer { previousCursor = cursor }
        trackSurface(elapsed: elapsed, staticMode: staticMode)
        updateMotionState(at: currentTime, cursor: cursor)
        var centers: [CGPoint] = []
        var levers: [CGVector] = []
        for index in pendants.indices {
            let pendant = pendants[index]
            let center = pendant.pivot.convert(pendant.contactCenter, to: self)
            let pivot = content.convert(pendant.pivot.position, to: self)
            let lever = CGVector(dx: center.x - pivot.x, dy: center.y - pivot.y)
            centers.append(center)
            levers.append(lever)
            pendants[index].impact *= exp(-delta * 6)
            if let cursor, let previousCursor {
                let impulse = CursorCollision.impulse(
                    from: previousCursor, to: cursor,
                    previousCenter: behavior.movesUnderPointer ? center : pendants[index].previousCenter,
                    center: center,
                    radius: pendant.metrics.contactRadius * pendant.pivot.xScale + 4,
                    delta: delta, strength: reactionStrength)
                if strandIsElastic {
                    cable.kick(
                        at: fraction(ofPendant: index), impulse: impulse, scale: arrangement.decoration.strandScale)
                }
                pendants[index].applyImpulse(impulse, lever: lever)
            }
            pendants[index].previousCenter = center
        }
        if !staticMode, delta > 0 { knockNeighbors(centers: centers, levers: levers) }
        for index in pendants.indices {
            let phase = animationTime * 2 + Double(index) * 0.7
            let sample = LightSample(time: animationTime, phase: phase, index: index)
            let light = effect.intensity(for: sample)
            if staticMode {
                pendants[index].resetMotion()
            } else {
                let fraction = fraction(ofPendant: index)
                pendants[index].carry(
                    surfaceChange: surfaceMotion.change(at: fraction), cableVelocity: cable.velocity(at: fraction),
                    lever: levers[index])
                let sway = behavior.swings ? sin(phase * 0.6) * 0.025 : 0
                let targetAngle =
                    sway + Pendant.trailingAngle(surfaceVelocity: surfaceMotion.velocity(at: fraction))
                pendants[index].advanceMotion(
                    delta: delta, targetAngle: targetAngle, stiffness: suspensionStiffness,
                    damping: suspensionDamping, automaticDrop: arrangement.drop)
            }
            pendants[index].pivot.zRotation = pendants[index].angle
            pendants[index].updateSuspension(automaticDrop: arrangement.drop)
            pendants[index].visual.update(
                OrnamentFrame(
                    time: animationTime, delta: animationDelta, index: index, phase: phase, intensity: light,
                    impact: pendants[index].impact, angle: pendants[index].angle, palette: paletteColors,
                    bodyAlpha: lighting.bodyAlpha(intensity: light),
                    glowAlpha: lighting.glowAlpha(intensity: light, impact: pendants[index].impact),
                    tint: effect.tint(for: sample, palette: paletteColors)))
        }
        if strandIsElastic {
            updateCable(delta: delta, staticMode: staticMode, cursor: cursor, reactionStrength: reactionStrength)
        }
        strand?.animate(
            StrandFrame(
                time: animationTime, delta: animationDelta, allowsGlow: !reduceTransparency, elapsed: delta,
                surfaceVelocity: strandIsElastic ? surfaceMotion.velocity(at: 0.5) : .zero, allowsMotion: !staticMode))
    }
}
