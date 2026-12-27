# Creating a style

Styles live in [Glowzy/Styles](../Glowzy/Styles) and are registered in
[BuiltInStyles.swift](../Glowzy/Styles/BuiltInStyles.swift). Add an implementation and one line to the matching list:
the style appears in the settings, the preview and on the desktop.

| To add | Type | List |
| --- | --- | --- |
| A bulb or another pendant | `OrnamentStyle` and `OrnamentVisual` | `builtInOrnaments` |
| A strand | `StrandStyle` and `StrandVisual` | `builtInStrands` |
| The way a strand sags | `StrandShape` | `builtInStrandShapes` |
| A palette | `Palette` | `Palette.builtIn` in [Palettes.swift](../Glowzy/Styles/Palettes.swift) |
| A light effect | `LightEffect` | `builtInLightEffects` |
| A theme | `DecorationTheme` | `builtInThemes` |

Every style needs a unique ID and a title. The ID is saved in the user's settings, so it never changes after a release.
When settings name a style that a build does not have, the default is drawn and the saved ID is kept.
[StyleRegistryContractTests](../GlowzyTests/StyleRegistryContractTests.swift) check all registered styles.

A garland at rest is drawn 20 times per second, or 15 in Low Power Mode, so keep a style's own animation slow. While
something pushes or carries the garland, it is drawn at the rate of the display, up to 120 times per second: keep the work
of each frame small and do not create nodes in it.

## A new bulb outline

[GlassBulbStyle.swift](../Glowzy/Styles/GlassBulbStyle.swift) draws a glass bulb from any outline on a 64 × 80 canvas,
with the glow and the string included. The width, highlight, fitting and string length can be changed.
To hang the glass right on the string, as the star does, set `fitting` to nil and `stringEnd` to the point it hangs from.

```swift
GlassBulbStyle(
    id: OrnamentStyleID(rawValue: "diamond"), title: "Diamond",
    outline: {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 32, y: 58))
        path.addLine(to: CGPoint(x: 54, y: 32))
        path.addLine(to: CGPoint(x: 32, y: 8))
        path.addLine(to: CGPoint(x: 10, y: 32))
        path.closeSubpath()
        return path
    }()
)
```

## Your own pendant

For a flag, a candle or anything else, implement `OrnamentStyle` and `OrnamentVisual` from
[OrnamentStyle.swift](../Glowzy/Styles/OrnamentStyle.swift). The engine takes care of swinging and pointer collisions.

- `OrnamentMetrics` sets the size, the center offset, the contact circle and the visible radius. Optional values are
  `suspensionLength`, `suspension` (`.string(width:)` or `.hidden`) and `minimumSpacing` for wide figures.
- `usesPalette`, `usesLight` and `isAnimated` decide which settings are shown. Turn `usesLight` off for a pendant that
  does not shine, such as a paper flag.
- `makeVisual()` returns new nodes every time.
- `configure` is called on creation and when the color or brightness changes.
- `update(_:)` receives an `OrnamentFrame` on every frame: time, `delta`, index, light intensity, impact, angle,
  palette, opacity and a temporary color. Skip it if the pendant does not change. Time stands still on pause and with
  Reduce Motion, so base animation on `time` and `delta`.
- Draw reusable textures with `DecorationTextures.texture(key:size:draw:)`. The key must include everything that affects
  the picture.

To alternate several pendants on one strand, wrap them in `AlternatingOrnamentStyle`:

```swift
AlternatingOrnamentStyle(
    id: OrnamentStyleID(rawValue: "mix"), title: "Stars and baubles",
    styles: [
        GlassBulbStyle(id: .star, title: "Star", outline: GlassBulbStyle.star),
        GlassBulbStyle(id: .round, title: "Round", outline: GlassBulbStyle.round),
    ]
)
```

## A new strand

Implement `StrandStyle` and `StrandVisual` from [StrandStyle.swift](../Glowzy/Styles/StrandStyle.swift). The engine
calculates the physics and the fastenings. `TinselStrandVisual` in
[TinselStrandStyle.swift](../Glowzy/Styles/TinselStrandStyle.swift) is a good example: it covers the ready-made
`WireStrandVisual` with sprites that share cached artwork, so a swinging strand only moves nodes.

- `attach(to:)` adds nodes. Create them once and reuse them.
- `configure(_:)` receives a `StrandAppearance`: strand color, palette, brightness and scale.
- `update(_:)` receives a [StrandPath](../Glowzy/Styles/StrandPath.swift): points, fastenings, length, and
  `sample(at:)` and `samples(spacing:)` with a tangent and a normal, enough to place flags or bristles.
