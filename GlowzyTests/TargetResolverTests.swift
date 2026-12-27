import XCTest
@testable import Glowzy

@MainActor
final class TargetResolverTests: XCTestCase {
    private var screen: ScreenTarget {
        ScreenTarget(
            id: "display", name: "Display", frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 60, width: 1440, height: 812))
    }

    func testWindowTrackingFollowsEveryGeometryFrameWithoutRediscoveringAX() {
        let known = WindowTarget(
            id: "1:5", number: 5, pid: 1, bundleID: "example.app",
            frame: .zero, order: 10)
        for step in 0..<60 {
            let frame = CGRect(x: step * 5, y: 100 + step, width: 500 + step, height: 300)
            let records = [WindowRecord(number: 5, pid: 1, frame: frame, layer: 0, alpha: 1)]
            let tracked = WindowTracking.visibleWindows(known: [known], records: records)
            XCTAssertEqual(tracked.first?.frame, frame)
            XCTAssertEqual(tracked.first?.order, 0)
        }
        XCTAssertTrue(WindowTracking.visibleWindows(known: [known], records: []).isEmpty)
        let record = WindowRecord(number: 5, pid: 1, frame: screen.visibleFrame, layer: 0, alpha: 1)
        XCTAssertEqual(WindowTracking.visibleWindows(known: [known], records: [record]).first?.frame, record.frame)
    }

    func testPendingWindowBindsAsSoonAsWindowServerPublishesIt() {
        let known = WindowTarget(
            id: "pending", number: 0, pid: 1, bundleID: "example.app",
            frame: screen.visibleFrame, order: Int.max)
        let record = WindowRecord(number: 42, pid: 1, frame: screen.visibleFrame, layer: 0, alpha: 1)
        XCTAssertEqual(WindowTracking.visibleWindows(known: [known], records: [record]).first?.number, 42)
        var ambiguous = record
        ambiguous.number = 43
        XCTAssertTrue(WindowTracking.visibleWindows(known: [known], records: [record, ambiguous]).isEmpty)
    }

    func testHiddenDockHasGeometryForPrewarming() {
        let placement = Placement(surface: .dock)
        let snapshot = DesktopSnapshot.desktop(
            screens: [screen], dockFrame: CGRect(x: 300, y: 0, width: 700, height: 60),
            dockVisible: false)
        let resolved = TargetResolver.resolve(placement: placement, snapshot: snapshot)
        XCTAssertEqual(resolved.count, 1)
        XCTAssertEqual(resolved.first?.isVisible, false)
    }

    func testAutomaticSurfaceDecoratesAllConnectedDisplays() {
        var second = screen
        second.id = "second"
        second.frame.origin.x = 1440
        let placement = Placement(surface: .menuBar)
        let resolved = TargetResolver.resolve(
            placement: placement,
            snapshot: DesktopSnapshot.desktop(screens: [screen, second]))
        XCTAssertEqual(resolved.count, 2)
    }

    func testFullScreenDetectionOnInactiveDisplayAndNormalMaximizedWindow() {
        let record = WindowRecord(number: 1, pid: 1, frame: screen.frame, layer: 0, alpha: 1)
        XCTAssertEqual(TargetResolver.fullScreenIDs(screens: [screen], records: [record]), [screen.id])
        var maximized = record
        maximized.frame = screen.visibleFrame
        XCTAssertTrue(TargetResolver.fullScreenIDs(screens: [screen], records: [maximized]).isEmpty)
    }

    func testWindowsAreCoveredByWindowsInFront() {
        let placement = Placement(surface: .window)
        let window = WindowTarget(
            id: "window", number: 2, pid: 1, bundleID: "example.app",
            frame: screen.visibleFrame, order: 1)
        let blocker = WindowRecord(
            number: 3, pid: 2, frame: CGRect(x: 0, y: 300, width: 500, height: 400),
            layer: 0, alpha: 1)
        let snapshot = DesktopSnapshot.desktop(screens: [screen], windows: [window], records: [blocker])
        let resolved = TargetResolver.resolve(placement: placement, snapshot: snapshot)
        XCTAssertEqual(resolved.count, 1)
        XCTAssertEqual(resolved.first?.occluders, [blocker.frame])
        XCTAssertTrue(
            TargetResolver.resolve(
                placement: placement, snapshot: DesktopSnapshot.desktop(screens: [screen])
            ).isEmpty)
        var other = window
        other.id = "other"
        other.number = 4
        other.bundleID = "other.app"
        let multipleApps = DesktopSnapshot.desktop(screens: [screen], windows: [window, other], records: [blocker])
        XCTAssertEqual(
            Set(TargetResolver.resolve(placement: placement, snapshot: multipleApps).map(\.id)),
            [window.id, other.id])
        XCTAssertEqual(
            TargetResolver.resolve(
                placement: placement, snapshot: multipleApps, windowApplicationIDs: ["other.app"]
            ).map(\.id), [other.id])
    }

    func testDockFollowsAllThreeOrientations() {
        let placement = Placement(surface: .dock)
        for (frame, edge) in [
            (CGRect(x: 300, y: 0, width: 800, height: 60), AttachmentEdge.top),
            (CGRect(x: 0, y: 200, width: 60, height: 600), AttachmentEdge.right),
            (CGRect(x: 1380, y: 200, width: 60, height: 600), AttachmentEdge.left),
        ] {
            let snapshot = DesktopSnapshot.desktop(screens: [screen], dockFrame: frame)
            let resolved = TargetResolver.resolve(placement: placement, snapshot: snapshot)
            XCTAssertEqual(resolved.first?.edge, edge)
        }
    }

    func testHiddenDockWithoutGeometryHasNoTargets() {
        let snapshot = DesktopSnapshot.desktop(screens: [screen])
        XCTAssertTrue(TargetResolver.resolve(placement: Placement(surface: .dock), snapshot: snapshot).isEmpty)
    }

    func testRunningApplicationsAreClassifiedOnce() {
        let applications = RunningApplications([
            TrackedApplication(pid: 1, bundleID: "a", name: "A", isRegular: true, isHidden: false),
            TrackedApplication(pid: 2, bundleID: "b", isRegular: true, isHidden: true),
            TrackedApplication(pid: 3, bundleID: "agent", name: "Agent", isRegular: false, isHidden: false),
            TrackedApplication(
                pid: ProcessInfo.processInfo.processIdentifier, bundleID: "self", isRegular: true, isHidden: true),
        ])
        XCTAssertEqual(applications.visiblePIDs, [1])
        XCTAssertEqual(applications.names, ["a": "A", "b": "b"])
    }

    func testOwnSettingsWindowCoversDecorationsAlthoughGlowzyIsAMenuBarApp() {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let applications = RunningApplications([
            TrackedApplication(pid: ownPID, bundleID: "self", name: "Glowzy", isRegular: false, isHidden: false)
        ])
        XCTAssertEqual(applications.visiblePIDs, [ownPID])
        XCTAssertTrue(applications.names.isEmpty)
        let settings = WindowRecord(
            number: 3, pid: ownPID, frame: CGRect(x: 0, y: 300, width: 500, height: 400), layer: 0, alpha: 1)
        let window = WindowTarget(
            id: "window", number: 2, pid: ownPID + 1, bundleID: "example.app", frame: screen.visibleFrame, order: 1)
        let snapshot = DesktopSnapshot.desktop(
            screens: [screen], windows: [window], records: [settings], applicationPIDs: applications.visiblePIDs)
        XCTAssertEqual(snapshot.targets[.window]?.first?.occluders, [settings.frame])
    }
}
