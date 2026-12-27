import AppKit

/// Reads the running applications. Each property may ask Launch Services, so a full list takes tens of milliseconds.
actor ApplicationReader {
    func read() -> [TrackedApplication] { Self.readNow() }

    /// Blocks the calling thread. Only for the first list, before anything is drawn.
    nonisolated static func readNow() -> [TrackedApplication] {
        NSWorkspace.shared.runningApplications.map { app in
            TrackedApplication(
                pid: app.processIdentifier, bundleID: app.bundleIdentifier, name: app.localizedName,
                isRegular: app.activationPolicy == .regular, isHidden: app.isHidden)
        }
    }
}
