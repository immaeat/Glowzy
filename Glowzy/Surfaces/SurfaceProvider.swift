import AppKit

/// The fixed facts about a surface. The settings screens are built from them.
struct SurfaceDescriptor {
    var id: SurfaceID
    /// Shown in the sidebar.
    var title: LocalizedStringResource
    /// An SF Symbol name for the sidebar.
    var symbol: String
    /// The label of the switch that turns the decoration on.
    var enableTitle: LocalizedStringResource
    /// Explains why nothing is drawn while the surface has no visible target.
    var unavailableStatus: LocalizedStringResource
    var requiresAccessibility = false
    /// Disables the switch and offers to grant access until Accessibility is allowed.
    var gatesSwitchOnAccessibility = false
    /// Lets the user limit the decoration to chosen applications. Targets then need an `applicationID`.
    var supportsApplicationFilter = false
    var behavior = SurfaceBehavior()
}

/// The desktop state shared with every provider.
struct SurfaceContext {
    var screens: [ScreenTarget] = []
    /// On-screen windows from front to back.
    var records: [WindowRecord] = []
    /// When `records` were read, in system uptime.
    var recordsTime: TimeInterval = 0
    /// Whether the user may be dragging a window right now.
    var isPointerPressed = false
    var applications = RunningApplications()
    var primaryHeight: CGFloat = 0
    var accessibilityGranted = false
    var isDecorating = false
    var enabledSurfaces: Set<SurfaceID> = []
}

enum SurfaceEvent {
    /// Screens or applications changed, or the periodic rediscovery fired. A good time for Accessibility reads.
    case discovery
    /// A new WindowServer sample arrived, possibly on every display frame. Keep the work small.
    case geometry
    /// A provider finished an asynchronous read. Publish cached results without starting another read.
    case cached
}

/// The rectangle that stands in for the surface in the settings preview.
struct SurfacePreviewGeometry {
    var rect: CGRect
    var edge: AttachmentEdge = .top
    var backdrop = Backdrop.none

    /// The stand-in for the surface that is drawn behind the decoration.
    enum Backdrop {
        case none
        case plate
        case menuBar
        case window
    }
}

/// Finds one kind of surface on the desktop.
@MainActor
protocol SurfaceProvider: AnyObject {
    var descriptor: SurfaceDescriptor { get }

    /// Reads whatever the event allows. Call `onChange` when an asynchronous read brings new data.
    func update(context: SurfaceContext, event: SurfaceEvent, onChange: @escaping () -> Void)
    /// Where the surface currently is, one entry per display it appears on. Must not start any reads.
    func targets(in context: SurfaceContext) -> [SurfaceTarget]
    /// Cancels pending reads and forgets everything.
    func reset()
    func previewGeometry(in area: CGRect, targets: [SurfaceTarget]) -> SurfacePreviewGeometry
}

extension SurfaceProvider {
    func update(context: SurfaceContext, event: SurfaceEvent, onChange: @escaping () -> Void) {}

    func reset() {}

    func previewGeometry(in area: CGRect, targets: [SurfaceTarget]) -> SurfacePreviewGeometry {
        SurfacePreviewGeometry(rect: area)
    }
}
