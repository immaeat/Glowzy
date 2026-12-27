import SpriteKit

/// Holds one suspended ornament's SpriteKit nodes and its swing and lift state.
@MainActor
struct Pendant {
    private static let maximumAngularSpeed: CGFloat = 12
    private static let maximumLiftSpeed: CGFloat = 320
    static let maximumSwingAngle: CGFloat = 1.1
    private static let reboundVelocityMultiplier: CGFloat = -0.15
    /// The share of the fastening's change of speed that reaches the ornament. The room around it is limited, and a
    /// window moves much faster than a cable.
    private static let surfaceCoupling: CGFloat = 0.05
    private static let cableCoupling: CGFloat = 0.5
    /// How far a steady drag tilts the ornament, in radians per point per second.
    private static let trailingTilt: CGFloat = 0.0002
    /// The share of speed two ornaments keep when they knock against each other.
    private static let restitution: CGFloat = 0.5

    let pivot = SKNode()
    let string = SKShapeNode()
    let visual: any OrnamentVisual
    var metrics: OrnamentMetrics {
        didSet {
            guard oldValue.suspension != metrics.suspension else { return }
            styleString()
        }
    }
    private(set) var angle: CGFloat = 0
    private var angularVelocity: CGFloat = 0
    private var lift: CGFloat = 0
    private var liftVelocity: CGFloat = 0
    private var previousSuspension: (drop: CGFloat, lift: CGFloat)?
    private var previousCableVelocity = CGVector.zero
    var previousCenter: CGPoint?
    var impact: CGFloat = 0

    init(style: any OrnamentStyle, metrics: OrnamentMetrics) {
        visual = style.makeVisual()
        self.metrics = metrics
        pivot.addChild(string)
        for node in visual.nodes { pivot.addChild(node) }
        pivot.name = "pendant"
        string.lineCap = .round
        pivot.zPosition = 1
        styleString()
    }

    private func styleString() {
        switch metrics.suspension {
        case .string(let width):
            string.lineWidth = width
            string.isHidden = false
        case .hidden:
            string.isHidden = true
        }
    }

    var contactCenter: CGPoint {
        CGPoint(x: visual.position.x + metrics.contactCenter.x, y: visual.position.y + metrics.contactCenter.y)
    }

    /// - Parameter automaticDrop: The suspension length used when the style sets none.
    mutating func updateSuspension(automaticDrop: CGFloat) {
        let drop = metrics.suspensionLength(automatic: automaticDrop)
        let position = CGPoint(x: 0, y: -drop - metrics.centerOffset + lift)
        if visual.position != position { visual.position = position }
        guard previousSuspension?.drop != drop || previousSuspension?.lift != lift else { return }
        previousSuspension = (drop, lift)
        let path = CGMutablePath()
        path.move(to: .zero)
        let end = CGPoint(x: 0, y: -drop + lift)
        if lift > 0 {
            path.addQuadCurve(to: end, control: CGPoint(x: min(drop, lift) * 0.65, y: -drop / 2))
        } else {
            path.addLine(to: end)
        }
        string.path = path
    }

    /// Pushes the ornament and makes its glow flare.
    /// - Parameter lever: From the fastening to the contact center, in the coordinates of the impulse.
    mutating func applyImpulse(_ impulse: CGVector, lever: CGVector) {
        push(impulse, lever: lever)
        impact = max(impact, min(1, hypot(impulse.dx, impulse.dy) / 100))
    }

    /// Lets the ornament lag behind a fastening that speeds up, slows down or turns.
    mutating func carry(surfaceChange: CGVector, cableVelocity: CGVector, lever: CGVector) {
        let cableChange = CGVector(
            dx: cableVelocity.dx - previousCableVelocity.dx, dy: cableVelocity.dy - previousCableVelocity.dy)
        previousCableVelocity = cableVelocity
        let push = CGVector(
            dx: -surfaceChange.dx * Self.surfaceCoupling - cableChange.dx * Self.cableCoupling,
            dy: -surfaceChange.dy * Self.surfaceCoupling - cableChange.dy * Self.cableCoupling)
        if push != .zero { self.push(push, lever: lever) }
    }

    /// The angle at which air resistance holds an ornament that is dragged at a steady speed.
    static func trailingAngle(surfaceVelocity: CGVector) -> CGFloat {
        -atan(surfaceVelocity.dx * trailingTilt)
    }

    /// The velocity of the contact center relative to the fastening.
    func contactVelocity(lever: CGVector) -> CGVector {
        let liftSpeed = liftVelocity * pivot.xScale
        return CGVector(
            dx: -angularVelocity * lever.dy - sin(angle) * liftSpeed,
            dy: angularVelocity * lever.dx + cos(angle) * liftSpeed)
    }

