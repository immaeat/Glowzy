import SpriteKit
import XCTest
@testable import Glowzy

@MainActor
extension XCTestCase {
    func cursorCollisionFixture(
        reaction: Double = 1, shape: OrnamentStyleID = .drop, scale: Double = 1, suspensionStiffness: Double = 1,
        cableStiffness: Double = 1, styles: StyleRegistry = .standard
    ) throws
        -> (scene: DecorationScene, pendant: SKNode, center: CGPoint)
    {
        let scene = DecorationScene(size: CGSize(width: 800, height: 300), styles: styles)
        var decoration = Decoration()
        decoration.reaction = reaction
        decoration.ornamentStyle = shape
        decoration.ornamentScale = scale
        decoration.strandScale = scale
        decoration.speed = 0
        decoration.suspensionStiffness = suspensionStiffness
        decoration.cableStiffness = cableStiffness
        scene.configure(
            DecorationArrangement(
                decoration: decoration, edge: .top, behavior: SurfaceBehavior(), ornamentCount: 1, span: 0.9, drop: 6,
                sag: 0),
            targetRect: CGRect(x: 50, y: 100, width: 700, height: 100), visibleRegions: [scene.frame])
        let content = try XCTUnwrap(scene.children.first?.children.first)
        let pendant = try XCTUnwrap(content.childNode(withName: "pendant"))
        let metrics = try XCTUnwrap(styles.ornament(for: decoration)?.variants.first).metrics(brightnessBoost: 0)
        let origin = -metrics.suspensionLength(automatic: 6) - metrics.centerOffset
        let center = pendant.convert(
            CGPoint(x: metrics.contactCenter.x, y: origin + metrics.contactCenter.y), to: scene)
        return (scene, pendant, center)
    }

    func cableFixture(
        width: Double = 300, edge: AttachmentEdge = .top, cableStiffness: Double = 1, suspensionStiffness: Double = 1,
        surface: SurfaceID = .window
    ) throws
        -> (
            scene: DecorationScene, arrangement: DecorationArrangement, rect: CGRect, cable: SKShapeNode,
            pendants: [SKNode]
        )
    {
        let scene = DecorationScene(size: CGSize(width: 1000, height: 900), styles: .standard)
        var decoration = Decoration()
        decoration.speed = 0
        decoration.reaction = 1
        decoration.cableStiffness = cableStiffness
        decoration.suspensionStiffness = suspensionStiffness
        let arrangement = DecorationArrangement(
            decoration: decoration, edge: edge, behavior: .builtIn(surface), ornamentCount: 9, span: 1, drop: 6, sag: 0)
        let rect = CGRect(x: 100, y: 200, width: width, height: width)
        scene.configure(arrangement, targetRect: rect, visibleRegions: [scene.frame])
        let content = try XCTUnwrap(scene.children.first?.children.first)
        let cable = try XCTUnwrap(content.childNode(withName: "cable") as? SKShapeNode)
        let pendants = content["pendant"]
        return (scene, arrangement, rect, cable, pendants)
    }

    func cablePoints(_ cable: SKShapeNode) throws -> [CGPoint] {
        var points: [CGPoint] = []
        try XCTUnwrap(cable.path).applyWithBlock { element in
            if element.pointee.type == .moveToPoint || element.pointee.type == .addLineToPoint {
                points.append(element.pointee.points[0])
            }
        }
        return points
    }

    func strikeCable(scene: DecorationScene, point: CGPoint, duration: TimeInterval = 1.0 / 60) {
        var cursor = CGPoint(x: point.x, y: point.y + 8)
        scene.cursorProvider = { cursor }
        scene.update(0)
        cursor.y = point.y - 4
        scene.update(duration)
        scene.cursorProvider = { nil }
    }
}

extension StyleRegistry {
    /// The built-in styles and a pennant drawn without sprites, light or a string.
    static let withPennant = StyleRegistry(ornaments: builtInOrnaments + [PennantStyle()])
}

struct PennantStyle: OrnamentStyle {
    let id = OrnamentStyleID(rawValue: "test.pennant")
    let title: LocalizedStringResource = "Pennant"
    let usesLight = false

    func metrics(brightnessBoost: Double) -> OrnamentMetrics {
        OrnamentMetrics(
            size: CGSize(width: 24, height: 28), centerOffset: 14, contactCenter: .zero, contactRadius: 11,
            visualRadius: 20, suspensionLength: 0, suspension: .hidden, minimumSpacing: 26)
    }

    func makeVisual() -> any OrnamentVisual { PennantVisual() }
}

private final class PennantVisual: OrnamentVisual {
    private let shape = SKShapeNode(rectOf: CGSize(width: 24, height: 28))
    var nodes: [SKNode] { [shape] }
    var position: CGPoint {
        get { shape.position }
        set { shape.position = newValue }
    }

    func configure(color: OrnamentColor, brightnessBoost: Double) { shape.fillColor = color.nsColor }
}
