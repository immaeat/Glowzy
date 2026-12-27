import CoreGraphics

/// Rectangle arithmetic shared by surface tracking and rendering.
nonisolated enum ScreenGeometry {
    private static let maximumMaskRegionCount = 128

    /// Converts from the primary display's top-left origin to AppKit's bottom-left origin.
    static func appKitRect(fromQuartz rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: primaryScreenHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    /// Returns nonoverlapping mask regions, or an empty mask if clipping becomes too fragmented.
    static func visibleRegions(in rect: CGRect, occludedBy occluders: [CGRect]) -> [CGRect] {
        var regions = [rect]
        for occluder in occluders {
            regions = regions.flatMap { subtract(occluder, from: $0) }
            if regions.count > maximumMaskRegionCount { return [] }
        }
        return regions
    }

    private static func subtract(_ occluder: CGRect, from rect: CGRect) -> [CGRect] {
        let overlap = rect.intersection(occluder)
        guard !overlap.isNull, !overlap.isEmpty else { return [rect] }
        return [
            CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: overlap.minY - rect.minY),
            CGRect(x: rect.minX, y: overlap.maxY, width: rect.width, height: rect.maxY - overlap.maxY),
            CGRect(x: rect.minX, y: overlap.minY, width: overlap.minX - rect.minX, height: overlap.height),
            CGRect(x: overlap.maxX, y: overlap.minY, width: rect.maxX - overlap.maxX, height: overlap.height),
        ].filter { $0.width > 0 && $0.height > 0 }
    }

    static func matches(_ first: CGRect, _ second: CGRect, tolerance: CGFloat = 3) -> Bool {
        abs(first.minX - second.minX) <= tolerance && abs(first.minY - second.minY) <= tolerance
            && abs(first.width - second.width) <= tolerance && abs(first.height - second.height) <= tolerance
    }
}
