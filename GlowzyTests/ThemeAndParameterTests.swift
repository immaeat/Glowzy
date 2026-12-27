import SpriteKit
import XCTest
@testable import Glowzy

@MainActor
final class ThemeAndParameterTests: XCTestCase {
    private let styles = StyleRegistry.standard

    func testThemesNameRegisteredStylesAndMatchAfterApplying() {
        XCTAssertEqual(StyleCollection<ThemeTag, Void>.duplicateIDs(styles.themes.map(\.id)), [])
        for theme in styles.themes {
            let name = theme.id.rawValue
            XCTAssertTrue(styles.strands.contains(theme.strandStyle), name)
            XCTAssertTrue(theme.ornamentStyle == .off || styles.ornaments.contains(theme.ornamentStyle), name)
            XCTAssertTrue(styles.palettes.contains(theme.palette), name)
            XCTAssertTrue(styles.lightEffects.contains(theme.lightEffect), name)
            XCTAssertTrue(styles.strandShapes.contains(theme.strandShape), name)
            let strandParameters = Set(styles.strands[theme.strandStyle].parameters.map(\.id.rawValue))
            XCTAssertTrue(Set(theme.strandParameters.keys).isSubset(of: strandParameters), name)
            let ornamentParameters = Set(
                styles.ornament(for: theme.ornamentStyle)?.parameters.map(\.id.rawValue) ?? [])
            XCTAssertTrue(Set(theme.ornamentParameters.keys).isSubset(of: ornamentParameters), name)

            var decoration = Decoration()
            decoration.ornamentScale = 1.7
            decoration.strandScale = 1.7
            theme.apply(to: &decoration)
            XCTAssertTrue(theme.matches(decoration), name)
            XCTAssertEqual(styles.theme(matching: decoration)?.id, theme.id, name)
            XCTAssertEqual(decoration.ornamentScale, 1.7, "A theme keeps settings it does not set: \(name)")
            XCTAssertEqual(decoration.strandScale, 1.7, name)
            decoration.palette = .custom
            XCTAssertFalse(theme.matches(decoration), name)
        }
        XCTAssertEqual(styles.theme(matching: Decoration())?.id, .classicGarland)
    }

    func testParametersHaveValidDefaultsAndKeepTheStyleIdentifier() {
        let ornaments = styles.ornaments.all.map { ($0.id.rawValue, $0.parameters, $0.applying(.init()).id.rawValue) }
        let strands = styles.strands.all.map { ($0.id.rawValue, $0.parameters, $0.applying(.init()).id.rawValue) }
        for (id, parameters, applied) in ornaments + strands {
            XCTAssertEqual(applied, id)
            XCTAssertEqual(
                StyleCollection<StyleParameterTag, Void>.duplicateIDs(parameters.map(\.id)), [], id)
            for parameter in parameters {
                XCTAssertEqual(parameter.resolve(nil), parameter.defaultValue, id)
                XCTAssertEqual(parameter.resolve(parameter.defaultValue), parameter.defaultValue, id)
            }
        }
    }

    func testParameterValuesAreClampedAndMismatchedKindsFallBack() {
        let slider = TinselStrandStyle.density
        XCTAssertEqual(StyleParameterValues(stored: ["density": .number(9)]).number(slider), 1.6)
        XCTAssertEqual(StyleParameterValues(stored: ["density": .number(.nan)]).number(slider), 1)
        XCTAssertEqual(StyleParameterValues(stored: ["density": .flag(true)]).number(slider), 1)
        XCTAssertFalse(StyleParameterValues(stored: ["colorful": .number(1)]).flag(TinselStrandStyle.colorful))

        var decoration = Decoration()
        decoration.strandStyle = .tinsel
        decoration.strandParameters = ["tinsel": ["density": .number(1.5), "colorful": .flag(true)]]
        let tinsel = styles.strand(for: decoration)
        XCTAssertEqual((tinsel as? TinselStrandStyle)?.density, 1.5)
        XCTAssertTrue(tinsel.usesPalette)
        XCTAssertFalse(tinsel.usesStrandColor)
    }

