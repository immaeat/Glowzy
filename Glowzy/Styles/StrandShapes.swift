import Foundation

/// Describes how the strand hangs between two neighboring fastenings.
@MainActor
protocol StrandShape {
    var id: StrandShapeID { get }
    var title: LocalizedStringResource { get }
    /// Whether the sag setting affects this shape.
    var usesSag: Bool { get }
    /// The longest distance between two fastenings in points. Longer edges get more fastenings.
    var maximumSectionLength: CGFloat { get }
    /// The hanging depth as a share of the sag, from 0 to 1.
    /// - Parameter progress: The position between two fastenings, from 0 to 1. Return 0 at both ends.
    func depth(at progress: Double) -> Double
}

extension StrandShape {
    var maximumSectionLength: CGFloat { 320 }
}

struct ScallopedStrandShape: StrandShape {
    let id = StrandShapeID.scalloped
    let title: LocalizedStringResource = "Arcs"
    let usesSag = true

    // The parabola peaks halfway between fastenings at exactly the configured sag.
    func depth(at progress: Double) -> Double { 4 * progress * (1 - progress) }
}

struct StraightStrandShape: StrandShape {
    let id = StrandShapeID.straight
    let title: LocalizedStringResource = "Straight line"
    let usesSag = false

    func depth(at progress: Double) -> Double { 0 }
}
