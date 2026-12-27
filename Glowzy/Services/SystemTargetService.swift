import AppKit
import ApplicationServices
import Observation

/// Tracks desktop targets while keeping frame-by-frame geometry out of SwiftUI observation.
@MainActor
@Observable
final class SystemTargetService {
    private static let discoveryInterval: TimeInterval = 1
    private static let discoveryTolerance: TimeInterval = 0.2
    /// Launches, exits, activation and hiding are reported. This catches what is not, such as a new activation policy.
    private static let applicationsLifetime: TimeInterval = 10
    private static let settingsPublicationInterval: TimeInterval = 0.2

    /// Updates only when display geometry or target state relevant to the settings UI changes.
    private(set) var snapshot = DesktopSnapshot()
    /// Supplies the latest geometry and stacking order to the overlays.
    @ObservationIgnored private(set) var currentSnapshot = DesktopSnapshot()
    var runningApplications: [String: String] { snapshot.runningApplications }
    private(set) var accessibilityGranted = AXIsProcessTrusted()
    private(set) var isSessionActive = true {
        didSet { updateGeometrySchedule() }
    }
    var enabledSurfaces: Set<SurfaceID> = []
    var isDecorating = false {
        didSet { updateGeometrySchedule() }
    }
    var ignoredWindowNumbers = Set<CGWindowID>()
    var onChange: (() -> Void)?

    @ObservationIgnored let providers: [any SurfaceProvider]
    @ObservationIgnored private let geometryReader = WindowGeometryReader()
    @ObservationIgnored private let geometryUpdates = DisplayRefreshDriver()
    @ObservationIgnored private var context = SurfaceContext()
    @ObservationIgnored private let geometrySampling = SingleFlightRead()
    @ObservationIgnored private let applicationReader = ApplicationReader()
    @ObservationIgnored private let applicationSampling = SingleFlightRead()
    @ObservationIgnored private var isReadingApplications = false
    @ObservationIgnored private var needsAnotherApplicationRead = false
    @ObservationIgnored private var lastApplicationRead: TimeInterval?
    @ObservationIgnored private var screenToken: NSObjectProtocol?
    @ObservationIgnored private var discoveryTimer: Timer?
    @ObservationIgnored private var notificationTokens: [NSObjectProtocol] = []
    @ObservationIgnored private var pointerMonitor: Any?
    @ObservationIgnored private var isStarted = false
    @ObservationIgnored private var lastSnapshotPublication: TimeInterval = 0
    @ObservationIgnored private var lastSettingsState: SettingsState?

    init(providers: [any SurfaceProvider]? = nil) {
        let providers = providers ?? BuiltInSurfaces.makeProviders()
        let ids = providers.map(\.descriptor.id)
        precondition(Set(ids).count == ids.count, "Duplicate surface IDs: \(ids.map(\.rawValue))")
        self.providers = providers
    }

    func provider(for id: SurfaceID) -> (any SurfaceProvider)? {
        providers.first { $0.descriptor.id == id }
    }

    /// The part of a snapshot that the settings screens show. Live window coordinates and z-order stay out.
    private struct SettingsState: Equatable {
        struct Target: Hashable {
            var surface: SurfaceID
            var id: String
            var screenID: String
            var edge: AttachmentEdge
            var isVisible: Bool
            var thickness: CGFloat?
        }

        var screens: [ScreenTarget]
        var targets: Set<Target>
        var runningApplications: [String: String]
        var fullScreenIDs: Set<String>

        init(_ snapshot: DesktopSnapshot) {
            screens = snapshot.screens
            runningApplications = snapshot.runningApplications
            fullScreenIDs = snapshot.fullScreenIDs
            targets = Set(
                snapshot.targets.flatMap { surface, targets in
                    targets.map {
                        Target(
                            surface: surface, id: $0.id, screenID: $0.screen.id, edge: $0.edge,
                            isVisible: $0.isVisible, thickness: $0.previewThickness)
                    }
                })
        }
    }

