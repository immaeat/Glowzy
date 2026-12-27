import SpriteKit
import XCTest
@testable import Glowzy

@MainActor
final class CableMotionTests: XCTestCase {
    func testBulbImpactSendsWaveAlongCableToNeighbors() throws {
        let (scene, _, _, cable, pendants) = try cableFixture()
        let rest = try cablePoints(cable)
        let neighbor = pendants[3].position
        let body = try XCTUnwrap(pendants[4].children.compactMap { $0 as? SKSpriteNode }.last)
        let center = body.convert(CGPoint(x: 0, y: -body.size.height * 0.1), to: scene)
        var cursor = CGPoint(x: center.x, y: center.y - 15)
        scene.cursorProvider = { cursor }
        scene.update(0)
        cursor.y = center.y + 5
        scene.update(1.0 / 60)
        scene.cursorProvider = { nil }
        XCTAssertGreaterThan(pendants[4].position.y - rest[16].y, 0.1)
        XCTAssertEqual(pendants[3].position.y, neighbor.y, accuracy: 0.001)
        var neighborMotion: CGFloat = 0
        for frame in 2...90 {
            scene.update(Double(frame) / 60)
            neighborMotion = max(neighborMotion, abs(pendants[3].position.y - neighbor.y))
            let points = try cablePoints(cable)
            for index in pendants.indices {
                XCTAssertEqual(pendants[index].position.x, points[index * 4].x, accuracy: 0.001)
                XCTAssertEqual(pendants[index].position.y, points[index * 4].y, accuracy: 0.001)
            }
        }
        XCTAssertGreaterThan(neighborMotion, 0.1)
    }

    func testCableCanBePushedDirectlyAndFasteningsStayFixed() throws {
        let (scene, _, _, cable, _) = try cableFixture(width: 600)
        let rest = try cablePoints(cable)
        strikeCable(scene: scene, point: rest[16])
        XCTAssertGreaterThan(abs(try cablePoints(cable)[16].y - rest[16].y), 0.1)
        for frame in 2...90 {
            scene.update(Double(frame) / 60)
            let points = try cablePoints(cable)
            for index in stride(from: 0, to: points.count, by: 32) { XCTAssertEqual(points[index], rest[index]) }
            for index in 32..<points.count { XCTAssertEqual(points[index], rest[index]) }
        }
    }

    func testCableSpringIsBoundedAndSettlesAtEveryRenderingRate() throws {
        for fps in [15.0, 30, 60] {
            let (scene, _, _, cable, _) = try cableFixture()
            let rest = try cablePoints(cable)
            strikeCable(scene: scene, point: rest[16], duration: 1 / fps)
            for frame in 2...Int(fps * 8) {
                scene.update(Double(frame) / fps)
                for (point, original) in zip(try cablePoints(cable), rest) {
                    XCTAssertTrue(point.x.isFinite && point.y.isFinite)
                    XCTAssertLessThanOrEqual(hypot(point.x - original.x, point.y - original.y), 12.001)
                }
            }
            for (point, original) in zip(try cablePoints(cable), rest) {
                XCTAssertEqual(point.x, original.x, accuracy: 0.001)
                XCTAssertEqual(point.y, original.y, accuracy: 0.001)
            }
        }
    }

    func testCableStiffnessChangesMotionIndependentlyOfSuspension() throws {
        func motion(cableStiffness: Double, suspensionStiffness: Double, fps: Double) throws -> [CGFloat] {
            let (scene, _, _, cable, _) = try cableFixture(
                cableStiffness: cableStiffness, suspensionStiffness: suspensionStiffness)
            let rest = try cablePoints(cable)
            strikeCable(scene: scene, point: rest[16], duration: 1 / fps)
            var offsets: [CGFloat] = []
            for frame in 2...Int(fps * 16) {
                scene.update(Double(frame) / fps)
                let points = try cablePoints(cable)
                for (point, original) in zip(points, rest) {
                    XCTAssertTrue(point.x.isFinite && point.y.isFinite)
                    XCTAssertLessThanOrEqual(hypot(point.x - original.x, point.y - original.y), 12.001)
                }
                offsets.append(points[16].y - rest[16].y)
            }
            XCTAssertEqual(try XCTUnwrap(offsets.last), 0, accuracy: 0.001)
            return offsets
        }
        for fps in [15.0, 30, 60] {
            let soft = try motion(cableStiffness: 0.25, suspensionStiffness: 0.25, fps: fps)
            let stiff = try motion(cableStiffness: 2, suspensionStiffness: 0.25, fps: fps)
            XCTAssertNotEqual(soft, stiff)
            XCTAssertEqual(soft, try motion(cableStiffness: 0.25, suspensionStiffness: 2, fps: fps))
        }
    }

    func testCableWaveSurvivesMovementResizeAndClockReset() throws {
        let (scene, arrangement, rect, cable, pendants) = try cableFixture()
        let rest = try cablePoints(cable)
        strikeCable(scene: scene, point: rest[16])
        let offset = try cablePoints(cable)[16].y - rest[16].y
        XCTAssertGreaterThan(abs(offset), 0.1)
        let moved = rect.offsetBy(dx: 40, dy: -20)
        scene.configure(arrangement, targetRect: moved, visibleRegions: [scene.frame])
        let world = try XCTUnwrap(pendants[4].parent).convert(pendants[4].position, to: scene)
        XCTAssertEqual(world.x, rest[16].x + 40, accuracy: 0.001)
        XCTAssertEqual(world.y, rest[16].y + offset - 20, accuracy: 0.001)
        var resized = moved
        resized.size.width = 280
        scene.configure(arrangement, targetRect: resized, visibleRegions: [scene.frame])
        let content = try XCTUnwrap(scene.children.first?.children.first)
        let newCable = try XCTUnwrap(content.childNode(withName: "cable") as? SKShapeNode)
        XCTAssertEqual(try cablePoints(newCable)[16].y, rest[16].y + offset - 20, accuracy: 0.001)
        scene.resetAnimationClock()
        scene.update(100)
        XCTAssertEqual(try cablePoints(newCable)[16].y, rest[16].y + offset - 20, accuracy: 0.001)
    }

    func testCableWaveStopsForPauseAndReduceMotion() throws {
        for paused in [false, true] {
            let (scene, _, _, cable, pendants) = try cableFixture()
            let rest = try cablePoints(cable)
            strikeCable(scene: scene, point: rest[16])
            scene.animationsPaused = paused
            scene.reduceMotion = !paused
            scene.update(2.0 / 60)
            XCTAssertEqual(try cablePoints(cable), rest)
            XCTAssertEqual(pendants[4].position, rest[16])
        }
    }

    func testSharedCableFollowsVerticalDockOrientation() throws {
        for edge in [AttachmentEdge.left, .right] {
            let (scene, _, _, cable, pendants) = try cableFixture(edge: edge)
            let rest = try cablePoints(cable)
            var cursor = CGPoint(x: rest[16].x - 20, y: rest[16].y)
            scene.cursorProvider = { cursor }
            scene.update(0)
            cursor.x = rest[16].x + 20
            scene.update(1.0 / 60)
            XCTAssertGreaterThan(pendants[4].position.x - rest[16].x, 0.1)
            XCTAssertEqual(try cablePoints(cable).first, rest.first)
            XCTAssertEqual(try cablePoints(cable).last, rest.last)
        }
    }
}
