import CoreGraphics
import Foundation

/// The registration lists. Add one line here to make a new style available in the app.
extension StyleRegistry {
    static let builtInOrnaments: [any OrnamentStyle] = [
        GlassBulbStyle(id: .drop, title: "Drop", outline: GlassBulbStyle.drop),
        GlassBulbStyle(id: .round, title: "Round", outline: GlassBulbStyle.round),
        // A fitting would hide the upper point, so the star hangs right from it.
        GlassBulbStyle(
            id: .star, title: "Star", outline: GlassBulbStyle.star, fitting: nil, stringEnd: 54, suspensionLength: 9),
        HeartOrnamentStyle(),
    ]

    static let builtInStrands: [any StrandStyle] = [WireStrandStyle(), TinselStrandStyle()]

    static let builtInStrandShapes: [any StrandShape] = [ScallopedStrandShape(), StraightStrandShape()]

    static let builtInPalettes = Palette.builtIn + [.valentine]

    static let builtInLightEffects: [any LightEffect] = [
        SteadyLightEffect(), TwinkleLightEffect(), WaveLightEffect(), ChaseLightEffect(), HeartbeatLightEffect(),
    ]

    /// Themes in menu order. The examples live in `Glowzy/Themes/`.
    static let builtInThemes: [DecorationTheme] = [
        .classicGarland, .newYearTinsel, .frostyStars, .silverFrost, .emeraldTinsel, .cozyGold, .artDeco, .valentine,
    ]
}