- `animate(_:)` runs on every frame, after `update`. Change colors and opacity here, or move small parts around their
  places on the path, as tinsel does with its tufts. Use `elapsed` and `surfaceVelocity` for such motion, and return
  everything to its place when `allowsMotion` is false. Optional.
- `physics` sets the weight, air resistance and inner friction of an elastic strand relative to a wire. Optional.
- `outset` and `contactRadius` are in points before scaling. Leave some room in `outset`.
- `usesStrandColor`, `usesPalette`, `isAnimated` and `isElastic` decide which settings are shown and whether the strand
  springs.

Check the strand straight and in arcs, with pendants and without them.

## Palettes, shapes and light

A palette is plain data:

```swift
Palette(id: PaletteID(rawValue: "ocean"), title: "Ocean", group: .modern, hex: [0x0B6E99, 0x7FD6E0])
```

`StrandShape` sets the depth between two fastenings as a share of the sag setting, and the distance between fastenings
with `maximumSectionLength`. `LightEffect` returns the brightness of every pendant from 0 to 1 and, if needed, a temporary
color. See [StrandShapes.swift](../Glowzy/Styles/StrandShapes.swift) and
[LightEffects.swift](../Glowzy/Styles/LightEffects.swift).

## Style parameters

A pendant or a strand can offer its own slider, switch or color. The settings window builds the controls: switches and
colors appear under **Look**, sliders under **Fine-tuning**. The values are stored for each style separately. Declare
the parameters, list them in `parameters` and read them in `applying(_:)`:

```swift
struct TinselStrandStyle: StrandStyle {
    static let density = StyleParameter.slider("density", title: "Tinsel density", range: 0.5...1.6, defaultValue: 1)
    var density: CGFloat = 1

    var parameters: [StyleParameter] { [Self.density] }

    func applying(_ values: StyleParameterValues) -> any StrandStyle {
        var result = self
        result.density = values.number(Self.density)
        return result
    }
    // ...
}
```

`StyleParameterValues` always returns a value of the right type within the range, so damaged settings cannot break a
style. The visual is created again after a change, so metrics and flags may depend on parameters too. Do not add a
parameter that only makes the style larger: **Strand size** and **Ornament size** already do that for every style.

## Themes

A theme is a ready-made look: strand, pendants, palette, light, shape, strand color and parameter values. It needs no
code, only a description. Choosing it writes its values into the decoration.

```swift
DecorationTheme(
    id: ThemeID(rawValue: "newYearTinsel"), title: "New Year tinsel", strandStyle: .tinsel,
    ornamentStyle: .round, palette: .classic, lightEffect: .twinkle, strandColor: OrnamentColor(hex: 0xD9A93F))
```

To set style parameters too, pass `strandParameters` or `ornamentParameters`, for example
`[TinselStrandStyle.density.id.rawValue: .number(1.3)]`.

[NewYear](../Glowzy/Themes/NewYear) combines built-in styles only. [Valentine](../Glowzy/Themes/Valentine) is a complete
holiday: an animated heart with a parameter, its own light effect, palette and theme.

# Adding a surface

Windows, the Dock and the menu bar implement [SurfaceProvider](../Glowzy/Surfaces/SurfaceProvider.swift). To decorate
something else, implement the protocol and add the provider to
[BuiltInSurfaces.swift](../Glowzy/Surfaces/BuiltInSurfaces.swift). The sidebar, settings, preview and overlays are built
from its description. The shortest example is
[MenuBarSurfaceProvider](../Glowzy/Surfaces/MenuBar/MenuBarSurfaceProvider.swift).

- `descriptor` holds the ID, title, symbol, texts and required permissions.
- `targets(in:)` returns the frame on every display, the edge, the window level and what covers it. Do not read the
  system here.
- `update(context:event:onChange:)` reads the system. `.geometry` arrives at the display rate, so run slow requests
  asynchronously, for example with [SingleFlightRead](../Glowzy/Surfaces/SingleFlightRead.swift).
- `reset()` cancels reads and forgets the results.
- `backdrop` chooses what the preview draws behind the strand: a menu bar, a plate, a window or nothing.
- `previewGeometry(in:targets:)` is needed when the preview differs from a plain top edge.
- [SurfaceBehavior](../Glowzy/Models/Surface.swift) describes the physics: whether the strand springs and may sag, and
  how much room to leave for obstacles it goes around.
