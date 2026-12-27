import AppKit
import XCTest
@testable import Glowzy

@MainActor
final class WindowMotionTests: XCTestCase {
    private let step = 1.0 / 120
    private let start = CGRect(x: 100, y: 200, width: 600, height: 400)

    private func motion(_ positions: [CGFloat]) -> WindowMotion {
        var motion = WindowMotion()
        for (index, x) in positions.enumerated() {
            motion.observe(start.offsetBy(dx: x, dy: 0), at: 10 + Double(index) * step)
        }
        return motion
    }

    func testSteadyDragIsPlacedAheadByTheReadDelay() {
        let offset = motion((0..<10).map { CGFloat($0) * 5 }).offset  // 600 points per second
        XCTAssertEqual(offset.dx, 6, accuracy: 0.01)
        XCTAssertEqual(offset.dy, 0)
    }

    func testLeadIsLimited() {
        XCTAssertEqual(motion((0..<10).map { CGFloat($0) * 60 }).offset.dx, 20, accuracy: 0.01)
    }

    func testRepeatedSampleKeepsTheLeadButAStopRemovesIt() {
        let moving = (0..<10).map { CGFloat($0) * 5 }
        XCTAssertGreaterThan(motion(moving + [45]).offset.dx, 0)
        XCTAssertEqual(motion(moving + [45, 45, 45]).offset, .zero)
    }

    func testTurnRemovesTheLeadAtOnce() {
        XCTAssertEqual(motion((0..<10).map { CGFloat($0) * 5 } + [40]).offset, .zero)
    }

    func testResizeSlowMovementAndRepeatedDeliveriesAreNotPredicted() {
        XCTAssertEqual(motion((0..<10).map { CGFloat($0) * 0.2 }).offset, .zero)
        var resized = motion((0..<10).map { CGFloat($0) * 5 })
        var frame = start
        frame.size.width += 5
        resized.observe(frame, at: 11)
        XCTAssertEqual(resized.offset, .zero)
        var repeated = WindowMotion()
        for x in 0..<10 { repeated.observe(start.offsetBy(dx: CGFloat(x) * 5, dy: 0), at: 10) }
        XCTAssertEqual(repeated.offset, .zero)
    }

    func testProviderPredictsOnlyWhileThePointerIsPressed() async throws {
        let screen = ScreenTarget(
            id: "test", name: "Test", frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 60, width: 1440, height: 812))
        for pressed in [true, false] {
            let window = WindowTarget(
                id: "42:7", number: 7, pid: 42, bundleID: "test.app", frame: start, order: 0)
            let provider = WindowSurfaceProvider { _ in WindowDiscovery(windows: [window], closed: []) }
            var context = SurfaceContext(screens: [screen])
            context.applications = RunningApplications([
                TrackedApplication(pid: 42, bundleID: "test.app", name: "Test", isRegular: true, isHidden: false)
            ])
            context.primaryHeight = 900
            context.accessibilityGranted = true
            context.isDecorating = true
            context.enabledSurfaces = [.window]
            context.isPointerPressed = pressed
            let discovered = expectation(description: "Discovery")
            provider.update(context: context, event: .discovery) { discovered.fulfill() }
            await fulfillment(of: [discovered], timeout: 2)
            var frame = start
            for index in 0..<10 {
                frame = start.offsetBy(dx: CGFloat(index) * 5, dy: 0)
                context.records = [WindowRecord(number: 7, pid: 42, frame: frame, layer: 0, alpha: 1)]
                context.recordsTime = 10 + Double(index) * step
                provider.update(context: context, event: .geometry) {}
            }
            let target = try XCTUnwrap(provider.targets(in: context).first)
            XCTAssertEqual(target.frame.minX - frame.minX, pressed ? 6 : 0, accuracy: 0.01)
            XCTAssertEqual(provider.windows.first?.frame, frame)
            provider.reset()
        }
    }

    func testDisplayLinkSlowsDownWhenIdleAndRecovers() throws {
        guard !NSScreen.screens.isEmpty else { throw XCTSkip("No display attached") }
        let driver = DisplayRefreshDriver()
        defer { driver.stop() }
        var frames = 0
        driver.start(screens: NSScreen.screens) { frames += 1 }
        driver.isPaused = false
        func count(for duration: TimeInterval) -> Int {
            let before = frames
            RunLoop.main.run(until: Date(timeIntervalSinceNow: duration))
            return frames - before
        }
        _ = count(for: 1.3)
        XCTAssertTrue(driver.isIdle)
        let idle = count(for: 1)
        XCTAssertLessThanOrEqual(idle, 40)
        XCTAssertGreaterThan(idle, 10)
        driver.noteActivity()
        XCTAssertFalse(driver.isIdle)
        let active = count(for: 0.8)
        print("Refresh probe: idle \(idle)/s, active \(Double(active) / 0.8)/s")
        XCTAssertGreaterThan(active, idle)
    }
}
