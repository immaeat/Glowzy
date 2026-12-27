import ApplicationServices

/// Samples the Dock's AX geometry without delaying WindowServer or other applications' AX reads.
actor DockAccessibilityReader {
    private static let applicationMessagingTimeout: Float = 0.015
    private static let listMessagingTimeout: Float = 0.008
    private static let iconFramesPerSecond = 60.0
    private static let lowPowerIconFramesPerSecond = 30.0
    private static let iconReadTolerance: TimeInterval = 0.001

    struct Reading: Sendable {
        var frame: CGRect
        var iconFrames: [CGRect]?
    }

    private var dockPID: pid_t?
    private var dockList: AXUIElement?
    private var lastIconRead: TimeInterval = 0

    func read(primaryHeight: CGFloat, dockPID: pid_t?, includeIcons: Bool) -> Reading? {
        let started = ProcessInfo.processInfo.systemUptime
        guard !Task.isCancelled, let dockPID else { return nil }
        if self.dockPID != dockPID {
            self.dockPID = dockPID
            dockList = nil
            lastIconRead = 0
        }
        if dockList == nil {
            let dock = AXUIElementCreateApplication(dockPID)
            AXUIElementSetMessagingTimeout(dock, Self.applicationMessagingTimeout)
            dockList = AXAttributes.dockList(in: dock)
            if let dockList { AXUIElementSetMessagingTimeout(dockList, Self.listMessagingTimeout) }
        }
        guard let dockList, let quartzFrame = AXAttributes.frame(dockList) else {
            self.dockList = nil
            return nil
        }
        let frame = ScreenGeometry.appKitRect(fromQuartz: quartzFrame, primaryScreenHeight: primaryHeight)
        let framesPerSecond =
            ProcessInfo.processInfo.isLowPowerModeEnabled ? Self.lowPowerIconFramesPerSecond : Self.iconFramesPerSecond
        let interval = 1 / framesPerSecond
        var iconFrames: [CGRect]?
        if includeIcons, started - lastIconRead >= interval - Self.iconReadTolerance {
            lastIconRead = started
            iconFrames = AXAttributes.dockItemFrames(in: dockList)?.map {
                ScreenGeometry.appKitRect(fromQuartz: $0, primaryScreenHeight: primaryHeight)
            }
        }
        return Reading(frame: frame, iconFrames: iconFrames)
    }
}
