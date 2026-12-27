import SwiftUI

/// The appearance and motion of one decoration. Controls appear only when the chosen styles use them.
struct DecorationSettingsFields: View {
    @Environment(GlowzyStore.self) private var store
    @Binding var decoration: Decoration
    var behavior: SurfaceBehavior

    private var styles: StyleRegistry { store.styles }

    private var strand: any StrandStyle { styles.strand(for: decoration) }

    private var controls: DecorationControls {
        DecorationControls(decoration: decoration, behavior: behavior, styles: styles)
    }

    // A setting can name a style this build lacks. Each picker then selects the style that is actually drawn.
    private var ornamentSelection: Binding<OrnamentStyleID> {
        Binding(
            get: { styles.ornament(for: decoration.ornamentStyle)?.id ?? .off },
            set: { decoration.ornamentStyle = $0 })
    }

    private var strandSelection: Binding<StrandStyleID> {
        Binding(
            get: { styles.strands[decoration.strandStyle].id },
            set: { decoration.strandStyle = $0 })
    }

    private var strandShapeSelection: Binding<StrandShapeID> {
        Binding(
            get: { styles.strandShapes[decoration.strandShape].id },
            set: { decoration.strandShape = $0 })
    }

    private var lightEffectSelection: Binding<LightEffectID> {
        Binding(
            get: { styles.lightEffects[decoration.lightEffect].id },
            set: { decoration.lightEffect = $0 })
    }

    private var strandParameters: Binding<[String: StyleParameterValue]?> {
        $decoration.strandParameters[decoration.strandStyle.rawValue]
    }

    private var ornamentParameters: Binding<[String: StyleParameterValue]?> {
        $decoration.ornamentParameters[decoration.ornamentStyle.rawValue]
    }

    /// One size for the whole garland. The fine-tuning sets the strand and the ornaments apart.
    private var size: Binding<Double> {
        Binding(
            get: { decoration.ornamentStyle == .off ? decoration.strandScale : decoration.ornamentScale },
            set: {
                var updated = decoration
                updated.ornamentScale = $0
                updated.strandScale = $0
                decoration = updated
            })
    }

    private var motion: Binding<MotionPreset?> {
        Binding(
            get: { MotionPreset.matching(decoration) },
            set: { preset in
                var updated = decoration
                preset?.apply(to: &updated)
                decoration = updated
            })
    }

    var body: some View {
        let controls = controls
        Section("Look") {
            TilePicker(
                title: "Strand style",
                options: styles.strands.all.map { style in
                    TileOption(
                        id: style.id, title: style.title,
                        decoration: sample {
                            $0.strandStyle = style.id
                            $0.ornamentStyle = .off
                        })
                }, selection: strandSelection)
            if controls.strandColor {
                ColorPicker("Strand color", selection: $decoration.wireColor.color, supportsOpacity: false)
            }
            StyleParameterFields(parameters: strand.parameters.filter { !$0.isSlider }, stored: strandParameters)
            if controls.strandShape {
                TilePicker(
                    title: "Garland shape",
                    options: styles.strandShapes.all.map { shape in
                        TileOption(
                            id: shape.id, title: shape.title,
                            decoration: sample {
                                $0.strandShape = shape.id
                                $0.ornamentStyle = .off
                            })
                    }, selection: strandShapeSelection)
            }
            TilePicker(
                title: "Ornament",
                options: styles.ornaments.all.map { style in
                    TileOption(
                        id: style.id, title: style.title,
                        decoration: sample {
                            // On a plain wire nothing covers the shape that is being chosen.
                            $0.strandStyle = .wire
                            $0.ornamentStyle = style.id
                        })
                } + [TileOption(id: .off, title: "No ornaments")], selection: ornamentSelection)
            if let ornament = styles.ornament(for: decoration) {
                StyleParameterFields(
                    parameters: ornament.parameters.filter { !$0.isSlider }, stored: ornamentParameters)
            }
            SettingsSlider("Size", value: size, range: Decoration.scaleRange, usual: 1, scale: .size)
        }
        if controls.palette { PaletteSettings(decoration: $decoration) }
        if controls.lightEffect || controls.pointerResponse {
            Section("Light and motion") {
                if controls.lightEffect {
                    Picker("Light", selection: lightEffectSelection) {
                        ForEach(styles.lightEffects.all, id: \.id) { Text($0.title).tag($0.id) }
                    }
                }
                if controls.pointerResponse {
                    Picker("Motion", selection: motion) {
                        ForEach(MotionPreset.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                    }
                    .pickerStyle(.segmented)
                }
            }
        }
    }

    /// The current look at its usual size, changed by one choice and small enough for a tile.
    private func sample(_ change: (inout Decoration) -> Void) -> Decoration {
        var result = Decoration()
        result.palette = decoration.palette
        result.customColors = decoration.customColors
        result.wireColor = decoration.wireColor
        result.strandStyle = decoration.strandStyle
        result.strandParameters = decoration.strandParameters
        result.strandShape = decoration.strandShape
        result.ornamentSpacing = 36
        result.sagAmount = 1.7
        change(&result)
        return result
    }
}

/// The settings most people never need, folded away under the look.
struct FineTuningSection: View {
    @Environment(GlowzyStore.self) private var store
    @AppStorage("showsFineTuning") private var isExpanded = false
    @Binding var decoration: Decoration
    var behavior: SurfaceBehavior

