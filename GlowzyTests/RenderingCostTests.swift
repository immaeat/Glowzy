import SpriteKit
import XCTest
@testable import Glowzy

@MainActor
final class RenderingCostTests: XCTestCase {
    func testOnlyACoveredStrandIsMasked() throws {
        let (scene, arrangement, rect, _, _) = try cableFixture()
        let crop = try XCTUnwrap(scene.children.first as? SKCropNode)
        XCTAssertNil(crop.maskNode)
        let half = CGRect(x: 0, y: 0, width: scene.size.width / 2, height: scene.size.height)
        scene.configure(arrangement, targetRect: rect, visibleRegions: [half])
        XCTAssertEqual(crop.maskNode?.frame.width ?? 0, half.width, accuracy: 2)
        scene.configure(arrangement, targetRect: rect, visibleRegions: [scene.frame])
        XCTAssertNil(crop.maskNode)
        scene.configure(arrangement, targetRect: rect, visibleRegions: [half])
        XCTAssertNotNil(crop.maskNode)
        scene.configure(arrangement, targetRect: rect, visibleRegions: [])
        XCTAssertNotNil(crop.maskNode, "A fully covered strand must stay hidden")
    }

    func testStrandIsInMotionOnlyWhileItIsPushedOrCarried() throws {
        let (scene, _, _, _, _) = try cableFixture()
        var time = 0.0
        func run(_ duration: TimeInterval) {
            let end = time + duration
            while time < end {
                scene.update(time)
                time += 1.0 / 30
            }
        }
        run(1)
        XCTAssertFalse(scene.isInMotion)
        for _ in 0..<5 {
            scene.cursorOrigin.x += 20
            run(1.0 / 30)
        }
        XCTAssertTrue(scene.isInMotion)
        run(15)
        XCTAssertFalse(scene.isInMotion)
        var cursor = CGPoint(x: 200, y: 400)
        scene.cursorProvider = { cursor }
        run(0.1)
        cursor.x += 10
        run(0.1)
        XCTAssertTrue(scene.isInMotion)
        run(15)
        XCTAssertFalse(scene.isInMotion, "A pointer at rest must not keep the full rate")
    }
}
