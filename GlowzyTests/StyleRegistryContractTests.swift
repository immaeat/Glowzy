import SpriteKit
import XCTest
@testable import Glowzy

/// Rules every registered style must follow. New styles are covered automatically.
@MainActor
final class StyleRegistryContractTests: XCTestCase {
    private let styles = StyleRegistry.standard

    func testIdentifiersAreUniqueAndDuplicatesAreNamed() {
        func assertUnique<Tag>(_ ids: [StyleID<Tag>], file: StaticString = #filePath, line: UInt = #line) {
            XCTAssertEqual(StyleCollection<Tag, Void>.duplicateIDs(ids), [], file: file, line: line)
        }
        assertUnique(styles.ornaments.all.map(\.id))
        assertUnique(styles.strands.all.map(\.id))
        assertUnique(styles.strandShapes.all.map(\.id))
        assertUnique(styles.palettes.all.map(\.id))
        assertUnique(styles.lightEffects.all.map(\.id))
        XCTAssertEqual(
            StyleCollection<OrnamentTag, Void>.duplicateIDs([.drop, .star, .drop]), [OrnamentStyleID.drop.rawValue])
    }

    func testOrnamentMetricsArePositiveAndGlowCoversTheBody() {
        for bulb in styles.ornaments.all.flatMap(\.variants) {
            for boost in [0.0, 1] {
                let metrics = bulb.metrics(brightnessBoost: boost)
                let name = bulb.id.rawValue
                XCTAssertGreaterThan(metrics.size.width, 0, name)
                XCTAssertGreaterThan(metrics.size.height, 0, name)
                XCTAssertGreaterThan(metrics.contactRadius, 0, name)
                XCTAssertGreaterThanOrEqual(metrics.visualRadius, metrics.size.height / 2, name)
                XCTAssertGreaterThanOrEqual(metrics.suspensionLength(automatic: 6), 0, name)
                XCTAssertGreaterThanOrEqual(metrics.minimumSpacing, 0, name)
            }
        }
    }

    func testShapesAndEffectsStayInTheirRanges() {
        for strand in styles.strands.all {
            XCTAssertGreaterThanOrEqual(strand.outset, 0, strand.id.rawValue)
            XCTAssertGreaterThanOrEqual(strand.contactRadius, 0, strand.id.rawValue)
        }
        for shape in styles.strandShapes.all {
            XCTAssertGreaterThan(shape.maximumSectionLength, 0, shape.id.rawValue)
            XCTAssertEqual(shape.depth(at: 0), 0, accuracy: 0.0001, shape.id.rawValue)
            XCTAssertEqual(shape.depth(at: 1), 0, accuracy: 0.0001, shape.id.rawValue)
            for step in 0...20 {
                XCTAssertTrue((0...1).contains(shape.depth(at: Double(step) / 20)), shape.id.rawValue)
            }
        }
        let palette = styles.palettes[.festive].colors.map(\.nsColor)
        for effect in styles.lightEffects.all {
            for step in 0..<500 {
                let time = Double(step) * 0.13
                let sample = LightSample(time: time, phase: time * 2, index: step % 37)
                XCTAssertTrue((0...1).contains(effect.intensity(for: sample)), effect.id.rawValue)
                _ = effect.tint(for: sample, palette: palette)
                _ = effect.tint(for: sample, palette: [.white])
            }
        }
    }

