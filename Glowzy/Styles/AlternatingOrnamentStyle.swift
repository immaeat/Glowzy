import Foundation

/// Hangs several kinds of ornaments in turn, for example bauble, star, bauble.
struct AlternatingOrnamentStyle: OrnamentStyle {
    let id: OrnamentStyleID
    let title: LocalizedStringResource
    private(set) var variants: [any OrnamentStyle]

    init(id: OrnamentStyleID, title: LocalizedStringResource, styles: [any OrnamentStyle]) {
        precondition(!styles.isEmpty, "An alternating style needs at least one style.")
        self.id = id
        self.title = title
        variants = styles.flatMap(\.variants)
    }

    var usesPalette: Bool { variants.contains(where: \.usesPalette) }
    var usesLight: Bool { variants.contains(where: \.usesLight) }
    var isAnimated: Bool { variants.contains(where: \.isAnimated) }

    /// The parameters of all variants. Variants that declare the same identifier share its value.
    var parameters: [StyleParameter] {
        var seen = Set<StyleParameterID>()
        return variants.flatMap(\.parameters).filter { seen.insert($0.id).inserted }
    }

    func applying(_ values: StyleParameterValues) -> any OrnamentStyle {
        var result = self
        result.variants = variants.map { $0.applying(values) }
        return result
    }

    // The engine draws the variants. These describe the first one for callers that need a single sample.
    func metrics(brightnessBoost: Double) -> OrnamentMetrics { variants[0].metrics(brightnessBoost: brightnessBoost) }
    func makeVisual() -> any OrnamentVisual { variants[0].makeVisual() }
}
