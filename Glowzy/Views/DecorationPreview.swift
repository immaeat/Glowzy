import AppKit
import SpriteKit
import SwiftUI

private final class PreviewSpriteView: DecorationSurfaceView {
    var decoration: Decoration?
    var animationsPaused = false
    var surface: (any SurfaceProvider)?
    var targets: [SurfaceTarget] = []

    override init(frame: NSRect, styles: StyleRegistry) {
        super.init(frame: frame, styles: styles)
        decorationScene.cursorProvider = { [weak self] in
            guard let self, let window = self.window else { return nil }
            let windowPoint = window.convertPoint(fromScreen: NSEvent.mouseLocation)
            return self.convert(windowPoint, from: nil)
        }
    }

    required init?(coder: NSCoder) { nil }

    private var geometry: SurfacePreviewGeometry {
        surface?.previewGeometry(in: bounds, targets: targets) ?? SurfacePreviewGeometry(rect: bounds)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let geometry = geometry
        switch geometry.backdrop {
        case .none: break
        case .plate:
            NSColor.white.withAlphaComponent(0.25).setFill()
            NSBezierPath(roundedRect: geometry.rect, xRadius: 14, yRadius: 14).fill()
        case .menuBar:
            NSColor.white.withAlphaComponent(0.25).setFill()
            geometry.rect.fill()
        case .window: drawWindow(in: geometry.rect)
        }
    }

    /// A window whose lower part runs out of the picture.
    private func drawWindow(in rect: CGRect) {
        let frame = CGRect(x: rect.minX, y: rect.minY - 20, width: rect.width, height: rect.height + 20)
        NSColor.windowBackgroundColor.setFill()
        NSBezierPath(roundedRect: frame, xRadius: 14, yRadius: 14).fill()
        for (index, color) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
            color.setFill()
            NSBezierPath(
                ovalIn: CGRect(x: rect.minX + 14 + CGFloat(index) * 18, y: rect.maxY - 24, width: 11, height: 11)
            ).fill()
        }
    }

    override func layout() {
        super.layout()
        refresh()
    }

    func refresh() {
        guard let decoration, let surface, bounds.width > 0, bounds.height > 0 else { return }
        let geometry = geometry
        let arrangement = DecorationLayout.arrange(
            decoration, in: geometry.rect, edge: geometry.edge, styles: styles, behavior: surface.descriptor.behavior)
        needsDisplay = true
        configure(
            arrangement, targetRect: geometry.rect, regions: [bounds], paused: animationsPaused)
    }
}

/// Draws a decoration in the settings window with the renderer the overlays use.
struct DecorationPreview: NSViewRepresentable {
    var decoration: Decoration
    var styles: StyleRegistry
    var surface: any SurfaceProvider
    var targets: [SurfaceTarget] = []
    var paused = false

    func makeNSView(context: Context) -> NSView {
        let view = PreviewSpriteView(frame: .zero, styles: styles)
        view.decoration = decoration
        view.surface = surface
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let view = nsView as? PreviewSpriteView else { return }
        view.decoration = decoration
        view.animationsPaused = paused
        view.surface = surface
        view.targets = targets
        view.refresh()
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: ()) {
        (nsView as? PreviewSpriteView)?.stopRendering()
    }
}
