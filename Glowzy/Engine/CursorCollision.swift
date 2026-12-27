import CoreGraphics
import Foundation

/// The push a moving cursor gives to a round object.
nonisolated enum CursorCollision {
    private static let maximumCursorSpeed: CGFloat = 1600

    /// Returns zero unless the cursor enters the circle during this frame.
    static func impulse(
        from previousCursor: CGPoint, to cursor: CGPoint, previousCenter: CGPoint?, center: CGPoint,
        radius: CGFloat, delta: TimeInterval, strength: CGFloat
    ) -> CGVector {
        guard let previousCenter, delta > 0 else { return .zero }
        let start = CGVector(dx: previousCursor.x - previousCenter.x, dy: previousCursor.y - previousCenter.y)
        let motion = CGVector(dx: cursor.x - center.x - start.dx, dy: cursor.y - center.y - start.dy)
        let distanceSquared = start.dx * start.dx + start.dy * start.dy
        let radiusSquared = radius * radius
        let travelSquared = motion.dx * motion.dx + motion.dy * motion.dy
        // Solve for the first crossing of the contact circle in coordinates relative to its moving center.
        guard distanceSquared >= radiusSquared, travelSquared > 0.0001 else { return .zero }
        let projection = start.dx * motion.dx + start.dy * motion.dy
        let discriminant = projection * projection - travelSquared * (distanceSquared - radiusSquared)
        guard discriminant >= 0 else { return .zero }
        let contactTime = (-projection - sqrt(discriminant)) / travelSquared
        guard (0...1).contains(contactTime) else { return .zero }
        let normal = CGVector(
            dx: (start.dx + motion.dx * contactTime) / radius,
            dy: (start.dy + motion.dy * contactTime) / radius)
        let closingSpeed = -(motion.dx * normal.dx + motion.dy * normal.dy) / delta
        guard closingSpeed > 0 else { return .zero }
        let impulseSpeed = min(maximumCursorSpeed, closingSpeed) * strength * 0.16
        return CGVector(dx: -normal.dx * impulseSpeed, dy: -normal.dy * impulseSpeed)
    }
}
