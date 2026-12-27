import CoreGraphics
import Foundation

/// Integration helpers shared by the cable and the pendants.
nonisolated enum MotionMath {
    private static let stepsPerSecond = 120.0
    /// The share of the way to a limit that stays free of braking.
    private static let freeTravel: CGFloat = 0.6

    /// Splits a frame into short steps, so that springs behave alike at display rates and at the 15 fps
    /// energy-saving rate.
    static func steps(for delta: TimeInterval) -> (count: Int, duration: TimeInterval) {
        let count = max(1, Int(ceil(delta * stepsPerSecond)))
        return (count, delta / Double(count))
    }

    /// The share of the speed kept while moving away from rest. It drops near the limit, so that motion fades out
    /// there instead of stopping as if it hit a wall.
    /// - Parameter distance: Distance from rest, not negative.
    static func outwardSpeedKept(
        at distance: CGFloat, limit: CGFloat, maximumSpeed: CGFloat, step: TimeInterval
    ) -> CGFloat {
        guard limit > 0 else { return 1 }
        let depth = min(1, (distance / limit - freeTravel) / (1 - freeTravel))
        guard depth > 0 else { return 1 }
        // Integrated over the braking distance, this rate absorbs exactly the maximum speed.
        let rate = 3 * maximumSpeed / ((1 - freeTravel) * limit) * depth * depth
        return exp(-rate * step)
    }
}
