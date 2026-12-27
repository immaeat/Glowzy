import Foundation

/// A named set of colors. Ornaments take the colors in order and repeat them.
struct Palette {
    var id: PaletteID
    var title: LocalizedStringResource
    var group: PaletteGroup
    var colors: [OrnamentColor]

    init(id: PaletteID, title: LocalizedStringResource, group: PaletteGroup, hex: [UInt32]) {
        self.id = id
        self.title = title
        self.group = group
        colors = hex.map { OrnamentColor(hex: $0) }
    }
}

/// A section of the palette menu. Palettes with the same group identifier are listed together.
struct PaletteGroup: Identifiable {
    var id: String
    var title: LocalizedStringResource?

    static let classic = Self(id: "classic", title: "Classic and cozy")
    static let modern = Self(id: "modern", title: "Modern elegance")
    static let bold = Self(id: "bold", title: "Bold and unusual")
    static let other = Self(id: "other")
}

extension Palette {
    static let builtIn: [Palette] = [
        Palette(
            id: .festive, title: "Multicolored lights", group: .classic,
            hex: [0xFF626B, 0xFFD569, 0x58D58C, 0x6B9FFF]),
        Palette(
            id: .classic, title: "Red, gold and green", group: .classic, hex: [0xCB2634, 0xE8BA52, 0x237346]),
        Palette(id: .snow, title: "White and silver", group: .classic, hex: [0xF5F5F0, 0xBFC8D3, 0xBFC8D3]),
        Palette(id: .burgundy, title: "Burgundy and champagne", group: .classic, hex: [0x792A40, 0xE8D5AF, 0xE8D5AF]),
        Palette(id: .emerald, title: "Emerald and gold", group: .modern, hex: [0x126448, 0xDDB34F, 0xDDB34F]),
        Palette(
            id: .winter, title: "Blue, silver and white", group: .modern, hex: [0x245CB0, 0xBFC8D3, 0xF5F5F0]),
        Palette(
            id: .blush, title: "Powder pink, gray and pearl", group: .modern,
            hex: [0xDCAEB9, 0x92939D, 0xF1E8DF]),
        Palette(
            id: .chocolate, title: "Chocolate, caramel and gold", group: .bold,
            hex: [0x583827, 0xC58B51, 0xE8BA52]),
        Palette(
            id: .violet, title: "Purple, lilac and silver", group: .bold,
            hex: [0x723F99, 0xB799D6, 0xBFC8D3]),
        Palette(id: .artDeco, title: "Black, white and gold", group: .bold, hex: [0x242429, 0xF5F5F0, 0xE8BA52]),
        Palette(id: .golden, title: "Warm gold", group: .other, hex: [0xFFC252, 0xFFEAB3, 0xF07A33]),
    ]
}
