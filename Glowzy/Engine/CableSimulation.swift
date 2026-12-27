import CoreGraphics
import Foundation

/// The spring physics of the line between the fastenings, independent of how it is drawn.
///
/// The cable is a row of samples. Each one can move away from its resting place; fastenings stay put.
struct CableSimulation {
    static let samplesPerSection = 32
    private static let maximumSpeed: CGFloat = 320
    private static let reboundVelocityMultiplier: CGFloat = -0.15
    /// The share of a surface's change of speed that reaches the cable. The travel limit leaves room for no more.
    private static let surfaceCoupling: CGFloat = 0.03

    private struct Sample {
        var rest: CGPoint
        var offset = CGVector.zero
        var velocity = CGVector.zero
        var previousPoint: CGPoint?
        var pinned: Bool

        var point: CGPoint { CGPoint(x: rest.x + offset.dx, y: rest.y + offset.dy) }
    }

    var physics = StrandPhysics()
    private var samples: [Sample] = []
    private(set) var isMoving = false

    var path: StrandPath {
        StrandPath(points: samples.map(\.point), fasteningStride: Self.samplesPerSection)
    }

    /// The outermost fastenings.
    var ends: (start: CGPoint, end: CGPoint)? {
        guard let first = samples.first, let last = samples.last else { return nil }
        return (first.rest, last.rest)
    }

    /// Lays the cable along a new resting path, optionally keeping the current swing.
    mutating func reshape(_ rest: DecorationLayout.RestingPath, keepingMotion: Bool) {
        let previous = samples
        let count = rest.sections * Self.samplesPerSection
        samples = (0...count).map { index in
            let fraction = Double(index) / Double(count)
            var sample = Sample(
                rest: rest.point(at: fraction), pinned: index.isMultiple(of: Self.samplesPerSection))
            if keepingMotion, !sample.pinned, !previous.isEmpty {
                let (first, last, blend) = Self.neighbors(at: fraction, count: previous.count)
                sample.offset = CGVector(
                    dx: previous[first].offset.dx * (1 - blend) + previous[last].offset.dx * blend,
                    dy: previous[first].offset.dy * (1 - blend) + previous[last].offset.dy * blend)
                sample.velocity = CGVector(
                    dx: previous[first].velocity.dx * (1 - blend) + previous[last].velocity.dx * blend,
                    dy: previous[first].velocity.dy * (1 - blend) + previous[last].velocity.dy * blend)
            }
            return sample
        }
        if !keepingMotion { isMoving = false }
    }

    /// The current position at a share of the cable's length, from 0 to 1.
    func point(at fraction: Double) -> CGPoint {
        guard !samples.isEmpty else { return .zero }
        let (first, last, blend) = Self.neighbors(at: fraction, count: samples.count)
        let start = samples[first].point
        let end = samples[last].point
        return CGPoint(x: start.x * (1 - blend) + end.x * blend, y: start.y * (1 - blend) + end.y * blend)
    }

    /// The current velocity at a share of the cable's length, from 0 to 1.
    func velocity(at fraction: Double) -> CGVector {
        guard isMoving, !samples.isEmpty else { return .zero }
        let (first, last, blend) = Self.neighbors(at: fraction, count: samples.count)
        let start = samples[first].velocity
        let end = samples[last].velocity
        return CGVector(dx: start.dx * (1 - blend) + end.dx * blend, dy: start.dy * (1 - blend) + end.dy * blend)
    }

    /// Replaces every offset with one computed from the resting place, for shapes imposed from outside.
    mutating func displace(_ offsets: ([CGPoint]) -> [CGVector]) {
        for (index, offset) in offsets(samples.map(\.rest)).enumerated() {
            samples[index].offset = offset
        }
    }

    mutating func reset() {
        for index in samples.indices {
            samples[index].offset = .zero
            samples[index].velocity = .zero
        }
        isMoving = false
    }

    mutating func kick(at fraction: Double, impulse: CGVector, scale: CGFloat) {
        guard !samples.isEmpty else { return }
        let (first, last, blend) = Self.neighbors(at: fraction, count: samples.count)
        let limit = Self.maximumSpeed * scale
        let share = 0.35 / physics.mass
        for (index, weight) in [(first, 1 - blend), (last, blend)] where !samples[index].pinned && weight > 0 {
            samples[index].velocity.dx = max(
                -limit, min(limit, samples[index].velocity.dx + impulse.dx * weight * share))
            samples[index].velocity.dy = max(
                -limit, min(limit, samples[index].velocity.dy + impulse.dy * weight * share))
            if impulse.dx != 0 || impulse.dy != 0 { isMoving = true }
        }
    }