    private var styles: StyleRegistry { store.styles }

    /// The usual look with everything the theme or the user chose above kept as it is.
    private var reset: Decoration {
        var result = Decoration()
        result.palette = decoration.palette
        result.customColors = decoration.customColors
        result.wireColor = decoration.wireColor
        result.strandStyle = decoration.strandStyle
        result.strandShape = decoration.strandShape
        result.ornamentStyle = decoration.ornamentStyle
        result.lightEffect = decoration.lightEffect
        result.ornamentParameters = decoration.ornamentParameters
        result.strandParameters = decoration.strandParameters
        if let theme = styles.theme(matching: decoration) {
            theme.apply(to: &result)
        } else {
            for parameter in styles.strand(for: decoration).parameters where parameter.isSlider {
                result.strandParameters[decoration.strandStyle.rawValue]?[parameter.id.rawValue] = nil
            }
            for parameter in styles.ornament(for: decoration)?.parameters ?? [] where parameter.isSlider {
                result.ornamentParameters[decoration.ornamentStyle.rawValue]?[parameter.id.rawValue] = nil
            }
        }
        return result
    }

    var body: some View {
        let controls = DecorationControls(decoration: decoration, behavior: behavior, styles: styles)
        let usual = Decoration()
        Section {
            DisclosureGroup("Fine-tuning", isExpanded: $isExpanded) {
                VStack(spacing: 14) {
                    if let ornament = styles.ornament(for: decoration) {
                        SettingsSlider(
                            "Ornament size", value: $decoration.ornamentScale, range: Decoration.scaleRange,
                            usual: usual.ornamentScale, scale: .size)
                        StyleParameterFields(
                            parameters: ornament.parameters.filter(\.isSlider),
                            stored: $decoration.ornamentParameters[decoration.ornamentStyle.rawValue])
                        SettingsSlider(
                            "Strand size", value: $decoration.strandScale, range: Decoration.scaleRange,
                            usual: usual.strandScale, scale: .size)
                    }
                    StyleParameterFields(
                        parameters: styles.strand(for: decoration).parameters.filter(\.isSlider),
                        stored: $decoration.strandParameters[decoration.strandStyle.rawValue])
                    if controls.sag {
                        SettingsSlider(
                            "Sag", value: $decoration.sagAmount, range: Decoration.sagAmountRange,
                            usual: usual.sagAmount)
                    }
                    if controls.ornamentSpacing {
                        SettingsSlider(
                            "Ornament spacing", value: $decoration.ornamentSpacing,
                            range: Decoration.ornamentSpacingRange, usual: usual.ornamentSpacing,
                            scale: SliderScale("Closer", "Wider"))
                    }
                    if controls.brightness {
                        SettingsSlider(
                            "Brightness", value: $decoration.brightness, range: Decoration.brightnessRange,
                            usual: usual.brightness, scale: SliderScale("Dim", "Bright"))
                    }
                    if controls.speed {
                        SettingsSlider(
                            "Speed", value: $decoration.speed, range: Decoration.speedRange, usual: usual.speed,
                            scale: SliderScale("Slow", "Fast"))
                    }
                    if controls.pointerResponse {
                        SettingsSlider(
                            "Pointer response", value: $decoration.reaction, range: Decoration.reactionRange,
                            usual: usual.reaction, scale: SliderScale("Weak", "Strong"))
                    }
                    if controls.suspensionStiffness {
                        SettingsSlider(
                            "Ornament string stiffness", value: $decoration.suspensionStiffness,
                            range: Decoration.stiffnessRange, usual: usual.suspensionStiffness, scale: .stiffness)
                    }
                    if controls.strandStiffness {
                        SettingsSlider(
                            "Strand stiffness", value: $decoration.cableStiffness, range: Decoration.stiffnessRange,
                            usual: usual.cableStiffness, scale: .stiffness)
                    }
                    HStack {
                        Spacer()
                        Button("Reset Fine-Tuning") { decoration = reset }
                            .disabled(reset == decoration)
                    }
                }
                .padding(.top, 12)
            }
        }
    }
}

/// The palette menu, grouped as registered, and the custom colors.
private struct PaletteSettings: View {
    @Environment(GlowzyStore.self) private var store
    @Binding var decoration: Decoration

