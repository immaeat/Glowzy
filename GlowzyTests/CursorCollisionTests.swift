import SpriteKit
import XCTest
@testable import Glowzy

@MainActor
final class CursorCollisionTests: XCTestCase {
    func testCursorCollisionPushesInTravelDirectionForEveryOrnamentStyleIDAndSize() throws {
        for shape in StyleRegistry.withPennant.ornaments.all.map(\.id) {
            for scale in [0.5, 1.0, 2.0] {
                for direction: CGFloat in [-1, 1] {
                    let (scene, pendant, center) = try cursorCollisionFixture(
                        shape: shape, scale: scale, styles: .withPennant)
                    var cursor = CGPoint(x: center.x - 60 * direction, y: center.y)
                    scene.cursorProvider = { cursor }
                    scene.update(0)
                    cursor.x = center.x + 60 * direction
                    scene.update(1.0 / 60)
                    XCTAssertGreaterThan(pendant.zRotation * direction, 0.05)
                }
            }
        }
    }

    func testCursorCollisionUsesDiagonalTravelDirection() throws {
        for direction: CGFloat in [-1, 1] {
            let (scene, pendant, center) = try cursorCollisionFixture()
            var cursor = CGPoint(x: center.x - 40 * direction, y: center.y - 20)
            scene.cursorProvider = { cursor }
            scene.update(0)
            cursor = CGPoint(x: center.x + 40 * direction, y: center.y + 20)
            scene.update(1.0 / 30)
            XCTAssertGreaterThan(pendant.zRotation * direction, 0.05)
        }
    }

    func testCursorCollisionMovesBulbsInAllEightDirections() throws {
        for style in StyleRegistry.withPennant.ornaments.all {
            let shape = style.id
            let hasString = style.variants[0].metrics(brightnessBoost: 0).suspensionLength(automatic: 6) > 0
            for scale in [0.5, 1.0, 2.0] {
                for step in 0..<8 {
                    let angle = CGFloat(step) * .pi / 4
                    let direction = CGVector(dx: cos(angle), dy: sin(angle))
                    let (scene, pendant, center) = try cursorCollisionFixture(
                        shape: shape, scale: scale, styles: .withPennant)
                    let body = try XCTUnwrap(pendant.children.last)
                    let localCenter = body.convert(center, from: scene)
                    var cursor = CGPoint(x: center.x - direction.dx * 60, y: center.y - direction.dy * 60)
                    scene.cursorProvider = { cursor }
                    scene.update(0)
                    cursor = CGPoint(x: center.x + direction.dx * 60, y: center.y + direction.dy * 60)
                    scene.update(1.0 / 60)
                    let moved = body.convert(localCenter, to: scene)
                    let distance = (moved.x - center.x) * direction.dx + (moved.y - center.y) * direction.dy
                    let name = "Direction \(step), shape \(shape), scale \(scale)"
                    if step == 6 && !hasString {
                        // An ornament fastened right to the strand has no string to stretch when pushed straight down.
                        XCTAssertEqual(distance, 0, accuracy: 0.001, name)
                    } else {
                        XCTAssertGreaterThan(distance, 0.5, name)
                    }
                }
            }
        }
    }

    func testVerticalPushMovesSuspensionAndSettlesWithoutHorizontalDrift() throws {
        for direction: CGFloat in [-1, 1] {
            let (scene, pendant, center) = try cursorCollisionFixture()
            let body = try XCTUnwrap(pendant.children.compactMap { $0 as? SKSpriteNode }.last)
            let glow = try XCTUnwrap(pendant.children.compactMap { $0 as? SKSpriteNode }.first)
            let string = try XCTUnwrap(pendant.children.first as? SKShapeNode)
            var cursor = CGPoint(x: center.x, y: center.y - direction * 60)
            scene.cursorProvider = { cursor }
            scene.update(0)
            cursor.y = center.y + direction * 60
            scene.update(1.0 / 60)
            let moved = body.convert(CGPoint(x: 0, y: -body.size.height * 0.1), to: scene)
            XCTAssertGreaterThan((moved.y - center.y) * direction, 0.5)
            XCTAssertEqual(moved.x, center.x, accuracy: 0.001)
            XCTAssertEqual(glow.position, body.position)
            XCTAssertEqual(
                try XCTUnwrap(string.path).currentPoint.y, body.position.y + body.size.width * 0.4, accuracy: 0.001)
            scene.cursorProvider = { nil }
            for frame in 2...300 { scene.update(Double(frame) / 60) }
            let settled = body.convert(CGPoint(x: 0, y: -body.size.height * 0.1), to: scene)
            XCTAssertEqual(settled.x, center.x, accuracy: 0.001)
            XCTAssertEqual(settled.y, center.y, accuracy: 0.001)
        }
    }

    func testFastCursorPassCollidesAtEveryRenderingRate() throws {
        for fps in [15.0, 30, 60] {
            let (scene, pendant, center) = try cursorCollisionFixture()
            var cursor = CGPoint(x: -100, y: center.y)
            scene.cursorProvider = { cursor }
            scene.update(0)
            cursor.x = scene.size.width + 100
            scene.update(1 / fps)
            XCTAssertGreaterThan(pendant.zRotation, 0.05)
        }
    }

    func testNearbyCursorAndMissedPassDoNotMoveBulb() throws {
        let (scene, pendant, center) = try cursorCollisionFixture()
        var cursor = CGPoint(x: center.x - 60, y: center.y + 25)
        scene.cursorProvider = { cursor }
        scene.update(0)
        cursor.x = center.x + 60
        for frame in 1...60 { scene.update(Double(frame) / 60) }
        XCTAssertEqual(pendant.zRotation, 0)
        cursor = center
        scene.resetAnimationClock()
        for frame in 0...60 { scene.update(Double(frame) / 60) }
        XCTAssertEqual(pendant.zRotation, 0)
    }

