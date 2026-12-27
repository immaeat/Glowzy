import XCTest
@testable import Glowzy

@MainActor
final class WindowSurfaceProviderTests: XCTestCase {
    private static let pid: pid_t = 333_333
    private let frame = CGRect(x: 0, y: 0, width: 1000, height: 700)

    func testClosedWindowsAreForgottenAndHiddenOnesAreKept() async {
        var reply = WindowDiscovery(windows: [window(1), window(2), window(3)])
        var requests: [WindowDiscoveryRequest] = []
        let provider = WindowSurfaceProvider { request in
            requests.append(request)
            return reply
        }
        defer { provider.reset() }
        await discover(provider)
        XCTAssertEqual(Set(provider.knownWindows.keys), [1, 2, 3])

        // Window 2 is on another Space: no Accessibility entry, but WindowServer still has it.
        reply = WindowDiscovery(windows: [window(1)], closed: [3])
        await discover(provider)
        XCTAssertEqual(requests.last?.known, [1, 2, 3])
        XCTAssertEqual(Set(provider.knownWindows.keys), [1, 2])
    }

    func testPendingWindowIsDroppedOnceTheNextReadNoLongerReportsIt() async {
        var pending = window(0)
        pending.id = "pending"
        var reply = WindowDiscovery(windows: [pending])
        let provider = WindowSurfaceProvider { _ in reply }
        defer { provider.reset() }
        await discover(provider)
        XCTAssertTrue(provider.knownWindows.isEmpty)
        let record = WindowRecord(number: 7, pid: Self.pid, frame: frame, layer: 0, alpha: 1)
        provider.update(context: context(records: [record]), event: .geometry) {}
        XCTAssertEqual(provider.windows.map(\.number), [7])

        reply = WindowDiscovery(windows: [], closed: [7])
        await discover(provider)
        provider.update(context: context(records: [record]), event: .geometry) {}
        XCTAssertTrue(provider.windows.isEmpty)
    }

    func testNothingIsReadWhileDecorationsAreHidden() async {
        var reads = 0
        let provider = WindowSurfaceProvider { _ in
            reads += 1
            return WindowDiscovery(windows: [])
        }
        defer { provider.reset() }
        provider.update(context: context(isDecorating: false), event: .discovery) {}
        await Task.yield()
        XCTAssertEqual(reads, 0)
        await discover(provider)
        XCTAssertEqual(reads, 1)
    }

    func testReaderReportsOnlyWindowsThatNoLongerExist() async throws {
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.orderFrontRegardless()
        defer { panel.close() }
        let number = try XCTUnwrap(CGWindowID(exactly: panel.windowNumber))
        let request = WindowDiscoveryRequest(
            apps: [], records: [], primaryHeight: 0, known: [number, .max - 1])
        let discovery = await WindowAccessibilityReader().read(request)
        XCTAssertEqual(discovery.closed, [.max - 1])
    }

    private func discover(_ provider: WindowSurfaceProvider) async {
        let delivered = expectation(description: "Discovery was delivered")
        provider.update(context: context(), event: .discovery) { delivered.fulfill() }
        await fulfillment(of: [delivered], timeout: 2)
    }

    private func window(_ number: CGWindowID) -> WindowTarget {
        WindowTarget(
            id: "\(Self.pid):\(number)", number: number, pid: Self.pid, bundleID: "test.app", frame: frame, order: 0)
    }

    private func context(records: [WindowRecord] = [], isDecorating: Bool = true) -> SurfaceContext {
        SurfaceContext(
            records: records,
            applications: RunningApplications([
                TrackedApplication(pid: Self.pid, bundleID: "test.app", name: "Test", isRegular: true, isHidden: false)
            ]),
            primaryHeight: 700, accessibilityGranted: true, isDecorating: isDecorating, enabledSurfaces: [.window])
    }
}