    func start() {
        guard !isStarted else { return }
        isStarted = true
        let center = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification,
            NSWorkspace.willSleepNotification,
        ] {
            notificationTokens.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self, self.isSessionActive else { return }
                        self.isSessionActive = false
                        self.invalidateSamples()
                        self.onChange?()
                    }
                })
        }
        for name in [
            NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification,
            NSWorkspace.didWakeNotification,
        ] {
            notificationTokens.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        self.isSessionActive = true
                        self.refresh()
                    }
                })
        }
        notificationTokens.append(
            center.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) {
                [weak self] _ in MainActor.assumeIsolated { self?.refresh() }
            })
        for name in [
            NSWorkspace.didActivateApplicationNotification, NSWorkspace.didTerminateApplicationNotification,
            NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification,
        ] {
            notificationTokens.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.readApplications() }
                })
        }
        let timer = Timer(timeInterval: Self.discoveryInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        timer.tolerance = Self.discoveryTolerance
        discoveryTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        // A drag starts with a press, so the full rate is back before the window moves.
        pointerMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged]) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.geometryUpdates.noteActivity() }
        }
        screenToken = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }
        refresh()
    }

    func stop() {
        isStarted = false
        invalidateSamples()
        applicationSampling.cancel()
        isReadingApplications = false
        needsAnotherApplicationRead = false
        lastApplicationRead = nil
        discoveryTimer?.invalidate()
        discoveryTimer = nil
        geometryUpdates.stop()
        if let screenToken { NotificationCenter.default.removeObserver(screenToken) }
        screenToken = nil
        if let pointerMonitor { NSEvent.removeMonitor(pointerMonitor) }
        pointerMonitor = nil
        for token in notificationTokens { NSWorkspace.shared.notificationCenter.removeObserver(token) }
        notificationTokens.removeAll()
    }

    func requestAccessibility() {
        // The value of kAXTrustedCheckOptionPrompt, a global variable that Swift 6 does not let us read.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        if !trusted,
            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        {
            NSWorkspace.shared.open(url)
        }
        refresh()
    }

    /// Refreshes shared context even when a tracker is still waiting on Accessibility.
    func refresh() {
        guard isStarted, isSessionActive else { return }
        let displays = NSScreen.screens
        let screens = displays.map(Self.screenTarget)
        let height = displays.first?.frame.height ?? 0
        let trusted = AXIsProcessTrusted()
        if trusted != context.accessibilityGranted || height != context.primaryHeight
            || screens.map(\.id) != context.screens.map(\.id) || screens.map(\.frame) != context.screens.map(\.frame)
        {
            invalidateSamples()
        }
        if accessibilityGranted != trusted { accessibilityGranted = trusted }
        context.accessibilityGranted = trusted
        context.primaryHeight = height
        context.screens = screens
        if let lastApplicationRead {
            if ProcessInfo.processInfo.systemUptime - lastApplicationRead > Self.applicationsLifetime {
                readApplications()
            }
        } else {
            setApplications(ApplicationReader.readNow())
        }
        if displays.isEmpty {
            geometryUpdates.stop()
        } else {
            geometryUpdates.start(screens: displays) { [weak self] in self?.refreshGeometry() }
        }
        updateGeometrySchedule()
        publish(.discovery)
        refreshGeometry()
    }

    /// Reads the applications off the main thread, where the read would drop frames, and then looks for their windows.
    private func readApplications() {
        guard isStarted, isSessionActive else { return }
        guard !isReadingApplications else {
            needsAnotherApplicationRead = true
            return
        }
        isReadingApplications = true
        applicationSampling.start { [applicationReader] in
            await applicationReader.read()
        } deliver: { [weak self] applications in
            guard let self else { return }
            self.isReadingApplications = false
            self.setApplications(applications)
            self.refresh()
            if self.needsAnotherApplicationRead {
                self.needsAnotherApplicationRead = false
                self.readApplications()
            }
        }
    }

    private func setApplications(_ applications: [TrackedApplication]) {
        lastApplicationRead = ProcessInfo.processInfo.systemUptime
        if applications != context.applications.all { context.applications = RunningApplications(applications) }
    }

    private func invalidateSamples() {
        geometrySampling.cancel()
        context.records.removeAll()
        for provider in providers { provider.reset() }
    }

    private static func screenTarget(_ screen: NSScreen) -> ScreenTarget {
        let displayID = screen.displayNumber?.uint32Value ?? CGMainDisplayID()
        let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue()
        let id = uuid.map { CFUUIDCreateString(nil, $0) as String } ?? String(displayID)
        var exclusion: CGRect?
        if screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea,
            let right = screen.auxiliaryTopRightArea
        {
            exclusion = CGRect(
                x: left.maxX, y: screen.frame.maxY - screen.safeAreaInsets.top,
                width: right.minX - left.maxX, height: screen.safeAreaInsets.top)
        }
        return ScreenTarget(
            id: id, name: screen.localizedName, frame: screen.frame,
            visibleFrame: screen.visibleFrame, cameraExclusion: exclusion)
    }

    private func refreshGeometry() {
        guard isStarted, isSessionActive, context.primaryHeight > 0, isDecorating else { return }
        let height = context.primaryHeight
        let ignored = ignoredWindowNumbers
        // WindowServer may wait on the calling thread's CA transaction. Read off the AppKit thread.
        geometrySampling.start(priority: .high) { [geometryReader] in
            let records = await geometryReader.read(primaryHeight: height, ignoring: ignored)
            return (records: records, time: ProcessInfo.processInfo.systemUptime)
        } deliver: { [weak self] sample in
            guard let self, self.isDecorating else { return }
            self.context.records = sample.records.filter { !self.ignoredWindowNumbers.contains($0.number) }
            self.context.recordsTime = sample.time
            self.context.isPointerPressed = NSEvent.pressedMouseButtons & 1 != 0
            self.publish(.geometry)
        }
    }

    private func updateGeometrySchedule() {
        geometryUpdates.isPaused = !isStarted || !isSessionActive || !isDecorating
    }

    private func publish(_ event: SurfaceEvent) {
        context.enabledSurfaces = enabledSurfaces
        context.isDecorating = isDecorating
        var next = DesktopSnapshot(screens: context.screens, records: context.records)
        next.runningApplications = context.applications.names
        next.fullScreenIDs = TargetResolver.fullScreenIDs(
            screens: next.screens, records: next.records, applicationPIDs: context.applications.visiblePIDs)
        for provider in providers {
            provider.update(context: context, event: event) { [weak self] in self?.publish(.cached) }
            next.targets[provider.descriptor.id] = provider.targets(in: context)
        }
        let changed = next != currentSnapshot
        if changed {
            currentSnapshot = next
            geometryUpdates.noteActivity()
        }
        publishSnapshot(force: event == .discovery)
        if changed || event == .discovery { onChange?() }
    }

    private func publishSnapshot(force: Bool = false) {
        let now = ProcessInfo.processInfo.systemUptime
        guard force || now - lastSnapshotPublication >= Self.settingsPublicationInterval else { return }
        lastSnapshotPublication = now
        // The forms need availability, display membership and Dock thickness, not live window coordinates or z-order.
        let state = SettingsState(currentSnapshot)
        guard lastSettingsState != state else { return }
        lastSettingsState = state
        snapshot = currentSnapshot
    }
}
