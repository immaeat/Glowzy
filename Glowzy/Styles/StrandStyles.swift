import AppKit
import SpriteKit

struct WireStrandStyle: StrandStyle {
    let id = StrandStyleID.wire
    let title: LocalizedStringResource = "Wire"
    let outset: CGFloat = 2
    let contactRadius: CGFloat = 1.1

    func makeVisual() -> any StrandVisual { WireStrandVisual() }
}

/// A cable with a pin at every fastening. Other strand styles can draw on top of it.
final class WireStrandVisual: StrandVisual {
    private let cable = SKShapeNode()
    private var fastenings: [SKShapeNode] = []
    private weak var parent: SKNode?
    private var color = NSColor.black
    private var stroke = NSColor.black
    private var pinPath: CGPath?

    init() {
        cable.name = "cable"
        cable.lineCap = .round
        cable.zPosition = -1
    }

    func attach(to parent: SKNode) {
        self.parent = parent
        parent.addChild(cable)
        for fastening in fastenings { parent.addChild(fastening) }
    }

    func configure(_ appearance: StrandAppearance) {
        let color = appearance.color
        let scale = appearance.scale
        self.color = color
        stroke = color.blended(withFraction: 0.3, of: .white) ?? color
        cable.strokeColor = color
        cable.lineWidth = 2.2 * scale
        let radius = 1.6 * scale
        let bounds = CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2)
        pinPath = CGPath(ellipseIn: bounds, transform: nil)
        for fastening in fastenings { configureFastening(fastening) }
    }

    func update(_ path: StrandPath) {
        guard !path.points.isEmpty, let parent else { return }
        cable.path = path.cgPath

        let positions = path.fastenings
        let count = positions.count
        if fastenings.count > count {
            for fastening in fastenings[count...] { fastening.removeFromParent() }
            fastenings.removeLast(fastenings.count - count)
        }
        while fastenings.count < count {
            let fastening = SKShapeNode()
            fastening.name = "fastening"
            fastening.lineWidth = 0.7
            configureFastening(fastening)
            parent.addChild(fastening)
            fastenings.append(fastening)
        }
        for (index, fastening) in fastenings.enumerated() {
            fastening.position = positions[index]
        }
    }

    private func configureFastening(_ node: SKShapeNode) {
        node.path = pinPath
        node.fillColor = color
        node.strokeColor = stroke
    }
}
