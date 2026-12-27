import AppKit

/// Decorates the edge of the Dock that faces the desktop and lets magnified icons push the strand.
final class DockSurfaceProvider: SurfaceProvider {
    private static let iconFrameLifetime: TimeInterval = 0.2
    private static let maximumTileSize: CGFloat = 128

    static let behavior = SurfaceBehavior(
        swings: false, allowsSag: false, movesUnderPointer: true, keepsOrnamentsAboveBottom: true,
        obstacleReach: maximumTileSize)

    typealias Read = (CGFloat, pid_t, Bool) async -> DockAccessibilityReader.Reading?

    /// The Dock as last observed.
    struct State: Equatable {
        var frame: CGRect?
        var visible = false
        var restingLength: CGFloat?
        var iconFrames: [CGRect] = []
    }

    let descriptor = SurfaceDescriptor(
        id: .dock, title: "Dock", symbol: "dock.rectangle", enableTitle: "Decorate the Dock",
        unavailableStatus: "The Dock is hidden or unavailable", requiresAccessibility: true,
        behavior: DockSurfaceProvider.behavior)

    private(set) var state = State()
    private let read: Read
    private let sampling = SingleFlightRead()
    private var tracking = DockTracking()
    private var pid: pid_t?
    private var referenceFrame: CGRect?
    private var icons: [CGRect] = []
    private var lastIconUpdate: TimeInterval = 0

    convenience init() {
        let reader = DockAccessibilityReader()
        self.init { await reader.read(primaryHeight: $0, dockPID: $1, includeIcons: $2) }
    }

    init(read: @escaping Read) {
        self.read = read
    }

    func targets(in context: SurfaceContext) -> [SurfaceTarget] { targets(for: state, screens: context.screens) }

    func targets(for state: State, screens: [ScreenTarget]) -> [SurfaceTarget] {
        guard let frame = state.frame else { return [] }
        return screens.filter { $0.frame.intersects(frame) }.map { screen in
            SurfaceTarget(
                id: descriptor.id.rawValue, frame: frame, screen: screen,
                edge: Self.attachmentEdge(for: frame, on: screen), level: .statusBar, behavior: descriptor.behavior,
                keepsPanelSizeAtScreenEdge: true, occluders: screen.cameraExclusion.map { [$0] } ?? [],
                isVisible: state.visible, restingLength: state.restingLength,
                obstacles: state.visible ? state.iconFrames : [], previewThickness: min(frame.width, frame.height))
        }
    }

    /// Chooses the Dock edge facing the desktop.
    static func attachmentEdge(for dock: CGRect, on screen: ScreenTarget) -> AttachmentEdge {
        guard dock.height > dock.width else { return .top }
        return dock.midX < screen.frame.midX ? .right : .left
    }

    func previewGeometry(in area: CGRect, targets: [SurfaceTarget]) -> SurfacePreviewGeometry {
        let area = area.insetBy(dx: min(24, area.width / 8), dy: min(12, area.height / 8))
        if let dock = targets.first, dock.frame.height > dock.frame.width {
            let width = min(area.width, dock.frame.width)
            let rect = CGRect(x: area.midX - width / 2, y: area.minY, width: width, height: area.height)
            return SurfacePreviewGeometry(rect: rect, edge: dock.edge, backdrop: .plate)
        }
        let height = min(area.height * 0.4, targets.first?.frame.height ?? 48)
        return SurfacePreviewGeometry(
            rect: CGRect(x: area.minX, y: area.minY, width: area.width, height: height), backdrop: .plate)
    }

    func update(context: SurfaceContext, event: SurfaceEvent, onChange: @escaping () -> Void) {
        if event == .discovery {
            let dockPID =
                context.accessibilityGranted && context.enabledSurfaces.contains(descriptor.id)
                    && context.primaryHeight > 0
                ? context.applications.all.first { $0.bundleID == "com.apple.dock" }?.pid : nil
            if pid != dockPID {
                reset()
                pid = dockPID
            }
        }
        state = State()
        guard let pid else { return }
        let geometry = tracking.geometry(
            records: context.records, pid: pid, referenceFrame: referenceFrame, screens: context.screens.map(\.frame))
        if !geometry.visible || ProcessInfo.processInfo.systemUptime - lastIconUpdate > Self.iconFrameLifetime {
            icons.removeAll()
        }
        state = State(
            frame: geometry.frame, visible: geometry.visible, restingLength: tracking.layoutLength, iconFrames: icons)
        if event == .discovery || (event == .geometry && (geometry.visible || geometry.needsAccessibilityFrames)) {
            sample(
                height: context.primaryHeight, pid: pid,
                includeIcons: context.isDecorating && geometry.visible && geometry.frame != nil, onChange: onChange)
        }
    }

    func reset() {
        sampling.cancel()
        state = State()
        pid = nil
        referenceFrame = nil
        tracking = DockTracking()
        icons.removeAll()
        lastIconUpdate = 0
    }

    private func sample(height: CGFloat, pid: pid_t, includeIcons: Bool, onChange: @escaping () -> Void) {
        sampling.start(priority: .high) { [read] in
            await read(height, pid, includeIcons)
        } deliver: { [weak self] reading in
            guard let self, let reading, self.referenceFrame != reading.frame || reading.iconFrames != nil else {
                return
            }
            self.referenceFrame = reading.frame
            self.tracking.updateLayout(frame: reading.frame, iconFrames: reading.iconFrames)
            if let icons = reading.iconFrames {
                self.icons = icons
                self.lastIconUpdate = ProcessInfo.processInfo.systemUptime
            }
            onChange()
        }
    }
}
