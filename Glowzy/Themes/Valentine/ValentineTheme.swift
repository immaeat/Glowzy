import Foundation

// Example: a holiday theme with its own light effect and palette.

extension StyleID where Tag == LightEffectTag {
    static var heartbeat: Self { Self(rawValue: "heartbeat") }
}

extension StyleID where Tag == PaletteTag {
    static var valentine: Self { Self(rawValue: "valentine") }
}

extension StyleID where Tag == ThemeTag {
    static var valentine: Self { Self(rawValue: "valentine") }
}

/// Two quick beats, then a pause.
struct HeartbeatLightEffect: LightEffect {
    let id = LightEffectID.heartbeat
    let title: LocalizedStringResource = "Heartbeat"

    /// The strength of the beat from 0 to 1. Neighbors beat slightly later, so a ripple runs along the strand.
    static func pulse(at time: Double, index: Int) -> Double {
        let period = 1.2
        let beat = (time - Double(index) * 0.06).truncatingRemainder(dividingBy: period)
        let position = beat < 0 ? beat + period : beat
        func bump(_ center: Double, _ width: Double) -> Double { exp(-pow((position - center) / width, 2)) }
        return min(1, max(bump(0.1, 0.06), 0.7 * bump(0.35, 0.07)))
    }

    func intensity(for sample: LightSample) -> Double {
        0.45 + 0.55 * Self.pulse(at: sample.time, index: sample.index)
    }
}

extension PaletteGroup {
    static let holidays = Self(id: "holidays", title: "Holidays")
}

extension Palette {
    static let valentine = Palette(
        id: .valentine, title: "Scarlet, pink and pearl", group: .holidays, hex: [0xE0245E, 0xFF8FAB, 0xFFE3EA])
}

extension DecorationTheme {
    static let valentine = DecorationTheme(
        id: .valentine, title: "Valentine's Day", strandStyle: .wire, ornamentStyle: .heart,
        palette: .valentine, lightEffect: .heartbeat, strandColor: OrnamentColor(hex: 0x8C1C3A), ornamentSpacing: 40)
}
