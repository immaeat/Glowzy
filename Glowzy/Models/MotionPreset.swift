import Foundation

/// How lively a decoration moves: one choice instead of the pointer response and the two stiffness settings.
nonisolated enum MotionPreset: CaseIterable {
    case calm
    case natural
    case lively

    var title: LocalizedStringResource {
        switch self {
        case .calm: "Calm"
        case .natural: "Natural"
        case .lively: "Lively"
        }
    }

    private var values: (reaction: Double, suspension: Double, cable: Double) {
        let defaults = Decoration()
        return switch self {
        case .calm: (0.25, 1.6, 1.6)
        case .natural: (defaults.reaction, defaults.suspensionStiffness, defaults.cableStiffness)
        case .lively: (1, 0.6, 0.6)
        }
    }

    func apply(to decoration: inout Decoration) {
        (decoration.reaction, decoration.suspensionStiffness, decoration.cableStiffness) = values
    }

    /// The preset the decoration follows. Nil when its motion is set by hand.
    static func matching(_ decoration: Decoration) -> Self? {
        allCases.first {
            var preset = decoration
            $0.apply(to: &preset)
            return preset == decoration
        }
    }
}
