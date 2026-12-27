import AppKit

/// The state of one ornament at one animation frame.
struct LightSample {
    /// Animation time in seconds, scaled by the speed setting.
    var time: Double
    /// An angle in radians that advances with time and differs between neighbors.
    var phase: Double
    /// Position of the ornament along the strand, starting at 0.
    var index: Int
}

/// Describes how the ornaments shine over time.
@MainActor
protocol LightEffect {
    var id: LightEffectID { get }
    var title: LocalizedStringResource { get }
    /// Light strength from 0 to 1, before the brightness setting.
    func intensity(for sample: LightSample) -> Double
    /// A color that temporarily tints the ornament, or nil to keep its own color. The palette is never empty.
    func tint(for sample: LightSample, palette: [NSColor]) -> NSColor?
}

extension LightEffect {
    func tint(for sample: LightSample, palette: [NSColor]) -> NSColor? { nil }
}

struct SteadyLightEffect: LightEffect {
    let id = LightEffectID.steady
    let title: LocalizedStringResource = "Steady light"

    func intensity(for sample: LightSample) -> Double { 0.8 }
}

struct TwinkleLightEffect: LightEffect {
    let id = LightEffectID.twinkle
    let title: LocalizedStringResource = "Soft twinkle"

    func intensity(for sample: LightSample) -> Double {
        0.55 + 0.35 * (sin(sample.phase) * sin(sample.phase * 0.63) + 1) / 2
    }
}

struct WaveLightEffect: LightEffect {
    let id = LightEffectID.wave
    let title: LocalizedStringResource = "Color wave"

    func intensity(for sample: LightSample) -> Double {
        0.55 + 0.4 * (sin(sample.phase - Double(sample.index) * 0.4) + 1) / 2
    }

    func tint(for sample: LightSample, palette: [NSColor]) -> NSColor? {
        let progress = sample.time * 0.4 + Double(sample.index) / 3
        let index = Int(progress) % palette.count
        return palette[index].blended(
            withFraction: progress - floor(progress), of: palette[(index + 1) % palette.count])
            ?? palette[index]
    }
}

struct ChaseLightEffect: LightEffect {
    let id = LightEffectID.chase
    let title: LocalizedStringResource = "Chasing light"

    func intensity(for sample: LightSample) -> Double {
        0.35 + 0.6 * pow((sin(sample.phase - Double(sample.index)) + 1) / 2, 3)
    }
}
