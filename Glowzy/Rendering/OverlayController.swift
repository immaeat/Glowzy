import AppKit
import QuartzCore
import SpriteKit

private final class DecorationPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // A moving panel can extend beyond a display while its contents are clipped to that display.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

enum SurfacePresentation: Equatable {
    case fullScreen
    case visible
}

/// Reuses a click-through panel for each placement, target, and display.
@MainActor
final class OverlayController {
    private static let hiddenOverlayLifetime: TimeInterval = 30
    private static let maximumHiddenOverlays = 32

    private struct OverlayKey: Hashable {
        let placementID: UUID
        let targetID: String
        let screenID: String
    }

    private final class Overlay {
        let panel: DecorationPanel
        let view: DecorationSurfaceView
        var lastVisible = Date.timeIntervalSinceReferenceDate
        var isPresented = false
        var isPrepared = false

        init(panel: DecorationPanel, view: DecorationSurfaceView) {
            self.panel = panel
            self.view = view
        }
    }

    private let styles: StyleRegistry
    private var overlays: [OverlayKey: Overlay] = [:]
    var windowNumbers: Set<CGWindowID> {
        Set(overlays.values.compactMap { CGWindowID(exactly: $0.panel.windowNumber) })
    }

    init(styles: StyleRegistry) {
        self.styles = styles
    }

    /// Applies the latest desktop geometry, keeping hidden panels warm for transient targets.
    @discardableResult
    func synchronize(
        settings: GlowzySettings, snapshot: DesktopSnapshot, sessionActive: Bool
    ) -> [UUID: SurfacePresentation] {
        guard !settings.isHidden, sessionActive else {
            for overlay in overlays.values { hide(overlay) }
            return [:]
        }
        let now = Date.timeIntervalSinceReferenceDate
        var live = Set<OverlayKey>()
        var presentation: [UUID: SurfacePresentation] = [:]
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        let windowApplicationIDs = settings.windowApplicationIDs
        for placement in settings.placements where placement.isEnabled {
            for target in TargetResolver.resolve(
                placement: placement, snapshot: snapshot, windowApplicationIDs: windowApplicationIDs)
            {
                let screen = target.screen
                let arrangement = target.arrange(placement.decoration, styles: styles)
                let padded = DecorationLayout.renderBounds(in: target.frame, arrangement: arrangement, styles: styles)
                let visibleFrame = padded.intersection(screen.frame)
                // Moving across a screen edge must not resize the backing surface or relayout the ornaments.
                let frame = (target.keepsPanelSizeAtScreenEdge ? padded : visibleFrame).integral
                let key = OverlayKey(placementID: placement.id, targetID: target.id, screenID: screen.id)
                guard !visibleFrame.isEmpty, !visibleFrame.isNull else { continue }
                live.insert(key)
                let overlay = overlays[key] ?? makeOverlay()
                overlays[key] = overlay
                if overlay.panel.level != target.level { overlay.panel.level = target.level }
                if overlay.panel.frame.size != frame.size {
                    overlay.panel.setFrame(frame, display: false)
                } else if overlay.panel.frame.origin != frame.origin {
                    overlay.panel.setFrameOrigin(frame.origin)
                }
                let localTarget = target.frame.offsetBy(dx: -frame.minX, dy: -frame.minY)
                let obstacles = target.obstacles.map { $0.offsetBy(dx: -frame.minX, dy: -frame.minY) }
                let regions = ScreenGeometry.visibleRegions(in: visibleFrame, occludedBy: target.occluders)
                overlay.view.configure(
                    arrangement, targetRect: localTarget,
                    regions: regions.map { $0.offsetBy(dx: -frame.minX, dy: -frame.minY) },
                    paused: settings.isPaused, obstacles: obstacles)
                overlay.view.decorationScene.cursorOrigin = frame.origin
                overlay.view.decorationScene.cursorProvider = {
                    let point = NSEvent.mouseLocation
                    return CGPoint(x: point.x - frame.minX, y: point.y - frame.minY)
                }
                if !overlay.isPrepared {
                    // Upload textures while the surface is still hidden, before its first visible frame.
                    _ = overlay.view.spriteView.texture(from: overlay.view.decorationScene)
                    overlay.isPrepared = true
                }
                guard target.isVisible else {
                    hide(overlay)
                    continue
                }
                if snapshot.fullScreenIDs.contains(screen.id) {
                    if presentation[placement.id] == nil { presentation[placement.id] = .fullScreen }
                    hide(overlay)
                    continue
                }
                guard !regions.isEmpty else {
                    hide(overlay)
                    continue
                }
                presentation[placement.id] = .visible
                overlay.lastVisible = now
                overlay.view.spriteView.isPaused = false
                if !overlay.isPresented {
                    overlay.view.decorationScene.resetAnimationClock()
                    overlay.panel.orderFrontRegardless()
                    overlay.isPresented = true
                }
            }
        }
        let enabledIDs = Set(settings.placements.filter(\.isEnabled).map(\.id))
        for key in Array(overlays.keys) where !live.contains(key) {
            guard let overlay = overlays[key] else { continue }
            hide(overlay)
            if !enabledIDs.contains(key.placementID) || now - overlay.lastVisible > Self.hiddenOverlayLifetime {
                closeOverlay(for: key)
            }
        }
        // Bound the warm cache when applications create many short-lived windows.
        let hidden = overlays.filter { !$0.value.isPresented }.sorted { $0.value.lastVisible < $1.value.lastVisible }
        for (key, _) in hidden.prefix(max(0, hidden.count - Self.maximumHiddenOverlays)) {
            closeOverlay(for: key)
        }
        return presentation
    }

    func closeAll() {
        for key in Array(overlays.keys) { closeOverlay(for: key) }
    }

    private func closeOverlay(for key: OverlayKey) {
        guard let overlay = overlays.removeValue(forKey: key) else { return }
        overlay.view.stopRendering()
        overlay.panel.close()
    }

    private func hide(_ overlay: Overlay) {
        overlay.view.spriteView.isPaused = true
        if overlay.isPresented {
            overlay.panel.orderOut(nil)
            overlay.isPresented = false
        }
    }

    private func makeOverlay() -> Overlay {
        let panel = DecorationPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.ignoresMouseEvents = true
        panel.animationBehavior = .none
        panel.collectionBehavior = [.canJoinAllSpaces, .transient, .ignoresCycle]
        let view = DecorationSurfaceView(frame: .zero, styles: styles)
        view.autoresizingMask = [.width, .height]
        panel.contentView = view
        return Overlay(panel: panel, view: view)
    }
}