    func testParametersSurviveSavingAndMalformedValuesAreDropped() throws {
        var decoration = Decoration()
        decoration.ornamentParameters = [
            "heart": ["beats": .flag(false)], "x.bulb": ["tint": .color(.init(hex: 0x123456))],
        ]
        decoration.strandParameters = ["tinsel": ["density": .number(1.25)]]
        let data = try JSONEncoder().encode(decoration)
        XCTAssertEqual(try JSONDecoder().decode(Decoration.self, from: data), decoration)

        let json = #"""
            {"strandParameters":{"tinsel":{"density":1.2,"broken":"text"}},"ornamentParameters":"nonsense"}
            """#
        let decoded = try JSONDecoder().decode(Decoration.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.strandParameters, ["tinsel": ["density": .number(1.2)]])
        XCTAssertEqual(decoded.ornamentParameters, [:])
    }

    func testThemesAndLargestParametersFitTheirRenderBounds() throws {
        var decorations: [Decoration] = styles.themes.map { theme in
            var decoration = Decoration()
            theme.apply(to: &decoration)
            return decoration
        }
        for strand in styles.strands.all where !strand.parameters.isEmpty {
            var decoration = Decoration()
            decoration.strandStyle = strand.id
            decoration.strandParameters[strand.id.rawValue] = largest(strand.parameters)
            decorations.append(decoration)
        }
        for ornament in styles.ornaments.all where !ornament.parameters.isEmpty {
            var decoration = Decoration()
            decoration.ornamentStyle = ornament.id
            decoration.ornamentParameters[ornament.id.rawValue] = largest(ornament.parameters)
            decorations.append(decoration)
        }
        let target = CGRect(x: 0, y: 0, width: 360, height: 90)
        let sizes: [(ornament: Double, strand: Double)] = [(2, 2), (0.5, 2), (2, 0.5)]
        for (decoration, size) in decorations.flatMap({ decoration in sizes.map { (decoration, $0) } }) {
            var placement = Placement(surface: .window)
            placement.decoration = decoration
            placement.decoration.ornamentScale = size.ornament
            placement.decoration.strandScale = size.strand
            placement.decoration.brightness = 2
            let layout = DecorationLayout.arrange(placement, in: target, edge: .top, styles: styles)
            let bounds = DecorationLayout.renderBounds(in: target, arrangement: layout, styles: styles)
            let local = target.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
            let scene = DecorationScene(size: bounds.size, styles: styles)
            let mask = CGRect(origin: .zero, size: bounds.size)
            scene.configure(layout, targetRect: local, visibleRegions: [mask])
            let content = try XCTUnwrap((scene.children.first as? SKCropNode)?.children.first)
            for time in stride(from: 1.0, through: 2.2, by: 0.1) { scene.update(time) }
            let name = "\(decoration.strandStyle.rawValue) \(decoration.ornamentStyle.rawValue) \(size)"
            XCTAssertTrue(mask.contains(content.calculateAccumulatedFrame()), name)
        }
    }

    func testDensityAddsTuftsAndSizeAloneMakesThemLarger() throws {
        func tinsel(density: Double, scale: Double) throws -> (count: Int, tuft: CGFloat) {
            var placement = Placement(surface: .window)
            placement.decoration.strandStyle = .tinsel
            placement.decoration.ornamentStyle = .off
            let target = CGRect(x: 40, y: 40, width: 300, height: 60)
            let layout = DecorationLayout.arrange(placement, in: target, edge: .top, styles: styles)
            let scene = DecorationScene(size: CGSize(width: 400, height: 200), styles: styles)
            scene.configure(layout, targetRect: target, visibleRegions: [scene.frame])

            // Changing the settings of a strand on screen must rebuild it.
            placement.decoration.strandParameters["tinsel"] = ["density": .number(density)]
            placement.decoration.strandScale = scale
            let updated = DecorationLayout.arrange(placement, in: target, edge: .top, styles: styles)
            scene.configure(updated, targetRect: target, visibleRegions: [scene.frame])
            let content = try XCTUnwrap((scene.children.first as? SKCropNode)?.children.first)
            let tufts = content["tinsel"]
            return (tufts.count, try XCTUnwrap(tufts.first as? SKSpriteNode).size.height)
        }
        let sparse = try tinsel(density: 0.5, scale: 1)
        let dense = try tinsel(density: 1.6, scale: 1)
        XCTAssertGreaterThan(dense.count, sparse.count * 2)
        XCTAssertEqual(dense.tuft, sparse.tuft, accuracy: 0.001, "Density keeps the size of the foil")

        let large = try tinsel(density: 1, scale: 2)
        XCTAssertEqual(large.tuft, sparse.tuft * 2, accuracy: 0.001)
    }

    func testStrandAndOrnamentSizesAreIndependent() throws {
        func sizes(ornament: Double, strand: Double) throws -> (pendant: CGFloat, tuft: CGFloat, cable: CGFloat) {
            var placement = Placement(surface: .window)
            styles.themes.first { $0.id == .newYearTinsel }?.apply(to: &placement.decoration)
            placement.decoration.ornamentScale = ornament
            placement.decoration.strandScale = strand
            let target = CGRect(x: 40, y: 80, width: 300, height: 60)
            let layout = DecorationLayout.arrange(placement, in: target, edge: .top, styles: styles)
            let scene = DecorationScene(size: CGSize(width: 400, height: 200), styles: styles)
            scene.configure(layout, targetRect: target, visibleRegions: [scene.frame])
            let content = try XCTUnwrap((scene.children.first as? SKCropNode)?.children.first)
            let pendant = try XCTUnwrap(
                content.children.first {
                    !["tinsel", "cable", "fastening"].contains($0.name) && abs($0.xScale - ornament) < 0.001
                })
            let tuft = try XCTUnwrap(content["tinsel"].first as? SKSpriteNode)
            let cable = try XCTUnwrap(content["cable"].first as? SKShapeNode)
            return (pendant.calculateAccumulatedFrame().height, tuft.size.height, cable.lineWidth)
        }
        let usual = try sizes(ornament: 1.01, strand: 1)
        let largeOrnaments = try sizes(ornament: 2.02, strand: 1)
        XCTAssertEqual(largeOrnaments.pendant, usual.pendant * 2, accuracy: 0.5)
        XCTAssertEqual(largeOrnaments.tuft, usual.tuft, accuracy: 0.001)
        XCTAssertEqual(largeOrnaments.cable, usual.cable, accuracy: 0.001)

        let largeStrand = try sizes(ornament: 1.01, strand: 2)
        XCTAssertEqual(largeStrand.pendant, usual.pendant, accuracy: 0.5)
        XCTAssertEqual(largeStrand.tuft, usual.tuft * 2, accuracy: 0.001)
        XCTAssertEqual(largeStrand.cable, usual.cable * 2, accuracy: 0.001)
    }

    private func largest(_ parameters: [StyleParameter]) -> [String: StyleParameterValue] {
        Dictionary(
            uniqueKeysWithValues: parameters.map { parameter in
                switch parameter.kind {
                case .slider(let range, _): (parameter.id.rawValue, .number(range.upperBound))
                case .toggle(let value): (parameter.id.rawValue, .flag(!value))
                case .color: (parameter.id.rawValue, .color(.init(hex: 0xFFFFFF)))
                }
            })
    }
}
