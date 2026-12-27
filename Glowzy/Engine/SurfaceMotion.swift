import CoreGraphics
import Foundation

/// Measures how a surface carries its strand across the screen, so that a dragged window swings its garland.
///
/// Both ends are tracked apart: resizing a window moves one of them and leaves the other in place.
nonisolated struct SurfaceMotion {
    /// Window positions arrive unevenly. Smoothing turns their jumps into a steady velocity.
    private static let smoothingTime: TimeInterval = 0.05
    private static let maximumSpeed: CGFloat = 1500
    /// A longer move within one frame is a jump to another place, not a drag.
    private static let maximumMove: CGFloat = 200
    private static let restingSpeed: CGFloat = 0.5

    private struct End {
        var position: CGPoint
        var velocity = CGVector.zero
        var change = CGVector.zero

        mutating func move(to target: CGPoint, elapsed: TimeInterval) {
            let move = CGVector(dx: target.x - position.x, dy: target.y - position.y)
            let distance = hypot(move.dx, move.dy)
            position = target
            // Scale the speed down to the limit, and ignore jumps altogether.
            let rate = distance > maximumMove ? 0 : 1 / max(elapsed, distance / maximumSpeed)
            let share = 1 - exp(-elapsed / smoothingTime)
            var next = CGVector(
                dx: velocity.dx + (move.dx * rate - velocity.dx) * share,
                dy: velocity.dy + (move.dy * rate - velocity.dy) * share)
            if move == .zero, hypot(next.dx, next.dy) < restingSpeed { next = .zero }
            change = CGVector(dx: next.dx - velocity.dx, dy: next.dy - velocity.dy)
            velocity = next
        }
    }

    private var ends: (start: End, end: End)?

    /// Whether the last frame sped the strand up or slowed it down.
    var isChanging: Bool { ends.map { $0.start.change != .zero || $0.end.change != .zero } ?? false }

    /// Records the positions of both ends on screen. Without elapsed time they only become the new starting point.
    mutating func track(start: CGPoint, end: CGPoint, elapsed: TimeInterval) {
        guard var ends, elapsed > 0 else {
            self.ends = (End(position: start), End(position: end))
            return
        }
        ends.start.move(to: start, elapsed: elapsed)
        ends.end.move(to: end, elapsed: elapsed)
        self.ends = ends
    }

    mutating func reset() { ends = nil }

    /// Velocity in points per second at a share of the strand's length.
    func velocity(at fraction: Double) -> CGVector { blend(\.velocity, at: fraction) }

    /// How much the velocity changed during the last frame.
    func change(at fraction: Double) -> CGVector { blend(\.change, at: fraction) }

    private func blend(_ value: KeyPath<End, CGVector>, at fraction: Double) -> CGVector {
        guard let ends else { return .zero }
        let start = ends.start[keyPath: value]
        let end = ends.end[keyPath: value]
        return CGVector(
            dx: start.dx + (end.dx - start.dx) * fraction, dy: start.dy + (end.dy - start.dy) * fraction)
    }
}
