import AppKit

/// Selects the targets a placement decorates and detects displays covered by a full-screen window.
enum TargetResolver {
    private static let fullScreenFrameTolerance: CGFloat = 2

    /// Finds displays whose frontmost eligible window covers the display.
    static func fullScreenIDs(screens: [ScreenTarget], records: [WindowRecord], applicationPIDs: Set<pid_t>? = nil)
        -> Set<String>
    {
        Set(
            screens.filter { screen in
                // Bounds are available without screen capture. Covering borderless windows are hidden conservatively, too.
                guard
                    let front = records.first(where: {
                        $0.isVisibleOnNormalLayer && (applicationPIDs?.contains($0.pid) ?? true)
                            && $0.frame.contains(CGPoint(x: screen.frame.midX, y: screen.frame.midY))
                    })
                else { return false }
                return ScreenGeometry.matches(front.frame, screen.frame, tolerance: fullScreenFrameTolerance)
            }.map(\.id))
    }

    /// Returns a separate target for each display that the surface intersects.
    static func resolve(
        placement: Placement, snapshot: DesktopSnapshot, windowApplicationIDs: Set<String>? = nil
    ) -> [SurfaceTarget] {
        (snapshot.targets[placement.surface] ?? []).filter { target in
            guard let windowApplicationIDs, let applicationID = target.applicationID else { return true }
            return windowApplicationIDs.contains(applicationID)
        }
    }
}
