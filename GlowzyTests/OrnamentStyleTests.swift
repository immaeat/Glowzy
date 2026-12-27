import SpriteKit
import XCTest
@testable import Glowzy

@MainActor
final class OrnamentStyleTests: XCTestCase {
    private let mask = CGRect(x: 0, y: 0, width: 800, height: 300)
    private let target = CGRect(x: 100, y: 150, width: 600, height: 80)

    func testAlternatingStyleHangsItsVariantsInTurnAndKeepsThemOnResize() throws {
        let log = Log()
        let small = ProbeStyle(name: "small", size: 10, log: log)
        let long = ProbeStyle(name: "long", size: 30, suspensionLength: 40, suspension: .hidden, log: log)
        let (scene, layout, styles) = try makeScene(small, long)
        XCTAssertEqual(Array(log.visuals.map(\.name).prefix(4)), ["small", "long", "small", "long"])
        XCTAssertEqual(log.visuals.count, layout.ornamentCount)
        XCTAssertEqual(log.visuals[0].position.y, -layout.drop - 5, accuracy: 0.001)
        XCTAssertEqual(log.visuals[1].position.y, -40 - 15, accuracy: 0.001)
        let strings = try log.visuals.prefix(2).map { visual in
            try XCTUnwrap(visual.node.parent?.children.compactMap { $0 as? SKShapeNode }.first { $0 !== visual.node })
        }
        XCTAssertEqual(strings.map(\.isHidden), [false, true])

        var wider = layout
        wider.ornamentCount += 2
        scene.configure(wider, targetRect: target, visibleRegions: [mask])
        XCTAssertEqual(log.visuals.count, wider.ornamentCount)
        var plain = layout
        plain.decoration.ornamentStyle = .drop
        XCTAssertLessThan(
            DecorationLayout.renderBounds(in: target, arrangement: layout, styles: styles).minY,
            DecorationLayout.renderBounds(in: target, arrangement: plain, styles: styles).minY)
    }

    func testFramesCarryTimeLightAndPaletteAndTimeStandsStillWhilePaused() throws {
        let log = Log()
        let (scene, layout, styles) = try makeScene(ProbeStyle(name: "probe", size: 10, log: log))
        scene.update(10)
        scene.update(10.05)
        let moving = try XCTUnwrap(log.visuals.last?.frame)
        XCTAssertEqual(moving.index, layout.ornamentCount - 1)
        XCTAssertEqual(moving.delta, 0.05 * layout.decoration.speed, accuracy: 0.0001)
        XCTAssertEqual(moving.time, moving.delta, accuracy: 0.0001)
        XCTAssertEqual(moving.palette, styles.colors(for: layout.decoration).map(\.nsColor))
        XCTAssertGreaterThan(moving.intensity, 0)
        XCTAssertGreaterThan(moving.glowAlpha, 0)

        scene.animationsPaused = true
        scene.update(10.1)
        let paused = try XCTUnwrap(log.visuals.last?.frame)
        XCTAssertEqual(paused.delta, 0)
        XCTAssertEqual(paused.time, moving.time)
    }

    func testHeartKeepsItsSizeWhenReconfiguredInTheMiddleOfABeat() throws {
        let style = HeartOrnamentStyle()
        let visual = style.makeVisual()
        let color = OrnamentColor(hex: 0xE0245E)
        visual.configure(color: color, brightnessBoost: 0)
        let body = try XCTUnwrap(visual.nodes.last as? SKSpriteNode)
        visual.update(OrnamentFrame(time: 0.1))
        XCTAssertGreaterThan(body.xScale, 1.05)
        visual.configure(color: color, brightnessBoost: 0.5)
        // Between beats the heart is back at its own size.
        visual.update(OrnamentFrame(time: 0.8))
        XCTAssertEqual(body.size.width, style.metrics(brightnessBoost: 0.5).size.width, accuracy: 0.01)
    }

