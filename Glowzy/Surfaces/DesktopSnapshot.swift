import AppKit

/// A connected display in AppKit screen coordinates.
nonisolated struct ScreenTarget: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var frame: CGRect
    var visibleFrame: CGRect
    var cameraExclusion: CGRect?
}

/// Describes an on-screen WindowServer entry, with bounds converted to AppKit coordinates.
nonisolated struct WindowRecord: Equatable, Sendable {
    private static let normalLayer = 0
    private static let minimumVisibleAlpha = 0.01

    var number: CGWindowID
    var pid: pid_t
    var frame: CGRect
    var layer: Int
    var alpha: Double

    var isVisible: Bool { alpha > Self.minimumVisibleAlpha }
    var isOnNormalLayer: Bool { layer == Self.normalLayer }
    var isVisibleOnNormalLayer: Bool { isOnNormalLayer && isVisible }
}

/// One presentation of a surface on one display. All frames use AppKit screen coordinates.
struct SurfaceTarget: Equatable {
    /// Identifies the surface instance, for example one window. It must stay the same while the instance lives.
    var id: String
    var frame: CGRect
    var screen: ScreenTarget
    /// The edge of `frame` the strand is fastened to.
    var edge: AttachmentEdge
    var level: NSWindow.Level
    var behavior: SurfaceBehavior
    var keepsPanelSizeAtScreenEdge = false
    /// Areas that cover the surface. The decoration is not drawn over them.
    var occluders: [CGRect] = []
    var isVisible = true
    /// The edge length used to count ornaments, when the current frame stretches temporarily.
    var restingLength: CGFloat?
    /// Shapes that push the strand outward. Used when the surface does not swing.
    var obstacles: [CGRect] = []
    var applicationID: String?
    /// A thickness the settings preview imitates. Settings refresh when it changes.
    var previewThickness: CGFloat?

    @MainActor
    func arrange(_ decoration: Decoration, styles: StyleRegistry) -> DecorationArrangement {
        DecorationLayout.arrange(
            decoration, in: frame, edge: edge, styles: styles, behavior: behavior, restingLength: restingLength)
    }
}

nonisolated struct TrackedApplication: Equatable, Sendable {
    var pid: pid_t
    var bundleID: String?
    var name: String?
    var isRegular: Bool
    var isHidden: Bool
}

/// The running applications, with the parts every geometry frame needs worked out once.
struct RunningApplications {
    let all: [TrackedApplication]
    /// Processes whose windows can cover a decoration: regular applications that are not hidden, and Glowzy itself.
    let visiblePIDs: Set<pid_t>
    /// Names of regular applications by bundle identifier, without Glowzy itself.
    let names: [String: String]

    init(_ all: [TrackedApplication] = []) {
        self.all = all
        let ownPID = ProcessInfo.processInfo.processIdentifier
        // Glowzy is a menu bar app, so macOS does not count it as regular, but its settings window is an ordinary one.
        visiblePIDs = Set(all.lazy.filter { ($0.isRegular || $0.pid == ownPID) && !$0.isHidden }.map(\.pid))
        names = all.reduce(into: [:]) { result, app in
            guard app.isRegular, app.pid != ownPID, let bundleID = app.bundleID
            else { return }
            result[bundleID] = app.name ?? bundleID
        }
    }
}

/// Captures desktop geometry in AppKit screen coordinates. Records are ordered front to back.
struct DesktopSnapshot: Equatable {
    var screens: [ScreenTarget] = []
    var records: [WindowRecord] = []
    var targets: [SurfaceID: [SurfaceTarget]] = [:]
    var fullScreenIDs = Set<String>()
    /// Names of running applications by bundle identifier, for the application filter.
    var runningApplications: [String: String] = [:]
}
