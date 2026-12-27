import Foundation

// Example: themes assembled from built-in styles only. A theme needs no code beyond this description.

extension StyleID where Tag == ThemeTag {
    static var classicGarland: Self { Self(rawValue: "classicGarland") }
    static var newYearTinsel: Self { Self(rawValue: "newYearTinsel") }
    static var frostyStars: Self { Self(rawValue: "frostyStars") }
    static var silverFrost: Self { Self(rawValue: "silverFrost") }
    static var emeraldTinsel: Self { Self(rawValue: "emeraldTinsel") }
    static var cozyGold: Self { Self(rawValue: "cozyGold") }
    static var artDeco: Self { Self(rawValue: "artDeco") }
}

extension DecorationTheme {
    /// The look of a new decoration.
    static let classicGarland = DecorationTheme(
        id: .classicGarland, title: "Classic garland", strandStyle: .wire, ornamentStyle: .drop,
        palette: .festive, lightEffect: .twinkle, strandColor: OrnamentColor(hex: 0x000000))

    /// Fluffy golden tinsel with round red, gold and green bulbs.
    static let newYearTinsel = DecorationTheme(
        id: .newYearTinsel, title: "New Year tinsel", strandStyle: .tinsel, ornamentStyle: .round,
        palette: .classic, lightEffect: .twinkle, strandColor: OrnamentColor(hex: 0xD9A93F), ornamentSpacing: 44)

    /// Blue, silver and white stars with a wave of light.
    static let frostyStars = DecorationTheme(
        id: .frostyStars, title: "Frosty stars", strandStyle: .wire, ornamentStyle: .star,
        palette: .winter, lightEffect: .wave, strandColor: OrnamentColor(hex: 0x6F86A8), ornamentSpacing: 36)

    /// Silver tinsel with white and silver baubles.
    static let silverFrost = DecorationTheme(
        id: .silverFrost, title: "Silver frost", strandStyle: .tinsel, ornamentStyle: .round,
        palette: .snow, lightEffect: .twinkle, strandColor: OrnamentColor(hex: 0xBFC8D3), ornamentSpacing: 44)

    /// Green tinsel with emerald and gold drops.
    static let emeraldTinsel = DecorationTheme(
        id: .emeraldTinsel, title: "Emerald tinsel", strandStyle: .tinsel, ornamentStyle: .drop,
        palette: .emerald, lightEffect: .twinkle, strandColor: OrnamentColor(hex: 0x1F7A55), ornamentSpacing: 44)

    /// Warm bulbs that shine evenly.
    static let cozyGold = DecorationTheme(
        id: .cozyGold, title: "Cozy gold", strandStyle: .wire, ornamentStyle: .round,
        palette: .golden, lightEffect: .steady, strandColor: OrnamentColor(hex: 0x4A3426), ornamentSpacing: 32)

    /// A straight golden line of black, white and gold drops.
    static let artDeco = DecorationTheme(
        id: .artDeco, title: "Art Deco", strandStyle: .wire, ornamentStyle: .drop,
        palette: .artDeco, lightEffect: .chase, strandShape: .straight, strandColor: OrnamentColor(hex: 0xC9A24A),
        ornamentSpacing: 32)
}
