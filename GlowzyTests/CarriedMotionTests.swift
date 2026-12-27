import SpriteKit
import XCTest
@testable import Glowzy

/// Covers motion that starts without the pointer: a dragged window, a shaken strand and ornaments that touch.
@MainActor
final class CarriedMotionTests: XCTestCase {
    private struct Drag {
        var peakAngle: CGFloat = 0
        var trailingAngle: CGFloat = 0
        var peakOffset: CGFloat = 0
        var finalAngle: CGFloat = 0
        var finalOffset: CGFloat = 0
    }

    /// Moves the panel at a steady speed for half a second, stops it and waits.
    private func drag(
        speed: CGFloat, fps: Double, surface: SurfaceID = .window, strand: StrandStyleID = .wire
    ) throws -> Drag {
        let (scene, rest, cable, pendants) = try makeScene(surface: surface, strand: strand)
        var result = Drag()
        for frame in 0...Int(fps * 10) {
            let time = Double(frame) / fps
            scene.cursorOrigin = CGPoint(x: speed * min(time, 0.5), y: 0)
            scene.update(time)
            // Idle sway leaves the first ornament upright, so its resting angle is exactly zero.
            let angle = pendants[0].zRotation
            let offset = try cablePoints(cable)[16].x - rest[16].x
            result.peakAngle = max(result.peakAngle, abs(angle))
            result.peakOffset = max(result.peakOffset, abs(offset))
            if time <= 0.25 { result.trailingAngle = angle }
            result.finalAngle = angle
            result.finalOffset = offset
        }
        return result
    }

    private func makeScene(
        surface: SurfaceID = .window, strand: StrandStyleID = .wire, scale: Double = 1
    ) throws -> (scene: DecorationScene, rest: [CGPoint], cable: SKShapeNode, pendants: [SKNode]) {
        let scene = DecorationScene(size: CGSize(width: 1000, height: 600), styles: .standard)
        var decoration = Decoration()
        decoration.speed = 0
        decoration.reaction = 1
        decoration.strandStyle = strand
        decoration.ornamentScale = scale
        decoration.strandScale = scale
        let arrangement = DecorationArrangement(
            decoration: decoration, edge: .top, behavior: .builtIn(surface), ornamentCount: 9, span: 1, drop: 6, sag: 0)
        scene.configure(
            arrangement, targetRect: CGRect(x: 100, y: 200, width: 300, height: 300), visibleRegions: [scene.frame])
        let content = try XCTUnwrap(scene.children.first?.children.first)
        let cable = try XCTUnwrap(content.childNode(withName: "cable") as? SKShapeNode)
        return (scene, try cablePoints(cable), cable, content["pendant"])
    }

    func testDraggedWindowSwingsItsGarlandAlikeAtEveryRenderingRate() throws {
        let reference = try drag(speed: 800, fps: 120)
        for fps in [15.0, 30, 60, 120] {
            let result = try drag(speed: 800, fps: fps)
            XCTAssertLessThan(result.trailingAngle, -0.1, "The ornament trails behind at \(fps) fps")
            XCTAssertGreaterThan(result.peakOffset, 1)
            XCTAssertLessThan(result.peakAngle, Pendant.maximumSwingAngle)
            XCTAssertEqual(result.peakAngle, reference.peakAngle, accuracy: reference.peakAngle * 0.3, "\(fps) fps")
            XCTAssertEqual(result.finalAngle, 0, accuracy: 0.001)
            XCTAssertEqual(result.finalOffset, 0, accuracy: 0.001)
        }
        XCTAssertLessThan(try drag(speed: 200, fps: 60).peakAngle, reference.peakAngle / 2)
        XCTAssertGreaterThan(try drag(speed: -800, fps: 60).trailingAngle, 0.1)
    }

    func testDockAndJumpsToAnotherPlaceDoNotSwingTheGarland() throws {
        XCTAssertEqual(try drag(speed: 800, fps: 60, surface: .dock).peakAngle, 0)
        let (scene, rest, cable, pendants) = try makeScene()
        scene.update(0)
        scene.update(1.0 / 60)
        scene.cursorOrigin.x = 900
        for frame in 2...30 {
            scene.update(Double(frame) / 60)
            XCTAssertEqual(pendants[0].zRotation, 0)
            XCTAssertEqual(try cablePoints(cable), rest)
        }
        scene.cursorOrigin.x = 1000
        scene.resetAnimationClock()
        for frame in 31...60 {
            scene.update(Double(frame) / 60)
            XCTAssertEqual(pendants[0].zRotation, 0)
        }
    }

    func testReduceMotionKeepsADraggedGarlandStill() throws {
        let (scene, rest, cable, pendants) = try makeScene(strand: .tinsel)
        scene.reduceMotion = true
        for frame in 0...30 {
            scene.cursorOrigin.x = CGFloat(frame) * 15
            scene.update(Double(frame) / 60)
            XCTAssertEqual(pendants[0].zRotation, 0)
            XCTAssertEqual(try cablePoints(cable), rest)
        }
    }

    func testShakenStrandSwingsOrnamentsThePointerDidNotTouch() throws {
        let (scene, rest, _, pendants) = try makeScene()
        let body = try XCTUnwrap(pendants[3].children.compactMap { $0 as? SKSpriteNode }.last)
        let still = body.position.y
        strikeCable(scene: scene, point: rest[16])
        var peak: CGFloat = 0
        for frame in 2...600 {
            scene.update(Double(frame) / 60)
            peak = max(peak, abs(body.position.y - still))
        }
        XCTAssertGreaterThan(peak, 0.1)
        XCTAssertEqual(body.position.y, still, accuracy: 0.001)
    }

