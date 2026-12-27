import AppKit
import Observation
import ServiceManagement

/// Owns editable settings and coordinates undo, persistence, and overlay updates.
@MainActor
@Observable
final class GlowzyStore {
    private static let undoHistoryLimit = 100
    private static let saveDelay: Duration = .milliseconds(350)

    private(set) var settings = GlowzySettings()
    let targets: SystemTargetService
    let styles: StyleRegistry
    @ObservationIgnored let thumbnails: ThumbnailRenderer
    var errorMessage: String?
    private(set) var launchAtLogin = false
    private(set) var loginNeedsApproval = false
    private(set) var canUndo = false
    private(set) var canRedo = false
    private var presentation: [UUID: SurfacePresentation] = [:]

    @ObservationIgnored private let storage: SettingsStorage
    @ObservationIgnored private let overlays: OverlayController
    @ObservationIgnored private var undoStack: [GlowzySettings] = []
    @ObservationIgnored private var redoStack: [GlowzySettings] = []
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var gestureStart: GlowzySettings?
    @ObservationIgnored private var hasUnsavedChanges = false
    /// The file on disk could not be read. It is renamed before the first save.
    @ObservationIgnored private var fileIsUnreadable = false
    @ObservationIgnored private var started = false

    init(
        storage: SettingsStorage = SettingsStorage(), styles: StyleRegistry? = nil,
        surfaces: [any SurfaceProvider]? = nil
    ) {
        targets = SystemTargetService(providers: surfaces)
        self.storage = storage
        self.styles = styles ?? .standard
        overlays = OverlayController(styles: self.styles)
        thumbnails = ThumbnailRenderer(styles: self.styles)
        do {
            settings = try storage.load()
        } catch {
            fileIsUnreadable = true
            errorMessage = String(
                localized: """
                    Could not read the settings: \(error.localizedDescription) \
                    The defaults are in use. The original file will be kept next to the new one.
                    """)
        }
        refreshLoginItem()
    }

    /// Whether any decoration is turned on and not hidden.
    var isDecorating: Bool { !settings.isHidden && settings.placements.contains(where: \.isEnabled) }

    func status(for placement: Placement) -> String {
        if settings.isHidden || !placement.isEnabled { return String(localized: "Decoration is hidden") }
        if !targets.isSessionActive { return String(localized: "Until you return") }
        let surface = targets.provider(for: placement.surface)?.descriptor
        if surface?.requiresAccessibility == true, !targets.accessibilityGranted {
            return String(localized: "Accessibility access needed")
        }
        if surface?.supportsApplicationFilter == true, settings.limitsWindowApplications,
            settings.selectedWindowApplications.isEmpty
        {
            return String(localized: "Choose apps to decorate")
        }
        switch presentation[placement.id] {
        case .visible: return String(localized: "Decoration is on")
        case .fullScreen: return String(localized: "Hidden in full screen")
        case nil: break
        }
        return surface.map { String(localized: $0.unavailableStatus) } ?? ""
    }

    /// Why an enabled decoration is not on screen. Nil while it is, or when it is simply turned off.
    func notice(for placement: Placement) -> String? {
        guard placement.isEnabled || !canEnable(placement.surface) else { return nil }
        if !settings.isHidden, presentation[placement.id] == .visible { return nil }
        if !placement.isEnabled { return String(localized: "Accessibility access needed") }
        return status(for: placement)
    }

    /// Whether the switch of a surface works, or has to wait for Accessibility access.
    func canEnable(_ surface: SurfaceID) -> Bool {
        targets.accessibilityGranted
            || targets.provider(for: surface)?.descriptor.gatesSwitchOnAccessibility != true
    }

    func needsAccessibility(_ surface: SurfaceID) -> Bool {
        !targets.accessibilityGranted && targets.provider(for: surface)?.descriptor.requiresAccessibility == true
    }

    /// The stored placement of a surface, or a disabled default for one that was never set up.
    func placement(for surface: SurfaceID) -> Placement {
        if let existing = settings.placements.first(where: { $0.surface == surface }) { return existing }
        var placement = Placement(surface: surface, isEnabled: false)
        placement.decoration.customColors = settings.customPaletteColors
        return placement
    }

    /// Stores the placement of a surface. Custom colors it carries become the palette of every surface.
    func setPlacement(_ placement: Placement) {
        change {
            $0.customPaletteColors = placement.decoration.customColors
            if let index = $0.placements.firstIndex(where: { $0.surface == placement.surface }) {
                $0.placements[index] = placement.sanitized()
            } else {
                $0.placements.append(placement.sanitized())
            }
        }
    }

    /// Gives every surface the same look. Which of them are decorated stays the same.
    func applyEverywhere(_ decoration: Decoration) {
        updateAllPlacements { $0.decoration = decoration }
    }

    /// The first setup: one theme for all surfaces and the surfaces to decorate.
    func setUp(theme: DecorationTheme, surfaces: Set<SurfaceID>) {
        updateAllPlacements {
            theme.apply(to: &$0.decoration)
            $0.isEnabled = surfaces.contains($0.surface)
        }
    }