    /// Lets the cable lag behind a surface that speeds up, slows down or turns.
    mutating func carry(by motion: SurfaceMotion, scale: CGFloat) {
        guard motion.isChanging else { return }
        for index in samples.indices where !samples[index].pinned {
            let change = motion.change(at: Double(index) / Double(samples.count - 1))
            samples[index].velocity.dx -= change.dx * Self.surfaceCoupling * scale
            samples[index].velocity.dy -= change.dy * Self.surfaceCoupling * scale
        }
        isMoving = true
    }

    /// Pushes every free sample the cursor crosses during this frame.
    /// - Parameter toScene: Converts a cable point to the cursor's coordinates.
    mutating func collide(
        from previousCursor: CGPoint?, to cursor: CGPoint?, radius: CGFloat, delta: TimeInterval, strength: CGFloat,
        scale: CGFloat, toScene: (CGPoint) -> CGPoint
    ) {
        for index in samples.indices {
            let point = toScene(samples[index].point)
            if !samples[index].pinned, let cursor, let previousCursor {
                let impulse = CursorCollision.impulse(
                    from: previousCursor, to: cursor, previousCenter: samples[index].previousPoint,
                    center: point, radius: radius, delta: delta, strength: strength)
                kick(at: Double(index) / Double(samples.count - 1), impulse: impulse, scale: scale)
            }
            samples[index].previousPoint = point
        }
    }

    /// Advances the springs. Returns false when nothing moved.
    mutating func advance(delta: TimeInterval, stiffness: CGFloat, scale: CGFloat) -> Bool {
        guard isMoving, delta > 0 else { return false }
        let steps = MotionMath.steps(for: delta)
        let step = steps.duration
        let limit = DecorationLayout.cableSpringTravel * scale
        let springiness = stiffness / physics.mass
        let neighborSpringRate = 900 * springiness
        let restingSpringRate = 18 * springiness
        let frictionRate = 6 * physics.friction * sqrt(stiffness) / physics.mass
        let damping = exp(-step * 3.8 * physics.drag * sqrt(stiffness) / physics.mass)
        for _ in 0..<steps.count {
            // Every sample reacts to where its neighbors were at the start of the step.
            var previous = samples[0]
            for index in 1..<(samples.count - 1) {
                let sample = samples[index]
                defer { previous = sample }
                guard !sample.pinned else { continue }
                let next = samples[index + 1]
                let acceleration = CGVector(
                    dx: (previous.offset.dx + next.offset.dx - 2 * sample.offset.dx) * neighborSpringRate
                        + (previous.velocity.dx + next.velocity.dx - 2 * sample.velocity.dx) * frictionRate
                        - sample.offset.dx * restingSpringRate,
                    dy: (previous.offset.dy + next.offset.dy - 2 * sample.offset.dy) * neighborSpringRate
                        + (previous.velocity.dy + next.velocity.dy - 2 * sample.velocity.dy) * frictionRate
                        - sample.offset.dy * restingSpringRate)
                var velocity = CGVector(
                    dx: (sample.velocity.dx + acceleration.dx * step) * damping,
                    dy: (sample.velocity.dy + acceleration.dy * step) * damping)
                if sample.offset.dx * velocity.dx + sample.offset.dy * velocity.dy > 0 {
                    let kept = MotionMath.outwardSpeedKept(
                        at: hypot(sample.offset.dx, sample.offset.dy), limit: limit,
                        maximumSpeed: Self.maximumSpeed * scale, step: step)
                    velocity.dx *= kept
                    velocity.dy *= kept
                }
                var offset = CGVector(
                    dx: sample.offset.dx + velocity.dx * step, dy: sample.offset.dy + velocity.dy * step)
                let distance = hypot(offset.dx, offset.dy)
                if distance > limit {
                    offset.dx *= limit / distance
                    offset.dy *= limit / distance
                    velocity.dx *= Self.reboundVelocityMultiplier
                    velocity.dy *= Self.reboundVelocityMultiplier
                }
                samples[index].offset = offset
                samples[index].velocity = velocity
            }
        }
        let settled = samples.allSatisfy {
            hypot($0.offset.dx, $0.offset.dy) < 0.001 && hypot($0.velocity.dx, $0.velocity.dy) < 0.01
        }
        if settled { reset() }
        return true
    }

    private static func neighbors(at fraction: Double, count: Int) -> (first: Int, last: Int, blend: Double) {
        let progress = fraction * Double(count - 1)
        let first = Int(progress)
        return (first, min(first + 1, count - 1), progress - Double(first))
    }
}
