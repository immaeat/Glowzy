import SpriteKit
import XCTest
@testable import Glowzy

@MainActor
final class StrandStyleTests: XCTestCase {
    private let mask = CGRect(x: 0, y: 0, width: 900, height: 300)
    private let target = CGRect(x: 100, y: 150, width: 600, height: 80)

    func testStrandPathPlacesSamplesAlongItsLength() throws {
        let path = StrandPath(
            points: [.zero, .zero, CGPoint(x: 30, y: 0), CGPoint(x: 30, y: 40)], fasteningStride: 3)
        XCTAssertEqual(path.length, 70)
        XCTAssertEqual(path.fastenings, [.zero, CGPoint(x: 30, y: 40)])
        let start = try XCTUnwrap(path.sample(at: -5))
        XCTAssertEqual(start.position, .zero)
        XCTAssertEqual(start.tangent, CGVector(dx: 1, dy: 0))
        XCTAssertEqual(start.normal, CGVector(dx: 0, dy: 1))
        let bend = try XCTUnwrap(path.sample(at: 50))
        XCTAssertEqual(bend.position, CGPoint(x: 30, y: 20))
        XCTAssertEqual(bend.tangent, CGVector(dx: 0, dy: 1))
        XCTAssertEqual(path.sample(at: 500)?.position, CGPoint(x: 30, y: 40))
        XCTAssertEqual(
            path.samples(spacing: 20).map(\.position),
            [CGPoint(x: 5, y: 0), CGPoint(x: 25, y: 0), CGPoint(x: 30, y: 15), CGPoint(x: 30, y: 35)])
        XCTAssertTrue(path.samples(spacing: 0).isEmpty)
        XCTAssertNil(StrandPath(points: [.zero, .zero], fasteningStride: 1).sample(at: 0))
    }

    func testAnimatedPaletteStrandWithoutOrnamentsReceivesAppearanceAndFrames() throws {
        let style = ProbeStrandStyle()
        let (scene, layout, styles) = makeScene(style)
        let visual = try XCTUnwrap(style.log.visual)
        XCTAssertEqual(visual.appearance?.palette, styles.colors(for: layout.decoration).map(\.nsColor))
        XCTAssertEqual(visual.appearance?.brightness, layout.decoration.brightness)
        scene.update(5)
        scene.update(5.05)
        XCTAssertEqual(visual.frame?.delta ?? 0, 0.05 * layout.decoration.speed, accuracy: 0.0001)
        scene.reduceMotion = true
        scene.reduceTransparency = true
        scene.update(5.1)
        XCTAssertEqual(visual.frame?.delta, 0)
        XCTAssertEqual(visual.frame?.allowsGlow, false)
    }

    func testRigidStrandStaysOnItsRestingPathWhenPushed() throws {
        for elastic in [true, false] {
            let style = ProbeStrandStyle(isElastic: elastic)
            let (scene, _, _) = makeScene(style)
            let visual = try XCTUnwrap(style.log.visual)
            let rest = try XCTUnwrap(visual.path)
            let point = rest.points[rest.points.count / 3 + 3]
            var cursor = CGPoint(x: point.x, y: point.y - 40)
            scene.cursorProvider = { cursor }
            scene.update(1)
            cursor.y = point.y + 40
            scene.update(1.03)
            XCTAssertEqual(visual.path?.points != rest.points, elastic)
        }
    }

    func testStrandShapeControlsTheDistanceBetweenFastenings() throws {
        let style = ProbeStrandStyle()
        let shape = DenseShape()
        let styles = StyleRegistry(
            strands: StyleRegistry.builtInStrands + [style],
            strandShapes: StyleRegistry.builtInStrandShapes + [shape])
        var placement = Placement(surface: .menuBar)
        let usual = DecorationLayout.arrange(placement, in: target, edge: .bottom, styles: styles)
        XCTAssertEqual(DecorationLayout.sectionCount(in: target, arrangement: usual, styles: styles), 2)
        placement.decoration.strandShape = shape.id
        let dense = DecorationLayout.arrange(placement, in: target, edge: .bottom, styles: styles)
        XCTAssertEqual(DecorationLayout.sectionCount(in: target, arrangement: dense, styles: styles), 6)
        XCTAssertLessThan(dense.sag, usual.sag)
    }

