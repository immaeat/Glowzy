import CoreGraphics
import Foundation

/// Estimates where a dragged window will be when the panel that follows it reaches the display.
///
/// The estimate is deliberately cautious: it is short, limited, and gone as soon as the window stops or turns.
nonisolated struct WindowMotion {
    /// About the delay between a WindowServer read and the frame that shows its result.
    private static let lead: TimeInterval = 0.010
    private static let history: TimeInterval = 0.05
    /// WindowServer may repeat a position when the displays run at different rates. A longer pause is a stop.
    private static let stopDelay: TimeInterval = 0.02
    private static let minimumSpeed: CGFloat = 60
    private static let maximumOffset: CGFloat = 20
    private static let minimumSampleCount = 3

    private var samples: [(time: TimeInterval, frame: CGRect)] = []
    private var lastStep = CGVector.zero
    private var lastMove: TimeInterval = 0

    /// Records a frame read at the given time. Repeated deliveries of the same read are ignored.
    mutating func observe(_ frame: CGRect, at time: TimeInterval) {
        guard let last = samples.last else {
            samples = [(time, frame)]
            return
        }
        guard time > last.time else { return }
        // Resizing moves an edge, not the window. A gap in the reads says nothing about the speed.
        if last.frame.size != frame.size || time - last.time > Self.history {
            samples = [(time, frame)]
            return
        }
        if last.frame.origin != frame.origin {
            lastStep = CGVector(dx: frame.minX - last.frame.minX, dy: frame.minY - last.frame.minY)
            lastMove = time
        }
        samples.append((time, frame))
        samples.removeAll { time - $0.time > Self.history }
    }

    /// How far to place the decoration ahead of the last known frame.
    var offset: CGVector {
        guard samples.count >= Self.minimumSampleCount, let first = samples.first, let last = samples.last,
            last.time - lastMove < Self.stopDelay
        else { return .zero }
        let elapsed = last.time - first.time
        var velocity = CGVector(
            dx: (last.frame.minX - first.frame.minX) / elapsed, dy: (last.frame.minY - first.frame.minY) / elapsed)
        // The average still points the old way just after a turn.
        if velocity.dx * lastStep.dx <= 0 { velocity.dx = 0 }
        if velocity.dy * lastStep.dy <= 0 { velocity.dy = 0 }
        let speed = hypot(velocity.dx, velocity.dy)
        guard speed >= Self.minimumSpeed else { return .zero }
        let scale = min(Self.lead, Self.maximumOffset / speed)
        return CGVector(dx: velocity.dx * scale, dy: velocity.dy * scale)
    }
}
