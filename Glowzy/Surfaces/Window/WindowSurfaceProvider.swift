import AppKit
import ApplicationServices

/// Decorates the upper edge of the standard windows of running applications.
final class WindowSurfaceProvider: SurfaceProvider {
    private static let rediscoveryInterval: Duration = .milliseconds(50)
    private static let rediscoveryAttemptCount = 5
    private static let observerMessagingTimeout: Float = 0.08

    typealias Read = (WindowDiscoveryRequest) async -> WindowDiscovery

    let descriptor = SurfaceDescriptor(
        id: .window, title: "Windows", symbol: "macwindow", enableTitle: "Decorate windows",
        unavailableStatus: "Waiting for visible windows", requiresAccessibility: true, gatesSwitchOnAccessibility: true,
        supportsApplicationFilter: true)

    /// The windows currently on screen, from front to back.
    private(set) var windows: [WindowTarget] = []
    private let read: Read
    /// Every open window seen so far, including those on other Spaces.
    private(set) var knownWindows: [CGWindowID: WindowTarget] = [:]
    /// Windows from the latest read that WindowServer had not published yet.
    private var pendingWindows: [WindowTarget] = []
    private var apps: [ApplicationDescriptor] = []
    private var activePIDs = Set<pid_t>()
    private var records: [WindowRecord] = []
    /// Recent movement of the visible windows. Empty unless the pointer is pressed.
    private var motions: [CGWindowID: WindowMotion] = [:]
    private var primaryHeight: CGFloat = 0
    private var observers: [pid_t: AXObserver] = [:]
    private let discovery = SingleFlightRead()
    private var rediscovery: Task<Void, Never>?
    private var onChange: (() -> Void)?

    convenience init() {
        let reader = WindowAccessibilityReader()
        self.init { await reader.read($0) }
    }

    init(read: @escaping Read) {
        self.read = read
    }

    func targets(in context: SurfaceContext) -> [SurfaceTarget] {
        let windows = windows.map { window in
            guard let offset = motions[window.number]?.offset else { return window }
            var window = window
            window.frame = window.frame.offsetBy(dx: offset.dx, dy: offset.dy)
            return window
        }
        return targets(
            for: windows, screens: context.screens, records: context.records,
            applicationPIDs: context.applications.visiblePIDs)
    }

    func targets(
        for windows: [WindowTarget], screens: [ScreenTarget], records: [WindowRecord], applicationPIDs: Set<pid_t>?
    ) -> [SurfaceTarget] {
        windows.flatMap { window in
            // Higher system windows already composite above the panel.
            let front = records.prefix(window.order).filter {
                $0.isVisibleOnNormalLayer && (applicationPIDs?.contains($0.pid) ?? true)
            }.map(\.frame)
            return screens.filter { $0.frame.intersects(window.frame) }.map { screen in
                SurfaceTarget(
                    id: window.id, frame: window.frame, screen: screen, edge: .top, level: .floating,
                    behavior: descriptor.behavior, keepsPanelSizeAtScreenEdge: true,
                    occluders: front + (screen.cameraExclusion.map { [$0] } ?? []), applicationID: window.bundleID)
            }
        }
    }

    func previewGeometry(in area: CGRect, targets: [SurfaceTarget]) -> SurfacePreviewGeometry {
        SurfacePreviewGeometry(
            rect: CGRect(
                x: area.minX, y: area.minY, width: area.width, height: area.height * 0.82
            ).insetBy(dx: min(48, area.width / 8), dy: 0),
            backdrop: .window)
    }

    func update(context: SurfaceContext, event: SurfaceEvent, onChange: @escaping () -> Void) {
        records = context.records
        primaryHeight = context.primaryHeight
        let isTracking =
            context.enabledSurfaces.contains(descriptor.id) && context.accessibilityGranted && context.isDecorating
        if event == .discovery {
            if isTracking, context.primaryHeight > 0 {
                apps = context.applications.all.compactMap { app in
                    guard app.isRegular, !app.isHidden, app.pid != ProcessInfo.processInfo.processIdentifier,
                        let bundleID = app.bundleID
                    else { return nil }
                    return ApplicationDescriptor(pid: app.pid, bundleID: bundleID)
                }
                activePIDs = Set(apps.map(\.pid))
                knownWindows = knownWindows.filter { activePIDs.contains($0.value.pid) }
                synchronizeObservers(apps: apps)
                self.onChange = onChange
                discover()
            } else {
                reset()
            }
        }
        windows = []
        guard isTracking else { return }
        windows = WindowTracking.visibleWindows(known: knownWindows.values + pendingWindows, records: records)
        for window in windows { knownWindows[window.number] = window }
        trackMotion(context: context)
    }

