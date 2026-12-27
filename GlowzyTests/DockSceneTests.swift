import SpriteKit
import XCTest
@testable import Glowzy

@MainActor
final class DockSceneTests: XCTestCase {
    func testDockIconsLiftTheWireToTheArtworkEdgeWithBulbsInFront() throws {
        for edge in [AttachmentEdge.top, .left, .right] {
            let horizontal = edge == .top
            let rect = CGRect(x: 180, y: 180, width: horizontal ? 900 : 50, height: horizontal ? 50 : 900)
            var arrangement = DecorationLayout.arrange(
                Placement(surface: .dock), in: rect, edge: edge, styles: .standard)
            arrangement.ornamentCount = 7
            arrangement.decoration.cableStiffness = 0.25
            let scene = DecorationScene(size: CGSize(width: 1200, height: 1200), styles: .standard)
            func configure(_ icons: [CGRect] = []) {
                scene.configure(
                    arrangement, targetRect: rect, visibleRegions: [scene.frame],
                    obstacles: icons)
            }
            configure()
            let content = try XCTUnwrap(scene.children.first?.children.first)
            let cable = try XCTUnwrap(content.childNode(withName: "cable") as? SKShapeNode)
            let fastenings = content.children.filter { $0.name == "fastening" }
            let pendants = content.children.filter { $0.children.contains { $0 is SKSpriteNode } }
            let rest = try cablePoints(cable)
            func icon(at point: CGPoint, protrusion: CGFloat) -> CGRect {
                switch edge {
                case .top:
                    return CGRect(x: point.x - 36, y: rect.minY + 8, width: 72, height: rect.height - 8 + protrusion)
                case .left:
                    return CGRect(
                        x: rect.minX - protrusion, y: point.y - 36, width: rect.width - 8 + protrusion, height: 72)
                case .right:
                    return CGRect(x: rect.minX + 8, y: point.y - 36, width: rect.width - 8 + protrusion, height: 72)
                case .bottom:
                    return .zero
                }
            }
            func outward(_ point: CGPoint) -> CGFloat {
                horizontal ? point.y : point.x * (edge == .left ? -1 : 1)
            }
            let edgePosition = horizontal ? rect.maxY : edge == .left ? -rect.minX : rect.maxX
            func artworkEdge(for protrusion: CGFloat) -> CGFloat {
                edgePosition + protrusion - (42 + protrusion) / 8
            }
            let pendant = pendants[2]
            let pendantRest = pendant.position
            let bulb = try XCTUnwrap(pendant.children.compactMap { $0 as? SKSpriteNode }.last)
            let bulbRest = bulb.position

            scene.cursorProvider = { CGPoint(x: rect.midX, y: rect.midY) }
            configure([icon(at: rest[32], protrusion: -4)])
            scene.update(0)
            XCTAssertEqual(try cablePoints(cable), rest)

            scene.cursorProvider = nil
            let protrusion: CGFloat = horizontal ? 37 : 86
            configure([icon(at: rest[32], protrusion: protrusion), icon(at: rest[64], protrusion: 19)])
            let raised = try cablePoints(cable)
            XCTAssertEqual(outward(raised[32]), artworkEdge(for: protrusion), accuracy: 0.001)
            XCTAssertEqual(outward(raised[64]), artworkEdge(for: 19), accuracy: 0.001)
            XCTAssertEqual(raised[0], rest[0])
            XCTAssertEqual(fastenings[1].position.x, raised[32].x, accuracy: 0.001)
            XCTAssertEqual(fastenings[1].position.y, raised[32].y, accuracy: 0.001)
            XCTAssertEqual(outward(pendant.position), artworkEdge(for: protrusion), accuracy: 0.001)
            let center = bulb.convert(.zero, to: scene)
            XCTAssertEqual(center.x, raised[32].x, accuracy: 0.001)
            XCTAssertLessThan(center.y, raised[32].y)
            XCTAssertEqual(bulb.position, bulbRest)
            let bounds = DecorationLayout.renderBounds(in: rect, arrangement: arrangement, styles: .standard)
            XCTAssertTrue(bounds.contains(pendant.calculateAccumulatedFrame()))

            configure([icon(at: rest[32], protrusion: 8)])
            let shrinking = try cablePoints(cable)
            XCTAssertEqual(outward(shrinking[32]), artworkEdge(for: 8), accuracy: 0.001)
            XCTAssertEqual(shrinking[64], rest[64])

            configure()
            XCTAssertEqual(try cablePoints(cable), rest)
            XCTAssertEqual(pendant.position, pendantRest)
            scene.update(1.0 / 60)
            XCTAssertEqual(try cablePoints(cable), rest)
            XCTAssertEqual(bulb.position, bulbRest)
            XCTAssertEqual(pendant.zRotation, 0)
        }
    }

    func testDockContourBridgesNearbyIconsImmediately() throws {
        let (scene, arrangement, rect, cable, _) = try cableFixture(surface: .dock)
        let rest = try cablePoints(cable)
        let icons = [8, 15].map { index in
            CGRect(x: rest[index].x - 32, y: rect.maxY - 36, width: 64, height: 80)
        }
        scene.configure(
            arrangement, targetRect: rect, visibleRegions: [scene.frame],
            obstacles: icons)
        let raised = try cablePoints(cable)
        XCTAssertEqual(raised[8].y, icons[0].maxY - icons[0].height / 8, accuracy: 0.001)
        XCTAssertGreaterThan(raised[12].y - rest[12].y, 12)
        scene.update(0)
        scene.update(1.0 / 60)
        XCTAssertEqual(try cablePoints(cable), raised)
    }