    /// The push that parts two ornaments of equal weight. The first receives it, the second its opposite.
    /// - Parameter restingDistance: How close the centers are at rest. Ornaments packed closer than their size do not
    ///   push each other apart.
    static func knock(
        from first: CGPoint, velocity firstVelocity: CGVector, to second: CGPoint, velocity secondVelocity: CGVector,
        contactDistance: CGFloat, restingDistance: CGFloat
    ) -> CGVector {
        let dx = second.x - first.x
        let dy = second.y - first.y
        let distance = hypot(dx, dy)
        guard distance > 0, distance < min(contactDistance, restingDistance) else { return .zero }
        let normal = CGVector(dx: dx / distance, dy: dy / distance)
        let closingSpeed =
            (firstVelocity.dx - secondVelocity.dx) * normal.dx + (firstVelocity.dy - secondVelocity.dy) * normal.dy
        guard closingSpeed > 1 else { return .zero }
        let speed = -closingSpeed * (1 + restitution) / 2
        return CGVector(dx: normal.dx * speed, dy: normal.dy * speed)
    }

    private mutating func push(_ impulse: CGVector, lever: CGVector) {
        // The tangential component swings the ornament. The radial component can lift it straight up.
        let angularImpulse =
            (lever.dx * impulse.dy - lever.dy * impulse.dx)
            / max(1, lever.dx * lever.dx + lever.dy * lever.dy)
        let maximumAngularSpeed = Self.maximumAngularSpeed
        angularVelocity = max(-maximumAngularSpeed, min(maximumAngularSpeed, angularVelocity + angularImpulse))
        let liftImpulse = (-sin(angle) * impulse.dx + cos(angle) * impulse.dy) / pivot.xScale
        let maximumLiftSpeed = Self.maximumLiftSpeed
        liftVelocity = max(-maximumLiftSpeed, min(maximumLiftSpeed, liftVelocity + liftImpulse))
    }

    mutating func advanceMotion(
        delta: TimeInterval, targetAngle: CGFloat, stiffness: CGFloat, damping: CGFloat,
        automaticDrop: CGFloat
    ) {
        let drop = metrics.suspensionLength(automatic: automaticDrop)
        let steps = MotionMath.steps(for: delta)
        for _ in 0..<steps.count {
            advanceSwing(step: steps.duration, targetAngle: targetAngle, stiffness: stiffness, damping: damping)
            advanceLift(step: steps.duration, drop: drop, stiffness: stiffness, damping: damping)
        }
    }

    private mutating func advanceSwing(
        step: TimeInterval, targetAngle: CGFloat, stiffness: CGFloat, damping: CGFloat
    ) {
        let springRate: CGFloat = 32
        let dampingRate: CGFloat = 3.5
        let limit = Self.maximumSwingAngle
        angularVelocity += (targetAngle - angle) * step * springRate * stiffness
        angularVelocity *= exp(-step * dampingRate * damping)
        if angle * angularVelocity > 0 {
            angularVelocity *= MotionMath.outwardSpeedKept(
                at: abs(angle), limit: limit, maximumSpeed: Self.maximumAngularSpeed, step: step)
        }
        angle += angularVelocity * step
        if abs(angle) > limit {
            angle = max(-limit, min(limit, angle))
            angularVelocity *= Self.reboundVelocityMultiplier
        }
    }

    private mutating func advanceLift(step: TimeInterval, drop: CGFloat, stiffness: CGFloat, damping: CGFloat) {
        let springRate: CGFloat = 48
        let dampingRate: CGFloat = 5
        let maximumLift = drop + metrics.size.width * 0.7
        let maximumStretch = DecorationLayout.maximumSuspensionStretch(for: drop)
        liftVelocity -= lift * step * springRate * stiffness
        liftVelocity *= exp(-step * dampingRate * damping)
        if lift * liftVelocity > 0 {
            liftVelocity *= MotionMath.outwardSpeedKept(
                at: abs(lift), limit: lift > 0 ? maximumLift : maximumStretch,
                maximumSpeed: Self.maximumLiftSpeed, step: step)
        }
        lift += liftVelocity * step
        if lift > maximumLift || lift < -maximumStretch {
            // An ornament without a string has nothing to bounce back on.
            liftVelocity *= lift < 0 && maximumStretch == 0 ? 0 : Self.reboundVelocityMultiplier
            lift = max(-maximumStretch, min(maximumLift, lift))
        }
    }

    mutating func resetMotion() {
        angle = 0
        angularVelocity = 0
        lift = 0
        liftVelocity = 0
        previousCableVelocity = .zero
        impact = 0
    }
}
