import CoreGraphics

/// Tracks the Dock's visible frame independently of the resting length used to lay out ornaments.
nonisolated struct DockTracking {
    private static let minimumWindowDimension: CGFloat = 8
    private static let restingTileTolerance: CGFloat = 1

    struct Geometry {
        var frame: CGRect?
        var visible: Bool
        var needsAccessibilityFrames = false
    }

    private struct Layout: Equatable {
        var horizontal: Bool
        var thickness: CGFloat
        var itemCount: Int
    }

    private var pid: pid_t?
    private var windowNumber: CGWindowID?
    private var lastFrame: CGRect?
    private var layout: Layout?
    private(set) var layoutLength: CGFloat?

    mutating func updateLayout(frame: CGRect, iconFrames: [CGRect]?) {
        let horizontal = frame.width >= frame.height
        let length = horizontal ? frame.width : frame.height
        let thickness = horizontal ? frame.height : frame.width
        if layoutLength == nil { layoutLength = length }
        guard let iconFrames, !iconFrames.isEmpty else { return }
        let current = Layout(horizontal: horizontal, thickness: thickness, itemCount: iconFrames.count)
        guard let layout else {
            // The ornaments may already be visible by the time the first tile sample arrives.
            self.layout = current
            return
        }
        guard current != layout else { return }

        // Read the resting length when the tiles share their normal size along the Dock's short axis.
        let tileSizes = iconFrames.map { horizontal ? $0.height : $0.width }
        guard let smallest = tileSizes.min(), let largest = tileSizes.max(),
            largest - smallest <= Self.restingTileTolerance, largest <= thickness + Self.restingTileTolerance
        else { return }
        self.layout = current
        layoutLength = length
    }

    /// Uses WindowServer for visibility and the AX reference frame when the Dock window fills a display.
    mutating func geometry(records: [WindowRecord], pid: pid_t?, referenceFrame: CGRect?, screens: [CGRect] = [])
        -> Geometry
    {
        if self.pid != pid {
            self.pid = pid
            windowNumber = nil
            lastFrame = nil
            layout = nil
            layoutLength = nil
        }
        guard let pid else { return Geometry(visible: false) }
        let candidates = records.filter {
            $0.pid == pid && $0.layer == Int(CGWindowLevelForKey(.dockWindow))
                && $0.isVisible && $0.frame.width > Self.minimumWindowDimension
                && $0.frame.height > Self.minimumWindowDimension
        }
        let matched =
            candidates.first { $0.number == windowNumber }
            ?? candidates.first { record in screens.contains { ScreenGeometry.matches(record.frame, $0) } }
            ?? candidates.filter { record in
                guard let referenceFrame else { return true }
                return (record.frame.width > record.frame.height) == (referenceFrame.width > referenceFrame.height)
            }.max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
        guard let matched else { return Geometry(frame: referenceFrame ?? lastFrame, visible: false) }
        windowNumber = matched.number
        if screens.contains(where: { ScreenGeometry.matches(matched.frame, $0) }) {
            // Recent Dock versions animate inside a transparent display-sized window, whose bounds never move.
            lastFrame = referenceFrame
            return Geometry(frame: referenceFrame, visible: referenceFrame != nil, needsAccessibilityFrames: true)
        }
        lastFrame = matched.frame
        if layoutLength == nil { layoutLength = max(matched.frame.width, matched.frame.height) }
        return Geometry(frame: matched.frame, visible: true)
    }
}
