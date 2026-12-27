import CoreGraphics

/// Turns a light effect's strength and the user's settings into sprite opacities.
nonisolated struct OrnamentLighting {
    private let brightness: Double
    private let allowsGlow: Bool

    init(brightnessSetting: Double, brightnessBoost: Double, allowsGlow: Bool) {
        brightness = min(1, brightnessSetting) + 0.15 * brightnessBoost
        self.allowsGlow = allowsGlow
    }

    func bodyAlpha(intensity: Double) -> CGFloat {
        min(1, 0.85 + intensity * brightness * 0.15)
    }

    /// A recent hit makes the glow flare for a moment.
    func glowAlpha(intensity: Double, impact: CGFloat) -> CGFloat {
        allowsGlow ? min(1, (intensity * 0.9 + impact * 0.4) * brightness) : 0
    }
}
