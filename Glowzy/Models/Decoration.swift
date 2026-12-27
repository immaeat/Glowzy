import Foundation

/// Stores the appearance and motion settings shared by the preview and overlays.
nonisolated struct Decoration: Codable, Hashable {
    static let defaultOrnamentSpacing = 32.0
    static let ornamentSpacingRange = 16.0...96.0
    static let scaleRange = 0.5...2.0
    static let brightnessRange = 0.1...2.0
    static let speedRange = 0.1...8.0
    static let reactionRange = 0.0...1.0
    static let stiffnessRange = 0.25...2.0
    static let sagAmountRange = 0.0...2.0
    static let customColorCount = 3
    static let defaultCustomColors = [0xCB2634, 0xE8BA52, 0x237346].map { OrnamentColor(hex: $0) }

    private static let defaults = Self()

    var palette: PaletteID = .festive
    var lightEffect: LightEffectID = .twinkle
    var ornamentSpacing = Self.defaultOrnamentSpacing
    /// The size of the ornaments with their strings.
    var ornamentScale: Double = 1
    /// The size of the strand: the thickness of a wire, the length of foil strips.
    var strandScale: Double = 1
    var brightness: Double = 0.8
    var speed: Double = 0.6
    var reaction: Double = 0.65
    var suspensionStiffness: Double = 1
    var cableStiffness: Double = 1
    var customColors = Self.defaultCustomColors
    var wireColor = OrnamentColor(hex: 0x000000)
    var ornamentStyle: OrnamentStyleID = .drop
    var strandStyle: StrandStyleID = .wire
    var strandShape: StrandShapeID = .scalloped
    var sagAmount: Double = 1
    /// Parameter values of ornament styles, keyed by style identifier, then by parameter identifier.
    var ornamentParameters: [String: [String: StyleParameterValue]] = [:]
    /// Parameter values of strand styles, keyed by style identifier, then by parameter identifier.
    var strandParameters: [String: [String: StyleParameterValue]] = [:]

    var ornamentParameterValues: StyleParameterValues {
        StyleParameterValues(stored: ornamentParameters[ornamentStyle.rawValue] ?? [:])
    }

    var strandParameterValues: StyleParameterValues {
        StyleParameterValues(stored: strandParameters[strandStyle.rawValue] ?? [:])
    }

    var brightnessBoost: Double { max(0, brightness - 1) }

    /// Fills missing swatches from the default custom colors and discards extra swatches.
    static func sanitizedCustomColors(_ colors: [OrnamentColor]) -> [OrnamentColor] {
        (0..<customColorCount).map { index in
            colors.indices.contains(index) ? colors[index].sanitized() : defaults.customColors[index]
        }
    }

    /// Brings every value into the range its control offers.
    func sanitized() -> Self {
        let defaults = Self.defaults
        var result = self
        result.ornamentSpacing = ornamentSpacing.clamped(
            to: Self.ornamentSpacingRange, fallback: defaults.ornamentSpacing)
        result.ornamentScale = ornamentScale.clamped(to: Self.scaleRange, fallback: defaults.ornamentScale)
        result.strandScale = strandScale.clamped(to: Self.scaleRange, fallback: defaults.strandScale)
        result.brightness = brightness.clamped(to: Self.brightnessRange, fallback: defaults.brightness)
        result.speed = speed.clamped(to: Self.speedRange, fallback: defaults.speed)
        result.reaction = reaction.clamped(to: Self.reactionRange, fallback: defaults.reaction)
        result.suspensionStiffness = suspensionStiffness.clamped(
            to: Self.stiffnessRange, fallback: defaults.suspensionStiffness)
        result.cableStiffness = cableStiffness.clamped(to: Self.stiffnessRange, fallback: defaults.cableStiffness)
        result.sagAmount = sagAmount.clamped(to: Self.sagAmountRange, fallback: defaults.sagAmount)
        result.wireColor = wireColor.sanitized()
        result.customColors = Self.sanitizedCustomColors(customColors)
        return result
    }

    init() {}

    private enum CodingKeys: String, CodingKey {
        case palette, strandScale, brightness, speed, reaction
        case customColors, wireColor, strandStyle, sagAmount
        case suspensionStiffness, cableStiffness, ornamentParameters, strandParameters
        // The stored keys keep their original names.
        case ornamentSpacing = "bulbSpacing"
        case ornamentScale = "scale"
        case lightEffect = "pattern"
        case ornamentStyle = "bulbShape"
        case strandShape = "garlandShape"
    }

    /// Supplies the current defaults for fields that older settings files lack.
    init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        palette = try values.decodeIfPresent(PaletteID.self, forKey: .palette) ?? palette
        lightEffect = try values.decodeIfPresent(LightEffectID.self, forKey: .lightEffect) ?? lightEffect
        ornamentSpacing = try values.decodeIfPresent(Double.self, forKey: .ornamentSpacing) ?? ornamentSpacing
        ornamentScale = try values.decodeIfPresent(Double.self, forKey: .ornamentScale) ?? ornamentScale
        // One size used to cover both, so older files keep their look.
        strandScale = try values.decodeIfPresent(Double.self, forKey: .strandScale) ?? ornamentScale
        brightness = try values.decodeIfPresent(Double.self, forKey: .brightness) ?? brightness
        speed = try values.decodeIfPresent(Double.self, forKey: .speed) ?? speed
        reaction = try values.decodeIfPresent(Double.self, forKey: .reaction) ?? reaction
        suspensionStiffness =
            try values.decodeIfPresent(Double.self, forKey: .suspensionStiffness) ?? suspensionStiffness
        cableStiffness = try values.decodeIfPresent(Double.self, forKey: .cableStiffness) ?? cableStiffness
        customColors = try values.decodeIfPresent([OrnamentColor].self, forKey: .customColors) ?? customColors
        wireColor = try values.decodeIfPresent(OrnamentColor.self, forKey: .wireColor) ?? wireColor
        ornamentStyle =
            try values.decodeIfPresent(OrnamentStyleID.self, forKey: .ornamentStyle) ?? ornamentStyle
        strandStyle = try values.decodeIfPresent(StrandStyleID.self, forKey: .strandStyle) ?? strandStyle
        strandShape = try values.decodeIfPresent(StrandShapeID.self, forKey: .strandShape) ?? strandShape
        sagAmount = try values.decodeIfPresent(Double.self, forKey: .sagAmount) ?? sagAmount
        ornamentParameters = Self.decodeParameters(values, forKey: .ornamentParameters)
        strandParameters = Self.decodeParameters(values, forKey: .strandParameters)
    }

    /// A malformed parameter is dropped instead of failing the whole settings file.
    private static func decodeParameters(
        _ values: KeyedDecodingContainer<CodingKeys>, forKey key: CodingKeys
    ) -> [String: [String: StyleParameterValue]] {
        (try? values.decodeIfPresent([String: [String: LenientValue]].self, forKey: key))?
            .mapValues { $0.compactMapValues(\.value) } ?? [:]
    }

    private struct LenientValue: Decodable {
        let value: StyleParameterValue?

        init(from decoder: Decoder) throws {
            value = try? StyleParameterValue(from: decoder)
        }
    }
}