    func testCursorSpeedAndReactionStrengthIncreaseImpact() throws {
        func peak(reaction: Double, duration: TimeInterval) throws -> CGFloat {
            let (scene, pendant, center) = try cursorCollisionFixture(reaction: reaction)
            var cursor = CGPoint(x: center.x - 15, y: center.y)
            scene.cursorProvider = { cursor }
            scene.update(0)
            cursor.x = center.x + 15
            scene.update(duration)
            scene.cursorProvider = { nil }
            var peak = abs(pendant.zRotation)
            for frame in 1...120 {
                scene.update(duration + Double(frame) / 60)
                peak = max(peak, abs(pendant.zRotation))
            }
            return peak
        }
        let gentle = try peak(reaction: 0, duration: 1.0 / 15)
        XCTAssertGreaterThan(gentle, 0.1)
        XCTAssertGreaterThan(try peak(reaction: 1, duration: 1.0 / 15), gentle * 1.5)
        XCTAssertGreaterThan(try peak(reaction: 0, duration: 1.0 / 60), gentle * 1.5)
    }

    func testBulbSwingsAndSettlesAfterCursorCollision() throws {
        let (scene, pendant, center) = try cursorCollisionFixture()
        var cursor = CGPoint(x: center.x - 60, y: center.y)
        scene.cursorProvider = { cursor }
        scene.update(0)
        cursor.x = center.x + 60
        scene.update(1.0 / 60)
        scene.cursorProvider = { nil }
        var reversed = false
        for frame in 2...300 {
            scene.update(Double(frame) / 60)
            reversed = reversed || pendant.zRotation < -0.01
            XCTAssertLessThanOrEqual(abs(pendant.zRotation), 1.1001)
        }
        XCTAssertTrue(reversed)
        XCTAssertEqual(pendant.zRotation, 0, accuracy: 0.001)
    }

    func testCursorCollisionRespectsPauseAndReduceMotion() throws {
        for paused in [false, true] {
            for direction in [CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: 1)] {
                let (scene, pendant, center) = try cursorCollisionFixture()
                scene.animationsPaused = paused
                scene.reduceMotion = !paused
                var cursor = CGPoint(x: center.x - direction.dx * 60, y: center.y - direction.dy * 60)
                scene.cursorProvider = { cursor }
                scene.update(0)
                cursor = CGPoint(x: center.x + direction.dx * 60, y: center.y + direction.dy * 60)
                scene.update(1.0 / 60)
                XCTAssertEqual(pendant.zRotation, 0)
                let body = try XCTUnwrap(pendant.children.compactMap { $0 as? SKSpriteNode }.last)
                let stationary = body.convert(CGPoint(x: 0, y: -body.size.height * 0.1), to: scene)
                XCTAssertEqual(stationary, center)
            }
        }
    }

    func testCursorReappearanceAndClockResetDoNotCreatePhantomHits() throws {
        for resetClock in [false, true] {
            let (scene, pendant, center) = try cursorCollisionFixture()
            var cursor: CGPoint? = CGPoint(x: center.x - 60, y: center.y)
            scene.cursorProvider = { cursor }
            scene.update(0)
            if resetClock {
                scene.resetAnimationClock()
            } else {
                cursor = nil
                scene.update(1.0 / 60)
            }
            cursor = CGPoint(x: center.x + 60, y: center.y)
            scene.update(2.0 / 60)
            XCTAssertEqual(pendant.zRotation, 0)
        }
    }

    func testSuspensionStiffnessChangesSwingAndStretchIndependentlyOfCable() throws {
        func motion(suspensionStiffness: Double, cableStiffness: Double, vertical: Bool, fps: Double) throws
            -> [CGFloat]
        {
            let (scene, pendant, center) = try cursorCollisionFixture(
                suspensionStiffness: suspensionStiffness, cableStiffness: cableStiffness)
            let body = try XCTUnwrap(pendant.children.compactMap { $0 as? SKSpriteNode }.last)
            let rest = body.position.y
            var cursor = vertical ? CGPoint(x: center.x, y: center.y - 60) : CGPoint(x: center.x - 60, y: center.y)
            scene.cursorProvider = { cursor }
            scene.update(0)
            cursor = vertical ? CGPoint(x: center.x, y: center.y + 60) : CGPoint(x: center.x + 60, y: center.y)
            scene.update(1 / fps)
            scene.cursorProvider = { nil }
            var offsets: [CGFloat] = []
            for frame in 2...Int(fps * 16) {
                scene.update(Double(frame) / fps)
                XCTAssertTrue(pendant.zRotation.isFinite && body.position.y.isFinite)
                XCTAssertLessThanOrEqual(abs(pendant.zRotation), 1.1001)
                XCTAssertGreaterThanOrEqual(body.position.y - rest, -3.001)
                XCTAssertLessThanOrEqual(body.position.y - rest, 21.401)
                offsets.append(vertical ? body.position.y - rest : pendant.zRotation)
            }
            XCTAssertEqual(try XCTUnwrap(offsets.last), 0, accuracy: 0.001)
            return offsets
        }
        for fps in [15.0, 30, 60] {
            for vertical in [false, true] {
                let soft = try motion(suspensionStiffness: 0.25, cableStiffness: 0.25, vertical: vertical, fps: fps)
                let stiff = try motion(suspensionStiffness: 2, cableStiffness: 0.25, vertical: vertical, fps: fps)
                XCTAssertNotEqual(soft, stiff)
                XCTAssertEqual(
                    soft, try motion(suspensionStiffness: 0.25, cableStiffness: 2, vertical: vertical, fps: fps))
            }
        }
    }
}
