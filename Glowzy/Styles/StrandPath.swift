import CoreGraphics

/// The current course of a strand: a polyline with helpers for placing decorations along it.
nonisolated struct StrandPath {
    /// A place on the path.
    struct Sample: Equatable {
        var position: CGPoint
        /// Unit vector along the path.
        var tangent: CGVector
        /// Unit vector across the path: the tangent turned 90° counterclockwise.
        var normal: CGVector
    }

    let points: [CGPoint]
    /// Both endpoints and every stride-th point are fastenings.
    let fasteningStride: Int
    /// Distance along the path to each point.
    private let distances: [CGFloat]

    init(points: [CGPoint], fasteningStride: Int) {
        self.points = points
        self.fasteningStride = max(1, fasteningStride)
        var total: CGFloat = 0
        distances = points.indices.map { index in
            if index > 0 {
                total += hypot(points[index].x - points[index - 1].x, points[index].y - points[index - 1].y)
            }
            return total
        }
    }

    var length: CGFloat { distances.last ?? 0 }

    var fastenings: [CGPoint] {
        stride(from: 0, to: points.count, by: fasteningStride).map { points[$0] }
    }

    var cgPath: CGPath {
        let path = CGMutablePath()
        path.addLines(between: points)
        return path
    }

    /// The place at a distance from the start, limited to the path. Nil for a path of zero length.
    func sample(at distance: CGFloat) -> Sample? {
        guard length > 0 else { return nil }
        let distance = min(length, max(0, distance))
        // Find the first segment that ends at or beyond the distance and has a direction.
        var lower = 1
        var upper = distances.count - 1
        while lower < upper {
            let middle = (lower + upper) / 2
            if distances[middle] < distance || distances[middle] == 0 { lower = middle + 1 } else { upper = middle }
        }
        let start = points[lower - 1]
        let end = points[lower]
        let segment = distances[lower] - distances[lower - 1]
        guard segment > 0 else { return nil }
        let fraction = (distance - distances[lower - 1]) / segment
        let tangent = CGVector(dx: (end.x - start.x) / segment, dy: (end.y - start.y) / segment)
        return Sample(
            position: CGPoint(x: start.x + (end.x - start.x) * fraction, y: start.y + (end.y - start.y) * fraction),
            tangent: tangent, normal: CGVector(dx: -tangent.dy, dy: tangent.dx))
    }

    /// Evenly spaced places, centered so that both ends keep the same margin.
    func samples(spacing: CGFloat) -> [Sample] {
        guard spacing > 0, length > 0 else { return [] }
        let count = Int(length / spacing)
        let margin = (length - CGFloat(count) * spacing) / 2
        return (0...count).compactMap { sample(at: margin + CGFloat($0) * spacing) }
    }
}
