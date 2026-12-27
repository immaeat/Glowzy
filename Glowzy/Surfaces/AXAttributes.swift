import ApplicationServices

/// Typed reads of Accessibility attributes. Frames stay in Quartz coordinates.
nonisolated enum AXAttributes {
    private static let dockItemMessagingTimeout: Float = 0.008
    private static let dockSearchDepth = 3
    private static let dockSearchChildrenPerElement = 80

    static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    /// Reads a usable frame in Quartz coordinates, preferring one AX round trip for position and size.
    static func frame(_ element: AXUIElement) -> CGRect? {
        var values: CFArray?
        let result = AXUIElementCopyMultipleAttributeValues(
            element, [kAXPositionAttribute, kAXSizeAttribute] as CFArray, .stopOnError, &values)
        let attributes: [CFTypeRef]
        if result == .success, let batch = values as? [CFTypeRef], batch.count == 2 {
            attributes = batch
        } else {
            guard let position = value(element, kAXPositionAttribute), let size = value(element, kAXSizeAttribute)
            else {
                return nil
            }
            attributes = [position, size]
        }
        return frame(position: attributes[0], size: attributes[1])
    }

    /// Reads Dock tile bounds in Quartz coordinates. A timeout invalidates the entire sample.
    static func dockItemFrames(in list: AXUIElement) -> [CGRect]? {
        guard let items = value(list, kAXChildrenAttribute) as? [AXUIElement] else { return nil }
        let attributes = [kAXPositionAttribute, kAXSizeAttribute, kAXRoleAttribute, kAXSubroleAttribute] as CFArray
        var frames: [CGRect] = []
        for item in items {
            AXUIElementSetMessagingTimeout(item, dockItemMessagingTimeout)
            var values: CFArray?
            let result = AXUIElementCopyMultipleAttributeValues(item, attributes, [], &values)
            if result == .cannotComplete { return nil }
            guard result == .success, let batch = values as? [CFTypeRef], batch.count == 4,
                (batch[2] as? String) == kAXDockItemRole, (batch[3] as? String) != kAXSeparatorDockItemSubrole,
                let frame = frame(position: batch[0], size: batch[1])
            else { continue }
            frames.append(frame)
        }
        return frames
    }

    private static func frame(position: CFTypeRef, size: CFTypeRef) -> CGRect? {
        guard CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
        else { return nil }
        var point = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &point),
            AXValueGetValue(size as! AXValue, .cgSize, &dimensions),
            dimensions.width > 1, dimensions.height > 1
        else { return nil }
        return CGRect(origin: point, size: dimensions)
    }

    static func dockList(in element: AXUIElement, depth: Int = 0) -> AXUIElement? {
        guard depth < dockSearchDepth else { return nil }
        if (value(element, kAXRoleAttribute) as? String) == kAXListRole { return element }
        for child in (value(element, kAXChildrenAttribute) as? [AXUIElement] ?? []).prefix(dockSearchChildrenPerElement)
        {
            if let list = dockList(in: child, depth: depth + 1) { return list }
        }
        return nil
    }
}
