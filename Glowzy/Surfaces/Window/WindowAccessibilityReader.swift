import ApplicationServices

nonisolated struct ApplicationDescriptor: Sendable {
    var pid: pid_t
    var bundleID: String
}

nonisolated struct WindowDiscoveryRequest: Sendable {
    var apps: [ApplicationDescriptor]
    var records: [WindowRecord]
    var primaryHeight: CGFloat
    /// The windows found earlier, to learn which of them are gone.
    var known: Set<CGWindowID>
}

nonisolated struct WindowDiscovery: Sendable {
    var windows: [WindowTarget]
    var closed: Set<CGWindowID> = []
}

/// Discovers standard windows on a separate executor because AX queries can block on another app.
actor WindowAccessibilityReader {
    private static let applicationMessagingTimeout: Float = 0.05
    private static let windowMessagingTimeout: Float = 0.02

    func read(_ request: WindowDiscoveryRequest) -> WindowDiscovery {
        WindowDiscovery(windows: windows(for: request), closed: closedWindows(among: request.known))
    }

    /// Windows on other Spaces are missing from the on-screen list, so existence is checked by number.
    private func closedWindows(among known: Set<CGWindowID>) -> Set<CGWindowID> {
        guard !known.isEmpty, !Task.isCancelled else { return [] }
        // The API takes window numbers in place of pointers.
        var values = known.map { UnsafeRawPointer(bitPattern: UInt($0)) }
        let numbers = values.withUnsafeMutableBufferPointer { CFArrayCreate(nil, $0.baseAddress, $0.count, nil) }
        guard let list = CGWindowListCreateDescriptionFromArray(numbers) as? [[String: Any]] else { return [] }
        return known.subtracting(list.compactMap { $0[kCGWindowNumber as String] as? CGWindowID })
    }

    private func windows(for request: WindowDiscoveryRequest) -> [WindowTarget] {
        var windows: [WindowTarget] = []
        for app in request.apps {
            guard !Task.isCancelled else { return [] }
            let element = AXUIElementCreateApplication(app.pid)
            AXUIElementSetMessagingTimeout(element, Self.applicationMessagingTimeout)
            for window in AXAttributes.value(element, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
                AXUIElementSetMessagingTimeout(window, Self.windowMessagingTimeout)
                guard (AXAttributes.value(window, kAXSubroleAttribute) as? String) == kAXStandardWindowSubrole,
                    (AXAttributes.value(window, kAXMinimizedAttribute) as? Bool) != true,
                    let quartzFrame = AXAttributes.frame(window)
                else { continue }
                let frame = ScreenGeometry.appKitRect(
                    fromQuartz: quartzFrame, primaryScreenHeight: request.primaryHeight)
                let candidates = request.records.enumerated().filter {
                    $0.element.pid == app.pid && $0.element.isOnNormalLayer
                        && ScreenGeometry.matches($0.element.frame, frame)
                }
                guard candidates.count <= 1 else { continue }
                let match = candidates.first
                let number = match?.element.number ?? 0
                windows.append(
                    WindowTarget(
                        id: number == 0 ? "pending:\(app.pid):\(CFHash(window))" : "\(app.pid):\(number)",
                        number: number, pid: app.pid, bundleID: app.bundleID,
                        frame: match?.element.frame ?? frame, order: match?.offset ?? Int.max))
            }
        }
        return windows
    }
}
