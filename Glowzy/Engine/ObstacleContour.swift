import CoreGraphics

/// Approximates the exposed rounded edge of the shapes that protrude from a surface, such as magnified Dock icons.
nonisolated struct ObstacleContour {
    private struct Contact {
        var center: CGFloat
        var halfLength: CGFloat
        var artworkEdge: CGFloat
        var magnificationWeight: CGFloat
    }

    let direction: CGVector
    private let contacts: [Contact]

    init(surfaceFrame: CGRect, edge: AttachmentEdge, obstacles: [CGRect]) {
        let direction: CGVector
        switch edge {
        case .top: direction = CGVector(dx: 0, dy: 1)
        case .left: direction = CGVector(dx: -1, dy: 0)
        case .right: direction = CGVector(dx: 1, dy: 0)
        case .bottom: direction = .zero
        }
        let boundary = Self.boundary(of: surfaceFrame, edge: edge)
        let horizontal = edge == .top
        self.direction = direction
        contacts = obstacles.compactMap { frame in
            let tileEdge = Self.boundary(of: frame, edge: edge)
            let protrusion = tileEdge - boundary
            guard protrusion > 0, frame.intersects(surfaceFrame) else { return nil }
            let thickness = horizontal ? frame.height : frame.width
            let length = horizontal ? frame.width : frame.height
            // Approximate the artwork inside the wider bounds, as Dock tiles report them.
            return Contact(
                center: horizontal ? frame.midX : frame.midY,
                halfLength: length * 0.4,
                artworkEdge: tileEdge - thickness / 8,
                magnificationWeight: min(1, protrusion / 6))
        }
    }

    /// Returns the outward displacement needed for the cable to clear the obstacles at a point.
    func minimumLift(at point: CGPoint) -> CGFloat {
        let axis = direction.dy != 0 ? point.x : point.y
        let outward = point.x * direction.dx + point.y * direction.dy
        var lift: CGFloat = 0
        for contact in contacts {
            let distance = abs(axis - contact.center)
            guard distance < contact.halfLength else { continue }
            let radius = contact.halfLength * 0.45
            let corner = max(0, distance - (contact.halfLength - radius))
            let inset = radius - sqrt(max(0, radius * radius - corner * corner))
            let height = (contact.artworkEdge - inset - outward) * contact.magnificationWeight
            lift = max(lift, height)
        }
        return lift
    }

    private static func boundary(of frame: CGRect, edge: AttachmentEdge) -> CGFloat {
        switch edge {
        case .top: frame.maxY
        case .left: -frame.minX
        case .right: frame.maxX
        case .bottom: 0
        }
    }
}