    func testTinselKeepsItsTuftsWhileTheStrandSwings() {
        let parent = SKNode()
        let visual = TinselStrandStyle().makeVisual()
        visual.attach(to: parent)
        visual.configure(StrandAppearance(color: .red))
        visual.update(StrandPath(points: [.zero, CGPoint(x: 100, y: 0), CGPoint(x: 200, y: 0)], fasteningStride: 2))
        let tufts = parent["tinsel"]
        XCTAssertGreaterThan(tufts.count, 30)
        XCTAssertEqual(tufts.last?.position, CGPoint(x: 200, y: 0))
        visual.update(StrandPath(points: [.zero, CGPoint(x: 100, y: -20), CGPoint(x: 200, y: 0)], fasteningStride: 2))
        XCTAssertEqual(parent["tinsel"], tufts)
        XCTAssertLessThan(tufts[tufts.count / 2].position.y, -18)
        XCTAssertLessThan(tufts[1].zRotation, 0)
        visual.update(StrandPath(points: [.zero, CGPoint(x: 100, y: 0)], fasteningStride: 1))
        XCTAssertLessThan(parent["tinsel"].count, tufts.count)
    }

    func testTinselGlintsFlashAndRespectReduceTransparency() {
        let parent = SKNode()
        let visual = TinselStrandStyle().makeVisual()
        visual.attach(to: parent)
        visual.configure(StrandAppearance(color: .red))
        visual.update(StrandPath(points: [.zero, CGPoint(x: 400, y: 0)], fasteningStride: 1))
        let glints = parent["glint"]
        visual.animate(StrandFrame(time: 1))
        let first = glints.map(\.isHidden)
        XCTAssertTrue(first.contains(false) && first.contains(true))
        visual.animate(StrandFrame(time: 2))
        XCTAssertNotEqual(glints.map(\.isHidden), first)
        visual.animate(StrandFrame(time: 2, allowsGlow: false))
        XCTAssertTrue(glints.allSatisfy(\.isHidden))
    }

    private func makeScene(_ style: ProbeStrandStyle) -> (DecorationScene, DecorationArrangement, StyleRegistry) {
        let styles = StyleRegistry(strands: StyleRegistry.builtInStrands + [style])
        var placement = Placement(surface: .window)
        placement.decoration.strandStyle = style.id
        placement.decoration.ornamentStyle = .off
        let layout = DecorationLayout.arrange(placement, in: target, edge: .top, styles: styles)
        let scene = DecorationScene(size: mask.size, styles: styles)
        scene.configure(layout, targetRect: target, visibleRegions: [mask])
        return (scene, layout, styles)
    }
}

private final class StrandLog {
    var visual: ProbeStrandVisual?
}

private struct ProbeStrandStyle: StrandStyle {
    var isElastic = true
    let log = StrandLog()
    let id = StrandStyleID(rawValue: "test.probe")
    let title: LocalizedStringResource = "Test"
    let outset: CGFloat = 4
    let contactRadius: CGFloat = 2
    let usesPalette = true
    let isAnimated = true

    func makeVisual() -> any StrandVisual {
        let visual = ProbeStrandVisual()
        log.visual = visual
        return visual
    }
}

private final class ProbeStrandVisual: StrandVisual {
    var appearance: StrandAppearance?
    var path: StrandPath?
    var frame: StrandFrame?

    func attach(to parent: SKNode) {}
    func configure(_ appearance: StrandAppearance) { self.appearance = appearance }
    func update(_ path: StrandPath) { self.path = path }
    func animate(_ frame: StrandFrame) { self.frame = frame }
}

private struct DenseShape: StrandShape {
    let id = StrandShapeID(rawValue: "test.dense")
    let title: LocalizedStringResource = "Test"
    let usesSag = true
    let maximumSectionLength: CGFloat = 100

    func depth(at progress: Double) -> Double { 4 * progress * (1 - progress) }
}
