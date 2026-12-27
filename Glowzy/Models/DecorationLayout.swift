import CoreGraphics

/// A decoration fitted to one target: everything the scene needs to draw it. Calculated, never stored.
nonisolated struct DecorationArrangement: Equatable {
    var decoration: Decoration
    var edge: AttachmentEdge
    var behavior: SurfaceBehavior
    var ornamentCount: Int
    /// The share of the edge between the outermost fastenings, centered.
    var span: Double
    /// The string length of ornaments that do not set their own.
    var drop: Double
    /// How deep the strand hangs between fastenings.
    var sag: Double
}

/// Fits decorations to surfaces and calculates the room they need, in AppKit coordinates.
nonisolated enum DecorationLayout {
    static let cableSpringTravel: Double = 12

    private static let minimumSpanFraction = 0.05
    private static let totalEndClearance: CGFloat = 12
    private static let automaticOrnamentCountRange = 2...160
    private static let automaticSuspensionLength = 6.0
    private static let maximumAutomaticSag: CGFloat = 30
    private static let sagToSectionLengthRatio: CGFloat = 0.085
    private static let attachmentInset: CGFloat = 3
    private static let suspensionStretchLimit: CGFloat = 8

    /// Fits a decoration to a target. A surface that stretches temporarily passes its resting length to keep
    /// the ornament count stable.
    @MainActor
    static func arrange(
        _ decoration: Decoration, in rect: CGRect, edge: AttachmentEdge, styles: StyleRegistry,
        behavior: SurfaceBehavior, restingLength: CGFloat? = nil
    ) -> DecorationArrangement {
        let length = edge.isHorizontal ? rect.width : rect.height
        var result = DecorationArrangement(
            decoration: decoration, edge: edge, behavior: behavior, ornamentCount: 0,
            span: max(minimumSpanFraction, 1 - totalEndClearance / max(totalEndClearance, length)),
            drop: automaticSuspensionLength, sag: 0)
        if decoration.ornamentStyle != .off {
            let minimumSpacing =
                ornamentMetrics(for: decoration, styles: styles).map(\.minimumSpacing).max() ?? 0
            let spacing = max(
                decoration.ornamentSpacing.clamped(
                    to: Decoration.ornamentSpacingRange, fallback: Decoration.defaultOrnamentSpacing),
                minimumSpacing * decoration.ornamentScale)
            let countedLength = restingLength ?? length
            let countedSpan = max(countedLength * minimumSpanFraction, countedLength - totalEndClearance)
            result.ornamentCount = min(
                automaticOrnamentCountRange.upperBound,
                max(automaticOrnamentCountRange.lowerBound, Int((countedSpan / spacing).rounded()) + 1))
        }
        if behavior.allowsSag, styles.strandShapes[decoration.strandShape].usesSag {
            let sections = sectionCount(in: rect, arrangement: result, styles: styles)
            let sectionLength = length * result.span / Double(sections)
            result.sag = min(maximumAutomaticSag, sectionLength * sagToSectionLengthRatio) * decoration.sagAmount
        }
        return result
    }

    /// The metrics of every ornament kind the decoration hangs. Empty when it has none.
    @MainActor
    private static func ornamentMetrics(for decoration: Decoration, styles: StyleRegistry) -> [OrnamentMetrics] {
        styles.ornament(for: decoration)?.variants.map {
            $0.metrics(brightnessBoost: decoration.brightnessBoost)
        } ?? []
    }

    @MainActor
    private static func lowestCablePosition(
        in rect: CGRect, arrangement: DecorationArrangement, styles: StyleRegistry
    ) -> CGFloat {
        let decoration = arrangement.decoration
        let strand = styles.strand(for: decoration)
        var depth = strand.outset * decoration.strandScale
        // Leave room for the full sprite when the pendant stretches and swings toward the screen edge.
        for metrics in ornamentMetrics(for: decoration, styles: styles) {
            let drop = metrics.suspensionLength(automatic: arrangement.drop)
            let ornamentDepth =
                drop + metrics.centerOffset + metrics.size.height / 2 + maximumSuspensionStretch(for: drop)
            depth = max(depth, hypot(metrics.size.width / 2, ornamentDepth) * decoration.ornamentScale)
        }
        return rect.minY + attachmentInset + depth
    }

    static func maximumSuspensionStretch(for drop: CGFloat) -> CGFloat {
        min(suspensionStretchLimit, drop / 2)
    }

    @MainActor
    static func sectionCount(in rect: CGRect, arrangement: DecorationArrangement, styles: StyleRegistry) -> Int {
        let length = arrangement.edge.isHorizontal ? rect.width : rect.height
        let maximumLength = styles.strandShapes[arrangement.decoration.strandShape].maximumSectionLength
        return max(1, Int(ceil(length * arrangement.span / maximumLength)))
    }

    /// The line a strand follows while nothing moves it.
    @MainActor
    struct RestingPath {
        var frame: CGRect
        var edge: AttachmentEdge
        var start: Double
        var span: Double
        var sag: Double
        var shape: any StrandShape
        var sections: Int
        var minimumY: CGFloat?

        func point(at fraction: Double) -> CGPoint {
            let fraction = min(1, max(0, fraction))
            var point = DecorationLayout.attachment(in: frame, edge: edge, fraction: start + span * fraction)
            if let minimumY { point.y = max(point.y, minimumY) }
            let progress = fraction * Double(sections)
            let sectionProgress = progress - floor(progress)
            let depth = sag * shape.depth(at: sectionProgress)
            switch edge {
            case .top, .bottom: point.y -= depth
            case .left: point.x -= depth
            case .right: point.x += depth
            }
            return point
        }
    }

    @MainActor
    static func restingPath(in rect: CGRect, arrangement: DecorationArrangement, styles: StyleRegistry) -> RestingPath {
        let minimumY =
            arrangement.behavior.keepsOrnamentsAboveBottom && arrangement.edge == .top
            ? lowestCablePosition(in: rect, arrangement: arrangement, styles: styles) : nil
        return RestingPath(
            frame: rect, edge: arrangement.edge,
            start: (1 - arrangement.span) / 2,
            span: arrangement.span, sag: arrangement.sag,
            shape: styles.strandShapes[arrangement.decoration.strandShape],
            sections: sectionCount(in: rect, arrangement: arrangement, styles: styles),
            minimumY: minimumY)
    }

    /// Returns the overlay bounds including glow, cable motion, and pendant travel.
    @MainActor
    static func renderBounds(in rect: CGRect, arrangement: DecorationArrangement, styles: StyleRegistry) -> CGRect {
        let path = restingPath(in: rect, arrangement: arrangement, styles: styles)
        let first = path.point(at: 0)
        let last = path.point(at: 1)
        let decoration = arrangement.decoration
        let scale = decoration.ornamentScale
        let strandReach = styles.strand(for: decoration).outset * decoration.strandScale
        var side = strandReach
        var below = strandReach
        var above = strandReach
        for metrics in ornamentMetrics(for: decoration, styles: styles) {
            let drop = metrics.suspensionLength(automatic: arrangement.drop)
            let visual = max(metrics.visualRadius, hypot(metrics.size.width, metrics.size.height) / 2)
            let extensionLimit = drop + metrics.centerOffset + maximumSuspensionStretch(for: drop)
            let liftLimit = metrics.size.width * 0.7 - metrics.centerOffset
            side = max(side, (visual + max(extensionLimit, liftLimit) * sin(Pendant.maximumSwingAngle)) * scale)
            below = max(below, (visual + extensionLimit) * scale)
            above = max(above, (visual + liftLimit) * scale)
        }
        let margin = (arrangement.behavior.swings ? cableSpringTravel * decoration.strandScale : 0) + 8
        let left = side + margin + (arrangement.edge == .left ? arrangement.sag : 0)
        let right = side + margin + (arrangement.edge == .right ? arrangement.sag : 0)
        let bottom = below + margin + (arrangement.edge.isHorizontal ? arrangement.sag : 0)
        let top = above + margin
        var bounds = CGRect(
            x: min(first.x, last.x) - left,
            y: min(first.y, last.y) - bottom,
            width: abs(last.x - first.x) + left + right,
            height: abs(last.y - first.y) + bottom + top)
        // Reserve room for the largest obstacle without resizing the overlay as each one grows.
        let thickness = arrangement.edge == .top ? rect.height : rect.width
        let lift = max(0, arrangement.behavior.obstacleReach - thickness)
        switch arrangement.edge {
        case .top: bounds.size.height += lift
        case .left:
            bounds.origin.x -= lift
            bounds.size.width += lift
        case .right: bounds.size.width += lift
        case .bottom: break
        }
        return bounds
    }

    static func attachment(in rect: CGRect, edge: AttachmentEdge, fraction: CGFloat) -> CGPoint {
        let progress = min(1, max(0, fraction))
        switch edge {
        case .top: return CGPoint(x: rect.minX + rect.width * progress, y: rect.maxY - attachmentInset)
        case .bottom: return CGPoint(x: rect.minX + rect.width * progress, y: rect.minY + attachmentInset)
        case .left: return CGPoint(x: rect.minX + attachmentInset, y: rect.maxY - rect.height * progress)
        case .right: return CGPoint(x: rect.maxX - attachmentInset, y: rect.maxY - rect.height * progress)
        }
    }
}