    func testEveryStyleCombinationFitsItsRenderBoundsAndReusesNodes() throws {
        let target = CGRect(x: 0, y: 0, width: 360, height: 90)
        for bulb in styles.ornaments.all.map(\.id) + [.off] {
            for strand in styles.strands.all.map(\.id) {
                for shape in styles.strandShapes.all.map(\.id) {
                    var placement = Placement(surface: .window)
                    placement.decoration.ornamentStyle = bulb
                    placement.decoration.strandStyle = strand
                    placement.decoration.strandShape = shape
                    placement.decoration.ornamentScale = 2
                    placement.decoration.strandScale = 2
                    placement.decoration.brightness = 2
                    let layout = DecorationLayout.arrange(placement, in: target, edge: .top, styles: styles)
                    let bounds = DecorationLayout.renderBounds(in: target, arrangement: layout, styles: styles)
                    let local = target.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
                    let scene = DecorationScene(size: bounds.size, styles: styles)
                    let mask = CGRect(origin: .zero, size: bounds.size)
                    scene.configure(layout, targetRect: local, visibleRegions: [mask])
                    let content = try XCTUnwrap((scene.children.first as? SKCropNode)?.children.first)
                    let name = "\(bulb.rawValue) \(strand.rawValue) \(shape.rawValue)"
                    scene.update(1)
                    let count = nodeCount(content)
                    scene.update(1.05)
                    XCTAssertEqual(nodeCount(content), count, name)
                    XCTAssertTrue(mask.contains(content.calculateAccumulatedFrame()), name)

                    var resized = layout
                    resized.drop += 1
                    scene.configure(resized, targetRect: local, visibleRegions: [mask])
                    XCTAssertEqual(nodeCount(content), count, name)
                }
            }
        }
    }

    func testRegisteredPaletteShapeAndEffectAreUsed() throws {
        let palette = Palette(id: PaletteID(rawValue: "test.mono"), title: "Test", group: .other, hex: [0x00FF00])
        let custom = StyleRegistry(
            strandShapes: StyleRegistry.builtInStrandShapes + [TestShape()],
            palettes: StyleRegistry.builtInPalettes + [palette])
        var placement = Placement(surface: .menuBar)
        placement.decoration.palette = palette.id
        placement.decoration.strandShape = TestShape().id
        XCTAssertEqual(custom.colors(for: placement.decoration), palette.colors)
        XCTAssertEqual(styles.colors(for: placement.decoration), styles.palettes[.festive].colors)

        let target = CGRect(x: 0, y: 0, width: 300, height: 28)
        let layout = DecorationLayout.arrange(placement, in: target, edge: .bottom, styles: custom)
        let path = DecorationLayout.restingPath(in: target, arrangement: layout, styles: custom)
        let fallback = DecorationLayout.restingPath(in: target, arrangement: layout, styles: styles)
        XCTAssertGreaterThan(layout.sag, 0)
        XCTAssertEqual(path.point(at: 0.25).y, path.point(at: 0).y - layout.sag, accuracy: 0.0001)
        XCTAssertNotEqual(path.point(at: 0.25).y, fallback.point(at: 0.25).y)
    }

    func testUnknownIdentifiersNeverFailSettingsDecodingAndAreKept() throws {
        let json = #"""
            {"palette":"x.palette","pattern":"x.effect","bulbShape":"x.bulb",
             "strandStyle":"x.strand","garlandShape":"x.shape"}
            """#
        let decoded = try JSONDecoder().decode(Decoration.self, from: Data(json.utf8)).sanitized()
        let saved = try JSONSerialization.jsonObject(with: JSONEncoder().encode(decoded)) as? [String: Any]
        for (key, value) in [
            ("palette", "x.palette"), ("pattern", "x.effect"), ("bulbShape", "x.bulb"),
            ("strandStyle", "x.strand"), ("garlandShape", "x.shape"),
        ] {
            XCTAssertEqual(saved?[key] as? String, value, key)
        }
        XCTAssertEqual(styles.ornament(for: decoded.ornamentStyle)?.id, .drop)
        XCTAssertEqual(styles.strands[decoded.strandStyle].id, .wire)
        XCTAssertEqual(styles.strandShapes[decoded.strandShape].id, .scalloped)
        XCTAssertEqual(styles.palettes[decoded.palette].id, .festive)
        XCTAssertEqual(styles.lightEffects[decoded.lightEffect].id, .twinkle)
    }

    private func nodeCount(_ node: SKNode) -> Int {
        node.children.reduce(1) { $0 + nodeCount($1) }
    }
}

private struct TestShape: StrandShape {
    let id = StrandShapeID(rawValue: "test.flat")
    let title: LocalizedStringResource = "Test"
    let usesSag = true

    func depth(at progress: Double) -> Double { progress > 0 && progress < 1 ? 1 : 0 }
}