    private var styles: StyleRegistry { store.styles }

    private var selection: Binding<PaletteID> {
        Binding(
            get: {
                let id = decoration.palette
                return id == .custom ? id : styles.palettes[id].id
            },
            set: { decoration.palette = $0 })
    }

    /// Groups in the order their first palette was registered.
    private var groups: [PaletteGroup] {
        var seen = Set<String>()
        return styles.palettes.all.map(\.group).filter { seen.insert($0.id).inserted }
    }

    var body: some View {
        Section("Colors") {
            Picker("Palette", selection: selection) {
                ForEach(groups) { group in
                    Section {
                        ForEach(styles.palettes.all.filter { $0.group.id == group.id }, id: \.id) {
                            paletteLabel($0.title, colors: $0.colors).tag($0.id)
                        }
                    } header: {
                        if let title = group.title { Text(title) }
                    }
                }
                Section {
                    paletteLabel("Custom palette", colors: decoration.customColors).tag(PaletteID.custom)
                }
            }
            if decoration.palette == .custom {
                LabeledContent {
                    HStack(spacing: 10) {
                        ColorPicker("Main color", selection: $decoration.customColors[0].color, supportsOpacity: false)
                        ColorPicker(
                            "Secondary color", selection: $decoration.customColors[1].color, supportsOpacity: false)
                        ColorPicker(
                            "Accent color", selection: $decoration.customColors[2].color, supportsOpacity: false)
                    }
                    .labelsHidden()
                } label: {
                    Text("Your colors")
                    Text("Shared by every place that uses the custom palette.")
                }
            } else {
                Button("Customize These Colors…") {
                    var updated = decoration
                    updated.customColors = Array(
                        styles.colors(for: updated).prefix(Decoration.customColorCount))
                    updated.palette = .custom
                    decoration = updated
                }
            }
        }
    }

    private func paletteLabel(_ title: LocalizedStringResource, colors: [OrnamentColor]) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(nsImage: Self.swatch(colors))
        }
        .labelStyle(.titleAndIcon)
    }

    /// The colors as a row of dots, which menus can show next to a title.
    private static func swatch(_ colors: [OrnamentColor]) -> NSImage {
        let diameter: CGFloat = 11
        let step = diameter + 2
        let slots = 4
        let image = NSImage(size: NSSize(width: step * CGFloat(slots), height: diameter), flipped: false) { _ in
            for (index, color) in colors.prefix(slots).enumerated() {
                let dot = NSBezierPath(
                    ovalIn: CGRect(x: CGFloat(index) * step, y: 0, width: diameter, height: diameter)
                        .insetBy(dx: 0.5, dy: 0.5))
                color.nsColor.setFill()
                dot.fill()
                NSColor.gray.withAlphaComponent(0.6).setStroke()
                dot.lineWidth = 0.5
                dot.stroke()
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}
