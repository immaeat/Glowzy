import AppKit
import SpriteKit
import SwiftUI
import XCTest
@testable import Glowzy

@MainActor
final class SurfaceProviderTests: XCTestCase {
    private let screen = ScreenTarget(
        id: "test", name: "Test", frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 60, width: 1440, height: 812))

    func testBuiltInProvidersHaveUniqueIDsInSidebarOrder() {
        let providers = BuiltInSurfaces.makeProviders()
        XCTAssertEqual(providers.map(\.descriptor.id), [.menuBar, .dock, .window])
        let service = SystemTargetService(providers: providers)
        for id in SurfaceID.builtIn {
            XCTAssertEqual(service.provider(for: id)?.descriptor.id, id)
        }
    }

    func testResolverFiltersByApplication() {
        let provider = ShelfProvider()
        let context = SurfaceContext(screens: [screen])
        let snapshot = DesktopSnapshot(screens: [screen], targets: [.shelf: provider.targets(in: context)])
        let placement = Placement(surface: .shelf)
        func ids(applications: Set<String>? = nil) -> [String] {
            TargetResolver.resolve(
                placement: placement, snapshot: snapshot,
                windowApplicationIDs: applications
            ).map(\.id)
        }
        XCTAssertEqual(ids(), ["first", "second"])
        XCTAssertEqual(ids(applications: ["app.second"]), ["second"])
        XCTAssertEqual(ids(applications: []), [])
    }

    func testNewSurfaceIsDrawnAndConfiguredWithoutChangingTheEngine() throws {
        guard let display = NSScreen.screens.first else { throw XCTSkip("No display attached") }
        let screen = ScreenTarget(id: "display", name: "Display", frame: display.frame, visibleFrame: display.frame)
        let provider = ShelfProvider()
        let store = GlowzyStore(
            storage: SettingsStorage(url: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)),
            surfaces: BuiltInSurfaces.makeProviders() + [provider])
        var placement = store.placement(for: .shelf)
        placement.isEnabled = true
        XCTAssertEqual(store.status(for: placement), "Shelf is empty")

        let targets = provider.targets(in: SurfaceContext(screens: [screen]))
        let overlays = OverlayController(styles: .standard)
        defer { overlays.closeAll() }
        let presentation = overlays.synchronize(
            settings: GlowzySettings(placements: [placement]),
            snapshot: DesktopSnapshot(screens: [screen], targets: [.shelf: targets]), sessionActive: true)
        XCTAssertEqual(presentation, [placement.id: .visible])
        XCTAssertEqual(overlays.windowNumbers.count, targets.count)

        let layout = try XCTUnwrap(targets.first).arrange(placement.decoration, styles: .standard)
        XCTAssertEqual(layout.behavior, provider.descriptor.behavior)
        XCTAssertEqual(layout.sag, 0)
    }

    func testRigidSurfaceKeepsTheStrandStillAndBendsItAroundObstacles() throws {
        let behavior = SurfaceBehavior(swings: false, allowsSag: false, obstacleReach: 100)
        let target = CGRect(x: 100, y: 100, width: 600, height: 40)
        let placement = DecorationLayout.arrange(
            Decoration(), in: target, edge: .top, styles: .standard, behavior: behavior)
        var free = placement
        free.behavior = SurfaceBehavior()
        XCTAssertGreaterThan(
            DecorationLayout.renderBounds(in: target, arrangement: placement, styles: .standard).maxY,
            DecorationLayout.renderBounds(in: target, arrangement: free, styles: .standard).maxY)

        let mask = CGRect(x: 0, y: 0, width: 900, height: 300)
        let scene = DecorationScene(size: mask.size, styles: .standard)
        scene.configure(placement, targetRect: target, visibleRegions: [mask])
        let cable = try XCTUnwrap(scene.childNode(withName: "//cable") as? SKShapeNode)
        let rest = try XCTUnwrap(cable.path).boundingBox
        scene.configure(
            placement, targetRect: target, visibleRegions: [mask],
            obstacles: [CGRect(x: 300, y: 120, width: 60, height: 60)])
        XCTAssertGreaterThan(try XCTUnwrap(cable.path).boundingBox.maxY, rest.maxY)
    }

    func testSingleFlightReadRunsOneReadAndDropsCancelledReplies() async {
        let reader = SingleFlightRead()
        var delivered: [Int] = []
        let done = expectation(description: "Fresh reply")
        var resume: CheckedContinuation<Void, Never>?
        let started = expectation(description: "Started")
        reader.start {
            await withCheckedContinuation {
                resume = $0
                started.fulfill()
            }
            return 1
        } deliver: {
            delivered.append($0)
        }
        reader.start {
            2
        } deliver: {
            delivered.append($0)
        }
        await fulfillment(of: [started], timeout: 2)
        reader.cancel()
        resume?.resume()
        reader.start {
            3
        } deliver: {
            delivered.append($0)
            done.fulfill()
        }
        await fulfillment(of: [done], timeout: 2)
        XCTAssertEqual(delivered, [3])
    }
}

extension SurfaceID {
    fileprivate static let shelf = SurfaceID(rawValue: "test.shelf")
}

private final class ShelfProvider: SurfaceProvider {
    let descriptor = SurfaceDescriptor(
        id: .shelf, title: "Shelf", symbol: "books.vertical", enableTitle: "Decorate the shelf",
        unavailableStatus: "Shelf is empty", behavior: SurfaceBehavior(swings: false, allowsSag: false))

    func targets(in context: SurfaceContext) -> [SurfaceTarget] {
        context.screens.flatMap { screen in
            ["first", "second"].enumerated().map { index, name in
                SurfaceTarget(
                    id: name,
                    frame: CGRect(
                        x: screen.frame.minX + 100, y: screen.frame.minY + 150 + CGFloat(index) * 120, width: 400,
                        height: 40),
                    screen: screen, edge: .top, level: .floating, behavior: descriptor.behavior,
                    applicationID: "app.\(name)")
            }
        }
    }
}