    func testDockCursorHitsTheBulbsWithoutMovingTheWireOrUsingSavedStiffness() throws {
        func swing(stiffness: Double) throws -> CGFloat {
            let (scene, arrangement, rect, cable, pendants) = try cableFixture(
                cableStiffness: stiffness, suspensionStiffness: stiffness, surface: .dock)
            let rest = try cablePoints(cable)
            let pendant = pendants[4]
            let bulb = try XCTUnwrap(pendant.children.compactMap { $0 as? SKSpriteNode }.last)
            let center = bulb.convert(CGPoint(x: 0, y: -bulb.size.height * 0.1), to: scene)
            var cursor = CGPoint(x: pendant.position.x - 40, y: pendant.position.y)
            let bulbRest = bulb.position
            scene.cursorProvider = { cursor }
            scene.update(0)
            cursor.x += 80
            scene.update(1.0 / 60)
            XCTAssertEqual(pendant.zRotation, 0)
            XCTAssertEqual(bulb.position, bulbRest)

            scene.resetAnimationClock()
            cursor = CGPoint(x: center.x - 40, y: center.y)
            scene.update(0)

            // Keep the sweep in screen coordinates when a Dock geometry update moves its panel.
            let translated = rect.offsetBy(dx: -80, dy: 0)
            scene.configure(arrangement, targetRect: translated, visibleRegions: [scene.frame])
            scene.cursorOrigin.x += 80
            cursor.x -= 80
            scene.update(1.0 / 60)
            XCTAssertEqual(pendant.zRotation, 0)

            cursor.x += 80
            scene.update(2.0 / 60)
            XCTAssertGreaterThan(pendant.zRotation, 0.1)
            XCTAssertEqual(try cablePoints(cable), rest)
            return pendant.zRotation
        }

        XCTAssertEqual(try swing(stiffness: 0.25), try swing(stiffness: 2))
    }

    func testDockIconBetweenBulbsLiftsTheWireOnlyWhenItsArtworkReachesIt() throws {
        let (scene, arrangement, rect, cable, pendants) = try cableFixture(surface: .dock)
        let rest = try cablePoints(cable)
        let center = (pendants[4].position.x + pendants[5].position.x) / 2
        let icon = CGRect(x: center - 8, y: rect.maxY - 57, width: 16, height: 60)
        scene.configure(
            arrangement, targetRect: rect, visibleRegions: [scene.frame],
            obstacles: [icon])
        XCTAssertEqual(try cablePoints(cable), rest)

        let enlarged = CGRect(x: icon.minX, y: icon.minY, width: icon.width, height: 97)
        scene.configure(
            arrangement, targetRect: rect, visibleRegions: [scene.frame],
            obstacles: [enlarged])
        let raised = try cablePoints(cable)
        XCTAssertEqual(raised[18].y, enlarged.maxY - enlarged.height / 8, accuracy: 0.001)
        XCTAssertEqual(raised.first, rest.first)
    }

    func testDockTransitionsPreservePendantsAndSwing() throws {
        let scene = DecorationScene(size: CGSize(width: 1000, height: 300), styles: .standard)
        var rect = CGRect(x: 80, y: 100, width: 700, height: 60)
        let style = Placement(surface: .dock)
        var arrangement = DecorationLayout.arrange(style, in: rect, edge: .top, styles: .standard)
        scene.configure(arrangement, targetRect: rect, visibleRegions: [scene.frame])
        let content = try XCTUnwrap(scene.children.first?.children.first)
        let pendants = content.children.filter { $0.children.contains { $0 is SKSpriteNode } }
        let first = try XCTUnwrap(pendants.first)
        let bulb = try XCTUnwrap(first.children.compactMap { $0 as? SKSpriteNode }.last)
        let center = bulb.convert(CGPoint(x: 0, y: -bulb.size.height * 0.1), to: scene)
        var cursor = CGPoint(x: center.x - 40, y: center.y)
        scene.cursorProvider = { cursor }
        scene.update(0)
        cursor.x += 80
        scene.update(1.0 / 60)
        scene.cursorProvider = nil
        for frame in 2...12 { scene.update(Double(frame) / 60) }
        XCTAssertNotEqual(first.zRotation, 0)
        for step in 1...20 {
            let angle = first.zRotation
            rect.origin.y -= 5
            scene.configure(arrangement, targetRect: rect, visibleRegions: [scene.frame])
            XCTAssertTrue(first.parent === content)
            XCTAssertEqual(first.zRotation, angle)
            let point = content.convert(first.position, to: scene)
            let expected = DecorationLayout.restingPath(in: rect, arrangement: arrangement, styles: .standard).point(
                at: 0)
            XCTAssertEqual(point.x, expected.x, accuracy: 0.001)
            XCTAssertEqual(point.y, expected.y, accuracy: 0.001)
            scene.update(Double(12 + step) / 60)
        }
        let angle = first.zRotation
        rect.size.width += 100
        arrangement = DecorationLayout.arrange(style, in: rect, edge: .top, styles: .standard)
        scene.configure(arrangement, targetRect: rect, visibleRegions: [scene.frame])
        let resized = content.children.filter { $0.children.contains { $0 is SKSpriteNode } }
        XCTAssertGreaterThan(resized.count, pendants.count)
        for (old, current) in zip(pendants, resized) { XCTAssertTrue(old === current) }
        XCTAssertEqual(first.zRotation, angle)
        scene.resetAnimationClock()
        scene.update(100)
        XCTAssertEqual(first.zRotation, angle)
    }
}
