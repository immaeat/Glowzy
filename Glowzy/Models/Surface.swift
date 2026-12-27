import CoreGraphics

/// A stable identifier of a decoratable surface, stored in the settings file as a plain string.
nonisolated struct SurfaceID: RawRepresentable, Codable, Hashable {
    let rawValue: String

    // The raw values of the built-in surfaces are part of the settings format and must not change.
    static let window = Self(rawValue: "window")
    static let menuBar = Self(rawValue: "menuBar")
    static let dock = Self(rawValue: "dock")
}

/// How the engine treats a strand on one kind of surface. The defaults describe a free edge.
nonisolated struct SurfaceBehavior: Equatable {
    /// The strand and its ornaments sway, spring when pushed and follow the stiffness settings.
    /// A surface that shapes the strand itself turns this off.
    var swings = true
    /// Whether the strand may hang between fastenings.
    var allowsSag = true
    /// The overlay slides under a resting pointer, so pointer movement is measured on screen.
    var movesUnderPointer = false
    /// Raises a strand on a top edge when the surface is too low for the ornaments to fit above the screen edge.
    var keepsOrnamentsAboveBottom = false
    /// How far obstacles can reach out of the surface, measured from its inner edge. The overlay reserves this room.
    var obstacleReach: CGFloat = 0
}

/// The side of a surface that a strand is fastened to.
nonisolated enum AttachmentEdge: CaseIterable {
    case top
    case bottom
    case left
    case right

    var isHorizontal: Bool { self == .top || self == .bottom }
}
