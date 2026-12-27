import AppKit

/// Decorates the lower edge of the menu bar on every display that shows one.
final class MenuBarSurfaceProvider: SurfaceProvider {
    private static let minimumHeight: CGFloat = 5

    let descriptor = SurfaceDescriptor(
        id: .menuBar, title: "Menu bar", symbol: "menubar.rectangle", enableTitle: "Decorate the menu bar",
        unavailableStatus: "The menu bar is hidden or the display is off")

    func targets(in context: SurfaceContext) -> [SurfaceTarget] { targets(screens: context.screens) }

    func previewGeometry(in area: CGRect, targets: [SurfaceTarget]) -> SurfacePreviewGeometry {
        let height = min(area.height, 28)
        return SurfacePreviewGeometry(
            rect: CGRect(x: area.minX, y: area.maxY - height, width: area.width, height: height), edge: .bottom,
            backdrop: .menuBar)
    }

    func targets(screens: [ScreenTarget]) -> [SurfaceTarget] {
        screens.compactMap { screen in
            let height = screen.frame.maxY - screen.visibleFrame.maxY
            guard height > Self.minimumHeight else { return nil }
            return SurfaceTarget(
                id: descriptor.id.rawValue,
                frame: CGRect(
                    x: screen.frame.minX, y: screen.visibleFrame.maxY, width: screen.frame.width, height: height),
                screen: screen, edge: .bottom, level: .statusBar, behavior: descriptor.behavior,
                occluders: screen.cameraExclusion.map { [$0] } ?? [])
        }
    }
}