    func testOrnamentKnocksItsNeighborInsteadOfPassingThroughIt() throws {
        let (scene, _, _, pendants) = try makeScene(scale: 2)
        let body = try XCTUnwrap(pendants[4].children.compactMap { $0 as? SKSpriteNode }.last)
        let center = body.convert(CGPoint(x: 0, y: -body.size.height * 0.1), to: scene)
        // Stop before the neighbor, so that only the ornament can touch it.
        var cursor = CGPoint(x: center.x - 21, y: center.y)
        scene.cursorProvider = { cursor }
        scene.update(0)
        cursor.x = center.x
        scene.update(1.0 / 60)
        scene.cursorProvider = { nil }
        XCTAssertGreaterThan(pendants[4].zRotation, 0)
        XCTAssertEqual(pendants[5].zRotation, 0, accuracy: 0.001)
        var neighbor: CGFloat = 0
        for frame in 2...60 {
            scene.update(Double(frame) / 60)
            neighbor = max(neighbor, pendants[5].zRotation)
        }
        XCTAssertGreaterThan(neighbor, 0.05)
    }

    func testCrowdedOrnamentsDoNotPushEachOtherAtRest() {
        let push = Pendant.knock(
            from: .zero, velocity: CGVector(dx: 50, dy: 0), to: CGPoint(x: 10, y: 0), velocity: .zero,
            contactDistance: 16, restingDistance: 10)
        XCTAssertEqual(push, .zero)
        let approaching = Pendant.knock(
            from: .zero, velocity: CGVector(dx: 50, dy: 0), to: CGPoint(x: 9, y: 0), velocity: .zero,
            contactDistance: 16, restingDistance: 10)
        XCTAssertLessThan(approaching.dx, 0)
        let parting = Pendant.knock(
            from: .zero, velocity: CGVector(dx: -50, dy: 0), to: CGPoint(x: 9, y: 0), velocity: .zero,
            contactDistance: 16, restingDistance: 10)
        XCTAssertEqual(parting, .zero)
    }

    func testTinselSwingsSlowerAndSettlesSoonerThanWire() throws {
        /// Offsets of the middle of a section after one identical push.
        func motion(_ physics: StrandPhysics) throws -> [CGFloat] {
            let decoration = Decoration()
            let rect = CGRect(x: 0, y: 0, width: 300, height: 100)
            let arrangement = DecorationArrangement(
                decoration: decoration, edge: .top, behavior: SurfaceBehavior(), ornamentCount: 0, span: 1, drop: 6,
                sag: 0)
            var cable = CableSimulation()
            cable.physics = physics
            cable.reshape(
                DecorationLayout.restingPath(in: rect, arrangement: arrangement, styles: .standard),
                keepingMotion: false)
            let rest = cable.point(at: 0.5).y
            for index in 1..<32 {
                cable.kick(at: Double(index) / 32, impulse: CGVector(dx: 0, dy: -100), scale: 1)
            }
            return (0..<600).map { _ in
                _ = cable.advance(delta: 1.0 / 60, stiffness: 1, scale: 1)
                return cable.point(at: 0.5).y - rest
            }
        }
        let wire = try motion(StrandPhysics())
        let tinsel = try motion(TinselStrandStyle().physics)
        XCTAssertLessThan(try XCTUnwrap(wire.min()), try XCTUnwrap(tinsel.min()), "A push moves tinsel less")
        let wireReturn = try XCTUnwrap(wire.firstIndex { $0 > 0 })
        let tinselReturn = try XCTUnwrap(tinsel.firstIndex { $0 > 0 })
        XCTAssertGreaterThan(tinselReturn, wireReturn, "Tinsel swings back later")
        XCTAssertLessThan(try XCTUnwrap(tinsel.max()), try XCTUnwrap(wire.max()), "Tinsel overshoots less")
        XCTAssertEqual(try XCTUnwrap(tinsel.last), 0, accuracy: 0.001)
    }

    func testTinselFoilLagsBehindTheStrandAndSettles() throws {
        let parent = SKNode()
        let style = TinselStrandStyle()
        let visual = style.makeVisual()
        visual.attach(to: parent)
        visual.configure(StrandAppearance(color: .red))
        func path(_ height: CGFloat) -> StrandPath {
            StrandPath(points: [CGPoint(x: 0, y: height), CGPoint(x: 200, y: height)], fasteningStride: 1)
        }
        visual.update(path(0))
        let tuft = parent["tinsel"][20]
        visual.animate(StrandFrame(elapsed: 1.0 / 60))
        XCTAssertEqual(tuft.position.y, 0)
        var lowest: CGFloat = 0
        for step in 1...10 {
            let height = CGFloat(step) * 3
            visual.update(path(height))
            visual.animate(StrandFrame(elapsed: 1.0 / 60))
            lowest = min(lowest, tuft.position.y - height)
            XCTAssertLessThanOrEqual(
                abs(tuft.position.y - height), TinselStrandVisual.reach * TinselStrandVisual.maximumLag + 0.001)
        }
        XCTAssertLessThan(lowest, -0.5)
        XCTAssertNotEqual(tuft.zRotation, 0)
        for _ in 0..<180 { visual.animate(StrandFrame(elapsed: 1.0 / 60)) }
        XCTAssertEqual(tuft.position.y, 30)
        XCTAssertEqual(tuft.zRotation, 0)

        // A dragged window blows the foil back even if the strand keeps its shape.
        for _ in 0..<20 {
            visual.animate(StrandFrame(elapsed: 1.0 / 60, surfaceVelocity: CGVector(dx: 600, dy: 0)))
        }
        let still = tuft.position.x
        visual.animate(StrandFrame(allowsMotion: false))
        XCTAssertGreaterThan(tuft.position.x - still, 0.5)
        XCTAssertEqual(tuft.position.y, 30)
        XCTAssertEqual(tuft.zRotation, 0)
    }
}
