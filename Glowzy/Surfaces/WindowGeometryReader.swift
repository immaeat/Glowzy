import CoreGraphics
import Foundation

/// Reads WindowServer independently of AppKit rendering and Accessibility discovery.
actor WindowGeometryReader {
    func read(primaryHeight: CGFloat, ignoring ignored: Set<CGWindowID>) -> [WindowRecord] {
        guard !Task.isCancelled else { return [] }
        return WindowMetadata.read(primaryHeight: primaryHeight, ignoring: ignored)
    }
}

/// Reads the window list without screen capture, so no recording permission is needed.
nonisolated enum WindowMetadata {
    static func read(primaryHeight: CGFloat, ignoring ignored: Set<CGWindowID>) -> [WindowRecord] {
        let list =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[String: Any]] ?? []
        return list.compactMap { item in
            guard let number = item[kCGWindowNumber as String] as? UInt32,
                let pid = item[kCGWindowOwnerPID as String] as? pid_t, !ignored.contains(number),
                let bounds = item[kCGWindowBounds as String] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds),
                let layer = item[kCGWindowLayer as String] as? Int
            else { return nil }
            return WindowRecord(
                number: number, pid: pid,
                frame: ScreenGeometry.appKitRect(fromQuartz: frame, primaryScreenHeight: primaryHeight),
                layer: layer, alpha: item[kCGWindowAlpha as String] as? Double ?? 1)
        }
    }
}