    private func updateAllPlacements(_ update: (inout Placement) -> Void) {
        endGesture()
        let placements = targets.providers.map { provider in
            var placement = placement(for: provider.descriptor.id)
            update(&placement)
            return placement.sanitized()
        }
        change { settings in
            if let colors = placements.first?.decoration.customColors { settings.customPaletteColors = colors }
            for placement in placements {
                if let index = settings.placements.firstIndex(where: { $0.surface == placement.surface }) {
                    settings.placements[index] = placement
                } else {
                    settings.placements.append(placement)
                }
            }
        }
    }

    func start() {
        guard !started else { return }
        started = true
        targets.onChange = { [weak self] in self?.synchronize() }
        updateTrackedTargets()
        targets.start()
        synchronize()
    }

    func stop() {
        saveChanges()
        guard started else { return }
        overlays.closeAll()
        targets.stop()
        presentation = [:]
        started = false
    }

    func toggleHidden() {
        endGesture()
        change { $0.isHidden.toggle() }
    }

    func togglePaused() { change { $0.isPaused.toggle() } }

    func setLimitsWindowApplications(_ enabled: Bool) {
        endGesture()
        change { $0.limitsWindowApplications = enabled }
    }

    func addWindowApplication(bundleID: String, name: String) {
        endGesture()
        change { $0.selectedWindowApplications[bundleID] = name }
    }

    func addWindowApplication(from result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            let hasScopedAccess = url.startAccessingSecurityScopedResource()
            defer { if hasScopedAccess { url.stopAccessingSecurityScopedResource() } }
            guard let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier,
                bundleID != Bundle.main.bundleIdentifier
            else {
                errorMessage = String(localized: "Choose another macOS app with an .app file.")
                return
            }
            let name =
                bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
                ?? url.deletingPathExtension().lastPathComponent
            addWindowApplication(bundleID: bundleID, name: name)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func removeWindowApplication(bundleID: String) {
        endGesture()
        change { $0.selectedWindowApplications.removeValue(forKey: bundleID) }
    }

    /// Captures the settings before a continuous edit so a drag can be undone in one step.
    func beginGesture() {
        if gestureStart == nil { gestureStart = settings }
    }

    func endGesture() {
        if let previous = gestureStart, previous != settings {
            undoStack.append(previous)
            trimUndoStack()
            redoStack.removeAll()
        }
        gestureStart = nil
        updateUndoAvailability()
    }

    func undo() {
        endGesture()
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(settings)
        settings = previous
        didChange()
    }

    func redo() {
        endGesture()
        guard let next = redoStack.popLast() else { return }
        undoStack.append(settings)
        settings = next
        didChange()
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        defer { refreshLoginItem() }
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            // Registration also fails while macOS waits for the user's approval. The settings offer it instead.
            guard SMAppService.mainApp.status != .requiresApproval else { return }
            errorMessage = String(localized: "Could not change opening at login: \(error.localizedDescription)")
        }
    }

    /// Rereads the login item, which the user can also change in System Settings.
    func refreshLoginItem() {
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled
        loginNeedsApproval = status == .requiresApproval
    }

    func openLoginSettings() { SMAppService.openSystemSettingsLoginItems() }

    /// Applies an edit. Edits inside a gesture become one undo step when it ends.
    private func change(_ mutation: (inout GlowzySettings) -> Void) {
        var next = settings
        mutation(&next)
        next.synchronizeCustomPalette()
        guard next != settings else { return }
        if gestureStart == nil {
            undoStack.append(settings)
            trimUndoStack()
            redoStack.removeAll()
        }
        settings = next
        didChange()
    }

    private func trimUndoStack() {
        let excess = undoStack.count - Self.undoHistoryLimit
        if excess > 0 { undoStack.removeFirst(excess) }
    }

    private func didChange() {
        updateUndoAvailability()
        updateTrackedTargets()
        synchronize()
        hasUnsavedChanges = true
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: Self.saveDelay)
            guard !Task.isCancelled else { return }
            self?.saveChanges()
        }
        if started { targets.refresh() }
    }

    private func updateUndoAvailability() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    private func updateTrackedTargets() {
        var enabled = Set(settings.placements.lazy.filter(\.isEnabled).map(\.surface))
        if settings.windowApplicationIDs?.isEmpty == true {
            enabled.subtract(
                targets.providers.map(\.descriptor).filter(\.supportsApplicationFilter).map(\.id))
        }
        targets.enabledSurfaces = enabled
        targets.isDecorating = !settings.isHidden && !enabled.isEmpty
    }

    private func synchronize() {
        guard started else { return }
        let next = overlays.synchronize(
            settings: settings, snapshot: targets.currentSnapshot,
            sessionActive: targets.isSessionActive)
        if next != presentation { presentation = next }
        targets.ignoredWindowNumbers = overlays.windowNumbers
    }

    /// Writes pending changes now. Does nothing when the file is already up to date.
    func saveChanges() {
        saveTask?.cancel()
        guard hasUnsavedChanges else { return }
        do {
            if fileIsUnreadable {
                try storage.setAsideUnreadableFile()
                fileIsUnreadable = false
            }
            try storage.save(settings)
            hasUnsavedChanges = false
        } catch {
            errorMessage = String(localized: "Could not save the decorations: \(error.localizedDescription)")
        }
    }
}