    func testMinimumSpacingAndLongSuspensionShapeTheLayout() {
        let log = Log()
        let wide = ProbeStyle(name: "wide", size: 60, suspensionLength: 50, minimumSpacing: 100, log: log)
        let styles = StyleRegistry(ornaments: StyleRegistry.builtInOrnaments + [wide])
        var placement = Placement(surface: .window)
        let usual = DecorationLayout.arrange(placement, in: target, edge: .top, styles: styles)
        placement.decoration.ornamentStyle = wide.id
        let sparse = DecorationLayout.arrange(placement, in: target, edge: .top, styles: styles)
        XCTAssertLessThan(sparse.ornamentCount, usual.ornamentCount)
        XCTAssertEqual(sparse.ornamentCount, Int(((target.width - 12) / 100).rounded()) + 1)
        XCTAssertLessThan(
            DecorationLayout.renderBounds(in: target, arrangement: sparse, styles: styles).minY,
            DecorationLayout.renderBounds(in: target, arrangement: usual, styles: styles).minY)
    }

    func testGlassBulbsShareATextureOnlyWhenTheirArtworkMatches() {
        let id = OrnamentStyleID(rawValue: "test.glass")
        let color = OrnamentColor(hex: 0xFF0000)
        let drop = GlassBulbStyle(id: id, title: "Test", outline: GlassBulbStyle.drop)
        let star = GlassBulbStyle(id: id, title: "Test", outline: GlassBulbStyle.star)
        var bare = drop
        bare.fitting = nil
        let texture = drop.texture(color: color, brightnessBoost: 0)
        XCTAssertTrue(texture === drop.texture(color: color, brightnessBoost: 0))
        XCTAssertFalse(texture === star.texture(color: color, brightnessBoost: 0))
        XCTAssertFalse(texture === bare.texture(color: color, brightnessBoost: 0))
        var large = drop
        large.width = 44
        XCTAssertEqual(large.metrics(brightnessBoost: 0).size, CGSize(width: 44, height: 55))
    }

    private func makeScene(_ variants: ProbeStyle...) throws -> (DecorationScene, DecorationArrangement, StyleRegistry)
    {
        let style = AlternatingOrnamentStyle(
            id: OrnamentStyleID(rawValue: "test.mix"), title: "Test", styles: variants)
        let styles = StyleRegistry(ornaments: StyleRegistry.builtInOrnaments + [style])
        var placement = Placement(surface: .window)
        placement.decoration.ornamentStyle = style.id
        let layout = DecorationLayout.arrange(placement, in: target, edge: .top, styles: styles)
        let scene = DecorationScene(size: mask.size, styles: styles)
        scene.configure(layout, targetRect: target, visibleRegions: [mask])
        return (scene, layout, styles)
    }
}

private final class Log {
    var visuals: [ProbeVisual] = []
}

private struct ProbeStyle: OrnamentStyle {
    let name: String
    let size: CGFloat
    var suspensionLength: CGFloat?
    var suspension = OrnamentSuspension.string(width: 1)
    var minimumSpacing: CGFloat = 0
    let log: Log

    var id: OrnamentStyleID { OrnamentStyleID(rawValue: "test.\(name)") }
    var title: LocalizedStringResource { "Test" }

    func metrics(brightnessBoost: Double) -> OrnamentMetrics {
        OrnamentMetrics(
            size: CGSize(width: size, height: size), centerOffset: size / 2, contactCenter: .zero,
            contactRadius: size / 2, visualRadius: size, suspensionLength: suspensionLength, suspension: suspension,
            minimumSpacing: minimumSpacing)
    }

    func makeVisual() -> any OrnamentVisual {
        let visual = ProbeVisual(name: name)
        log.visuals.append(visual)
        return visual
    }
}

private final class ProbeVisual: OrnamentVisual {
    let name: String
    let node = SKShapeNode()
    var frame: OrnamentFrame?

    init(name: String) { self.name = name }

    var nodes: [SKNode] { [node] }
    var position: CGPoint {
        get { node.position }
        set { node.position = newValue }
    }

    func configure(color: OrnamentColor, brightnessBoost: Double) {}
    func update(_ frame: OrnamentFrame) { self.frame = frame }
}
