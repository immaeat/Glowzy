import CoreGraphics

/// A standard application window that can be decorated.
nonisolated struct WindowTarget: Identifiable, Equatable, Sendable {
    var id: String
    /// The WindowServer number, or zero until WindowServer publishes the window.
    var number: CGWindowID
    var pid: pid_t
    var bundleID: String
    var frame: CGRect
    var order: Int
}

nonisolated enum WindowTracking {
    /// Matches Accessibility windows to the current WindowServer geometry in front-to-back order.
    /// Pending windows bind by frame only when the match is unique.
    static func visibleWindows(known: some Sequence<WindowTarget>, records: [WindowRecord]) -> [WindowTarget] {
        // This runs on every display frame, so windows are looked up by number instead of scanning the records.
        var indices: [CGWindowID: Int] = [:]
        for (index, record) in records.enumerated() where record.isVisibleOnNormalLayer {
            indices[record.number] = index
        }
        var result: [String: WindowTarget] = [:]
        for var window in known {
            guard let index = window.number == 0 ? uniqueMatch(for: window, in: records) : indices[window.number],
                records[index].pid == window.pid
            else { continue }
            window.number = records[index].number
            window.id = "\(window.pid):\(window.number)"
            window.frame = records[index].frame
            window.order = index
            result[window.id] = window
        }
        return result.values.sorted { $0.order < $1.order }
    }

    private static func uniqueMatch(for window: WindowTarget, in records: [WindowRecord]) -> Int? {
        let matches = records.indices.filter {
            records[$0].pid == window.pid && records[$0].isVisibleOnNormalLayer
                && ScreenGeometry.matches(records[$0].frame, window.frame)
        }
        return matches.count == 1 ? matches[0] : nil
    }
}
