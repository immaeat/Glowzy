import AppKit
import QuartzCore
import SpriteKit
import XCTest
@testable import Glowzy

@MainActor
final class MotionSynchronizationTests: XCTestCase {
    func testSystemOverlaysDoNotMaskWindowDockOrMenuBarDecorations() throws {
        let screen = ScreenTarget(
            id: "test", name: "Test", frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 60, width: 1440, height: 812))
        let window = WindowTarget(
            id: "window", number: 1, pid: 42, bundleID: "test.app", frame: screen.visibleFrame, order: 2)
        let records = [
            WindowRecord(
                number: 2, pid: 99, frame: screen.frame, layer: Int(CGWindowLevelForKey(.dockWindow)), alpha: 1),
            WindowRecord(
                number: 3, pid: 100, frame: screen.frame, layer: Int(CGWindowLevelForKey(.overlayWindow)), alpha: 1),
        ]
        let snapshot = DesktopSnapshot.desktop(
            screens: [screen], windows: [window], records: records, applicationPIDs: [42],
            dockFrame: CGRect(x: 300, y: 10, width: 700, height: 60))
        for kind in SurfaceID.builtIn {
            let target = try XCTUnwrap(
                TargetResolver.resolve(
                    placement: Placement(surface: kind), snapshot: snapshot
                ).first)
            XCTAssertTrue(target.occluders.isEmpty, "System overlays must composite naturally for \(kind)")
        }
    }

    func testUtilityWindowsDoNotTriggerFullScreenHidingOrOcclusion() throws {
        let screen = ScreenTarget(
            id: "test", name: "Test", frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 60, width: 1440, height: 812))
        let utility = WindowRecord(number: 2, pid: 99, frame: screen.frame, layer: 0, alpha: 1)
        var normal = WindowRecord(number: 1, pid: 42, frame: screen.visibleFrame, layer: 0, alpha: 1)
        XCTAssertTrue(
            TargetResolver.fullScreenIDs(screens: [screen], records: [utility, normal], applicationPIDs: [42]).isEmpty)
        let window = WindowTarget(
            id: "window", number: 1, pid: 42, bundleID: "test.app", frame: normal.frame, order: 1)
        let snapshot = DesktopSnapshot.desktop(
            screens: [screen], windows: [window], records: [utility, normal], applicationPIDs: [42])
        let target = try XCTUnwrap(
            TargetResolver.resolve(
                placement: Placement(surface: .window), snapshot: snapshot
            ).first)
        XCTAssertTrue(target.occluders.isEmpty)
        normal.frame = screen.frame
        XCTAssertEqual(
            TargetResolver.fullScreenIDs(screens: [screen], records: [utility, normal], applicationPIDs: [42]),
            [screen.id])
    }

    func testSettingsSnapshotIsCoalescedWhileCurrentGeometryKeepsUpdating() throws {
        guard let screen = NSScreen.screens.first else { throw XCTSkip("No display attached") }
        let service = SystemTargetService()
        let driver = DisplayRefreshDriver()
        let window = NSPanel(
            contentRect: CGRect(x: screen.frame.midX, y: screen.frame.midY, width: 200, height: 100),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        defer {
            driver.stop()
            service.stop()
            window.close()
        }
        var currentUpdates = 0
        service.onChange = { currentUpdates += 1 }
        service.isDecorating = true
        service.start()
        let finished = expectation(description: "Current geometry and settings publication")
        var previous = service.snapshot
        var settingsUpdates = 0
        var frames = 0
        driver.start(screens: NSScreen.screens) {
            guard frames < 90 else { return }
            window.setFrameOrigin(CGPoint(x: screen.frame.midX + Double(frames), y: screen.frame.midY))
            if service.snapshot != previous {
                settingsUpdates += 1
                previous = service.snapshot
            }
            frames += 1
            if frames == 90 {
                driver.isPaused = true
                finished.fulfill()
            }
        }
        driver.isPaused = false
        wait(for: [finished], timeout: 5)
        XCTAssertGreaterThan(currentUpdates, 20)
        XCTAssertLessThan(settingsUpdates, currentUpdates / 2)
        XCTAssertLessThanOrEqual(settingsUpdates, 2)
    }

    func testDockFollowsWindowServerFramesInsteadOfStaleAccessibilityGeometry() {
        for reference in [
            CGRect(x: 300, y: 0, width: 700, height: 60),
            CGRect(x: 0, y: 200, width: 60, height: 700),
            CGRect(x: 1380, y: 200, width: 60, height: 700),
        ] {
            var tracking = DockTracking()
            for step in 0..<30 {
                var frame = reference
                if frame.width > frame.height {
                    frame.origin.y -= Double(step) * 2
                } else {
                    frame.origin.x += Double(step) * 2
                }
                let record = WindowRecord(
                    number: 10, pid: 42, frame: frame,
                    layer: Int(CGWindowLevelForKey(.dockWindow)), alpha: 1)
                let result = tracking.geometry(records: [record], pid: 42, referenceFrame: reference)
                XCTAssertEqual(result.frame, frame)
                XCTAssertTrue(result.visible)
            }
        }
    }

    func testHiddenDockPrewarmsWithoutShowingStaleGeometry() {
        var tracking = DockTracking()
        let frame = CGRect(x: 300, y: 0, width: 700, height: 60)
        let hidden = tracking.geometry(records: [], pid: 42, referenceFrame: frame)
        XCTAssertEqual(hidden.frame, frame)
        XCTAssertFalse(hidden.visible)
        let unrelated = WindowRecord(number: 10, pid: 42, frame: frame, layer: 0, alpha: 1)
        XCTAssertFalse(tracking.geometry(records: [unrelated], pid: 42, referenceFrame: frame).visible)
        var visible = unrelated
        visible.layer = Int(CGWindowLevelForKey(.dockWindow))
        XCTAssertTrue(tracking.geometry(records: [visible], pid: 42, referenceFrame: frame).visible)
        XCTAssertEqual(tracking.geometry(records: [], pid: 42, referenceFrame: nil).frame, frame)
        XCTAssertNil(tracking.geometry(records: [], pid: 43, referenceFrame: nil).frame)
        XCTAssertNil(tracking.geometry(records: [visible], pid: nil, referenceFrame: frame).frame)
    }

    func testDisplaySizedDockWindowUsesInnerAccessibilityFrame() {
        let display = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let record = WindowRecord(
            number: 45, pid: 42, frame: display, layer: Int(CGWindowLevelForKey(.dockWindow)), alpha: 1)
        var tracking = DockTracking()
        let unknown = tracking.geometry(records: [record], pid: 42, referenceFrame: nil, screens: [display])
        XCTAssertNil(unknown.frame)
        XCTAssertFalse(unknown.visible)
        XCTAssertTrue(unknown.needsAccessibilityFrames)
        for step in 0..<30 {
            let frame = CGRect(x: 300, y: -60 + step * 2, width: 700, height: 60)
            let result = tracking.geometry(records: [record], pid: 42, referenceFrame: frame, screens: [display])
            XCTAssertEqual(result.frame, frame)
            XCTAssertTrue(result.visible)
        }
    }

    func testDockMagnificationMovesTheSameBulbsUntilTheLayoutChanges() throws {
        let controller = OverlayController(styles: .standard)
        defer { controller.closeAll() }
        let screen = ScreenTarget(
            id: "test", name: "Test", frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 60, width: 1440, height: 812))
        let placement = Placement(surface: .dock)
        let settings = GlowzySettings(placements: [placement])
        for edge in [AttachmentEdge.top, .left, .right] {
            var tracking = DockTracking()
            let horizontal = edge == .top
            let rest =
                horizontal
                ? CGRect(x: 320, y: 0, width: 620, height: 50)
                : CGRect(x: edge == .right ? 0 : 1390, y: 140, width: 50, height: 620)
            let tiles = (0..<15).map { index in
                horizontal
                    ? CGRect(x: rest.minX + 10 + Double(index) * 40, y: 0, width: 40, height: 40)
                    : CGRect(x: rest.minX + 5, y: rest.minY + 10 + Double(index) * 40, width: 40, height: 40)
            }
            var stretched = rest
            if horizontal { stretched.size.width += 140 } else { stretched.size.height += 140 }
            var magnified = tiles
            magnified[7] = magnified[7].insetBy(dx: -26, dy: -26)

            func render(_ frame: CGRect, icons: [CGRect]?) throws -> [SKNode] {
                tracking.updateLayout(frame: frame, iconFrames: icons)
                controller.synchronize(
                    settings: settings,
                    snapshot: DesktopSnapshot.desktop(
                        screens: [screen], dockFrame: frame, dockLayoutLength: tracking.layoutLength,
                        dockIconFrames: icons ?? []),
                    sessionActive: true)
                let number = try XCTUnwrap(controller.windowNumbers.first)
                let panel = try XCTUnwrap(NSApp.window(withWindowNumber: Int(number)))
                let surface = try XCTUnwrap(panel.contentView as? DecorationSurfaceView)
                let content = try XCTUnwrap(surface.decorationScene.children.first?.children.first)
                return content.children.filter { $0.children.contains { $0 is SKSpriteNode } }
            }

            let original = try render(rest, icons: tiles)
            XCTAssertEqual(
                original.count,
                DecorationLayout.arrange(placement, in: rest, edge: edge, styles: .standard).ornamentCount
            )
            let restPositions = original.map(\.position)
            for icons in [nil, magnified] {
                let stretchedBulbs = try render(stretched, icons: icons)
                XCTAssertEqual(stretchedBulbs.count, original.count)
                XCTAssertTrue(zip(stretchedBulbs, original).allSatisfy { $0 === $1 })
                XCTAssertNotEqual(stretchedBulbs.map(\.position), restPositions)
            }
            let returned = try render(rest, icons: tiles)
            XCTAssertEqual(returned.count, original.count)
            XCTAssertTrue(zip(returned, original).allSatisfy { $0 === $1 })
            XCTAssertEqual(returned.map(\.position), restPositions)

            var expanded = rest
            if horizontal { expanded.size.width += 40 } else { expanded.size.height += 40 }
            let addedTile = try XCTUnwrap(tiles.last).offsetBy(dx: horizontal ? 40 : 0, dy: horizontal ? 0 : 40)
            let resized = try render(expanded, icons: tiles + [addedTile])
            XCTAssertGreaterThan(resized.count, original.count)

            controller.closeAll()
            tracking = DockTracking()
            let initialBulbs = try render(stretched, icons: magnified)
            let settledBulbs = try render(rest, icons: tiles)
            XCTAssertEqual(settledBulbs.count, initialBulbs.count)
            XCTAssertTrue(zip(settledBulbs, initialBulbs).allSatisfy { $0 === $1 })
            controller.closeAll()
        }
    }

    func testMovingWindowPreservesSurfaceSizeAtScreenEdges() throws {
        let controller = OverlayController(styles: .standard)
        defer { controller.closeAll() }
        let screen = ScreenTarget(
            id: "test", name: "Test", frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 60, width: 1440, height: 812))
        let placement = Placement(surface: .window)
        let settings = GlowzySettings(placements: [placement], isPaused: true)
        var window = WindowTarget(
            id: "test-window", number: 1, pid: 42, bundleID: "test.app",
            frame: CGRect(x: 100, y: 500, width: 600, height: 300), order: 0)
        var firstPanel: NSWindow?
        for origin in [CGPoint(x: 100, y: 500), CGPoint(x: -100, y: 650), CGPoint(x: 1200, y: -250)] {
            window.frame.origin = origin
            controller.synchronize(
                settings: settings, snapshot: DesktopSnapshot.desktop(screens: [screen], windows: [window]),
                sessionActive: true)
            let number = try XCTUnwrap(controller.windowNumbers.first)
            let panel = try XCTUnwrap(NSApp.window(withWindowNumber: Int(number)))
            if let firstPanel { XCTAssertTrue(firstPanel === panel) } else { firstPanel = panel }
            let automatic = DecorationLayout.arrange(
                placement, in: window.frame, edge: .top, styles: .standard)
            XCTAssertEqual(
                panel.frame,
                DecorationLayout.renderBounds(in: window.frame, arrangement: automatic, styles: .standard).integral)
        }
    }

    func testDisplayLinkedReadAndPlacementUseCurrentWindowServerFrame() throws {
        guard let screen = NSScreen.screens.first else { throw XCTSkip("No display attached") }
        let driver = DisplayRefreshDriver()
        let controller = OverlayController(styles: .standard)
        let window = NSPanel(
            contentRect: CGRect(x: screen.frame.midX - 150, y: screen.frame.midY, width: 300, height: 180),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.orderFrontRegardless()
        defer {
            driver.stop()
            controller.closeAll()
            window.close()
        }
        let number = CGWindowID(window.windowNumber)
        let targetScreen = ScreenTarget(
            id: "test", name: "Test", frame: screen.frame, visibleFrame: screen.visibleFrame)
        let placement = Placement(surface: .window)
        let settings = GlowzySettings(placements: [placement], isPaused: true)
        let finished = expectation(description: "Display-linked geometry samples")
        var durations: [Double] = []
        var started: TimeInterval?
        var observedLag: [Double] = []
        var sample = 0
        driver.start(screens: NSScreen.screens) {
            guard sample < 90 else { return }
            let begin = CACurrentMediaTime()
            if started == nil { started = begin }
            window.setFrameOrigin(CGPoint(x: screen.frame.midX - 150 + Double(sample), y: screen.frame.midY))
            let readStarted = CACurrentMediaTime()
            let records = WindowMetadata.read(primaryHeight: screen.frame.height, ignoring: controller.windowNumbers)
            if let index = records.firstIndex(where: { $0.number == number }) {
                let record = records[index]
                observedLag.append(window.frame.minX - record.frame.minX)
                let target = WindowTarget(
                    id: "fixture", number: number, pid: record.pid, bundleID: "fixture.app",
                    frame: record.frame, order: index)
                controller.synchronize(
                    settings: settings,
                    snapshot: DesktopSnapshot.desktop(screens: [targetScreen], windows: [target], records: records),
                    sessionActive: true)
                if let overlayNumber = controller.windowNumbers.first,
                    let panel = NSApp.window(withWindowNumber: Int(overlayNumber))
                {
                    let layout = DecorationLayout.arrange(
                        placement, in: record.frame, edge: .top, styles: .standard)
                    XCTAssertEqual(
                        panel.frame,
                        DecorationLayout.renderBounds(in: record.frame, arrangement: layout, styles: .standard).integral
                    )
                } else {
                    XCTFail("Missing decoration panel")
                }
            } else {
                // A newly ordered window is published asynchronously by WindowServer.
                if sample >= 10 { XCTFail("Fixture missing from WindowServer") }
            }
            if sample >= 10 { durations.append((CACurrentMediaTime() - readStarted) * 1000) }
            sample += 1
            if sample == 90 {
                driver.isPaused = true
                let sorted = durations.sorted()
                let elapsed = CACurrentMediaTime() - (started ?? begin)
                print(
                    "Motion probe: \(sample) display callbacks in \(elapsed)s; "
                        + "read + placement p50=\(sorted[sorted.count / 2])ms, "
                        + "p95=\(sorted[Int(Double(sorted.count - 1) * 0.95)])ms, max=\(sorted.last ?? 0)ms; "
                        + "WindowServer observation lag at 1pt/callback: \(observedLag.max() ?? 0)pt")
                finished.fulfill()
            }
        }
        driver.isPaused = false
        wait(for: [finished], timeout: 5)
    }
}
