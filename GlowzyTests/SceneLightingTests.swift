import SpriteKit
import XCTest
@testable import Glowzy

@MainActor
final class SceneLightingTests: XCTestCase {
    func testMaximumBrightnessStrengthensGlowAndRespectsReduceTransparency() throws {
        let (scene, initial, rect, _, pendants) = try cableFixture()
        let glow = try XCTUnwrap(pendants.first?.children.compactMap { $0 as? SKSpriteNode }.first)
        var arrangement = initial
        arrangement.decoration.lightEffect = .steady
        arrangement.decoration.brightness = 1
        scene.configure(arrangement, targetRect: rect, visibleRegions: [scene.frame])
        scene.update(0)
        let previousAlpha = glow.alpha
        let previousWidth = glow.size.width

        arrangement.decoration.brightness = Decoration.brightnessRange.upperBound
        let bright = arrangement
        scene.configure(bright, targetRect: rect, visibleRegions: [scene.frame])
        scene.update(1.0 / 60)
        XCTAssertGreaterThan(glow.alpha, previousAlpha)
        XCTAssertGreaterThan(glow.size.width, previousWidth)

        scene.reduceTransparency = true
        scene.update(2.0 / 60)
        XCTAssertEqual(glow.alpha, 0)
    }

    func testMaximumSpeedAdvancesTheLightPatternFourTimesFaster() throws {
        func glowAlpha(speed: Double, frames: Int) throws -> CGFloat {
            let (scene, initial, rect, _, pendants) = try cableFixture()
            let glow = try XCTUnwrap(pendants.first?.children.compactMap { $0 as? SKSpriteNode }.first)
            var arrangement = initial
            arrangement.decoration.lightEffect = .chase
            arrangement.decoration.speed = speed
            scene.configure(
                arrangement, targetRect: rect, visibleRegions: [scene.frame])
            for frame in 0...frames { scene.update(Double(frame) / 60) }
            return glow.alpha
        }
        let fast = try glowAlpha(speed: Decoration.speedRange.upperBound, frames: 1)
        XCTAssertGreaterThan(fast, try glowAlpha(speed: 2, frames: 1))
        XCTAssertEqual(fast, try glowAlpha(speed: 2, frames: 4), accuracy: 0.0001)
    }

    func testWireColorIsAppliedToCableAndPendantStrings() throws {
        let scene = DecorationScene(size: CGSize(width: 800, height: 200), styles: .standard)
        var decoration = Decoration()
        decoration.wireColor = OrnamentColor(hex: 0x123456)
        let target = CGRect(x: 50, y: 80, width: 700, height: 60)
        let arrangement = DecorationLayout.arrange(
            decoration, in: target, edge: .top, styles: .standard, behavior: DockSurfaceProvider.behavior)
        scene.configure(arrangement, targetRect: target, visibleRegions: [scene.frame])
        let content = try XCTUnwrap(scene.children.first?.children.first)
        let wire = try XCTUnwrap(content.children.first as? SKShapeNode)
        XCTAssertEqual(wire.strokeColor, decoration.wireColor.nsColor)
        let pendant = try XCTUnwrap(content.children.first { $0.children.contains { $0 is SKSpriteNode } })
        let string = try XCTUnwrap(pendant.children.first as? SKShapeNode)
        XCTAssertEqual(string.strokeColor, decoration.wireColor.nsColor)
    }
}
