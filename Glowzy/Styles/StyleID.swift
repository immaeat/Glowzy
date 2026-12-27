/// A stable identifier of a registered style, stored in the settings file as a plain string.
///
/// The tag keeps identifiers of different style families apart at compile time. Declare your own
/// identifier next to the style: `static let candle = Self(rawValue: "candle")`.
nonisolated struct StyleID<Tag>: RawRepresentable, Codable, Hashable {
    let rawValue: String
}

nonisolated enum OrnamentTag {}
nonisolated enum StrandTag {}
nonisolated enum StrandShapeTag {}
nonisolated enum PaletteTag {}
nonisolated enum LightEffectTag {}

typealias OrnamentStyleID = StyleID<OrnamentTag>
typealias StrandStyleID = StyleID<StrandTag>
typealias StrandShapeID = StyleID<StrandShapeTag>
typealias PaletteID = StyleID<PaletteTag>
typealias LightEffectID = StyleID<LightEffectTag>

// Built-in identifiers. Their raw values are part of the settings format and must not change.

nonisolated extension StyleID where Tag == OrnamentTag {
    static var drop: Self { Self(rawValue: "drop") }
    static var round: Self { Self(rawValue: "round") }
    static var star: Self { Self(rawValue: "star") }
    /// Draws the strand alone. No style can be registered under this identifier.
    static var off: Self { Self(rawValue: "none") }
}

nonisolated extension StyleID where Tag == StrandTag {
    static var wire: Self { Self(rawValue: "wire") }
    static var tinsel: Self { Self(rawValue: "tinsel") }
}

nonisolated extension StyleID where Tag == StrandShapeTag {
    static var scalloped: Self { Self(rawValue: "scalloped") }
    static var straight: Self { Self(rawValue: "straight") }
}

nonisolated extension StyleID where Tag == PaletteTag {
    static var festive: Self { Self(rawValue: "festive") }
    static var classic: Self { Self(rawValue: "classic") }
    static var snow: Self { Self(rawValue: "snow") }
    static var burgundy: Self { Self(rawValue: "burgundy") }
    static var emerald: Self { Self(rawValue: "emerald") }
    static var winter: Self { Self(rawValue: "winter") }
    static var blush: Self { Self(rawValue: "blush") }
    static var chocolate: Self { Self(rawValue: "chocolate") }
    static var violet: Self { Self(rawValue: "violet") }
    static var artDeco: Self { Self(rawValue: "artDeco") }
    static var golden: Self { Self(rawValue: "golden") }
    /// The user's own colors, stored in the settings. No palette can be registered under this identifier.
    static var custom: Self { Self(rawValue: "custom") }
}

nonisolated extension StyleID where Tag == LightEffectTag {
    static var steady: Self { Self(rawValue: "steady") }
    static var twinkle: Self { Self(rawValue: "twinkle") }
    static var wave: Self { Self(rawValue: "wave") }
    static var chase: Self { Self(rawValue: "chase") }
}