    /// Only a drag is predicted. Windows moved by an animation or a shortcut stop too abruptly.
    private func trackMotion(context: SurfaceContext) {
        guard context.isPointerPressed else {
            motions.removeAll()
            return
        }
        var next: [CGWindowID: WindowMotion] = [:]
        for window in windows {
            var motion = motions[window.number] ?? WindowMotion()
            motion.observe(window.frame, at: context.recordsTime)
            next[window.number] = motion
        }
        motions = next
    }

    isolated deinit {
        // Observers hold an unretained reference to this provider.
        synchronizeObservers(apps: [])
    }

    func reset() {
        discovery.cancel()
        windows.removeAll()
        motions.removeAll()
        rediscovery?.cancel()
        rediscovery = nil
        synchronizeObservers(apps: [])
        knownWindows.removeAll()
        pendingWindows.removeAll()
        apps.removeAll()
        activePIDs.removeAll()
        onChange = nil
    }

    private func discover() {
        guard !apps.isEmpty else { return }
        let request = WindowDiscoveryRequest(
            apps: apps, records: records, primaryHeight: primaryHeight, known: Set(knownWindows.keys))
        discovery.start { [read] in
            await read(request)
        } deliver: { [weak self] discovery in
            guard let self else { return }
            for number in discovery.closed { self.knownWindows[number] = nil }
            let found = discovery.windows.filter { self.activePIDs.contains($0.pid) }
            self.pendingWindows = found.filter { $0.number == 0 }
            for window in found where window.number != 0 { self.knownWindows[window.number] = window }
            self.onChange?()
        }
    }

    private func scheduleRediscovery() {
        rediscovery?.cancel()
        rediscovery = Task { [weak self] in
            for _ in 0..<Self.rediscoveryAttemptCount {
                try? await Task.sleep(for: Self.rediscoveryInterval)
                guard !Task.isCancelled, let self else { return }
                self.discover()
            }
        }
    }

    private func synchronizeObservers(apps: [ApplicationDescriptor]) {
        let livePIDs = Set(apps.map(\.pid))
        for pid in Array(observers.keys) where !livePIDs.contains(pid) {
            if let observer = observers.removeValue(forKey: pid) {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            }
        }
        for app in apps where observers[app.pid] == nil {
            var observer: AXObserver?
            let callback: AXObserverCallback = { _, _, notification, context in
                guard let context else { return }
                let service = Unmanaged<WindowSurfaceProvider>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated {
                    // Display-linked geometry handles movement without re-enumerating AX windows on every drag event.
                    if notification as String == kAXWindowMovedNotification
                        || notification as String == kAXWindowResizedNotification
                    {
                        return
                    }
                    if notification as String == kAXWindowCreatedNotification
                        || notification as String == kAXWindowDeminiaturizedNotification
                    {
                        service.scheduleRediscovery()
                    }
                    service.discover()
                }
            }
            guard AXObserverCreate(app.pid, callback, &observer) == .success, let observer else { continue }
            let element = AXUIElementCreateApplication(app.pid)
            AXUIElementSetMessagingTimeout(element, Self.observerMessagingTimeout)
            let context = Unmanaged.passUnretained(self).toOpaque()
            for name in [
                kAXWindowMovedNotification, kAXWindowResizedNotification, kAXWindowCreatedNotification,
                kAXUIElementDestroyedNotification, kAXWindowMiniaturizedNotification,
                kAXWindowDeminiaturizedNotification, kAXFocusedWindowChangedNotification,
            ] {
                AXObserverAddNotification(observer, element, name as CFString, context)
            }
            observers[app.pid] = observer
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
    }
}
