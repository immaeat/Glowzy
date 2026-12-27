import AppKit
@testable import Glowzy

extension SurfaceID {
    static let builtIn: [SurfaceID] = [.window, .menuBar, .dock]
}

extension SurfaceBehavior {
    @MainActor
    static func builtIn(_ id: SurfaceID) -> SurfaceBehavior {
        id == .dock ? DockSurfaceProvider.behavior : SurfaceBehavior()
    }
}

extension DecorationLayout {
    /// Fits a placement with the behavior of its built-in surface.
    @MainActor
    static func arrange(
        _ placement: Placement, in rect: CGRect, edge: AttachmentEdge, styles: StyleRegistry
    ) -> DecorationArrangement {
        arrange(placement.decoration, in: rect, edge: edge, styles: styles, behavior: .builtIn(placement.surface))
    }
}

extension DesktopSnapshot {
    /// Builds a snapshot the way the built-in providers publish it.
    @MainActor
    static func desktop(
        screens: [ScreenTarget], windows: [WindowTarget] = [], records: [WindowRecord] = [],
        applicationPIDs: Set<pid_t>? = nil, dockFrame: CGRect? = nil, dockLayoutLength: CGFloat? = nil,
        dockVisible: Bool = true, dockIconFrames: [CGRect] = []
    ) -> DesktopSnapshot {
        let dock = DockSurfaceProvider.State(
            frame: dockFrame, visible: dockVisible, restingLength: dockLayoutLength, iconFrames: dockIconFrames)
        return DesktopSnapshot(
            screens: screens, records: records,
            targets: [
                .menuBar: MenuBarSurfaceProvider().targets(screens: screens),
                .dock: DockSurfaceProvider().targets(for: dock, screens: screens),
                .window: WindowSurfaceProvider().targets(
                    for: windows, screens: screens, records: records, applicationPIDs: applicationPIDs),
            ])
    }
}
