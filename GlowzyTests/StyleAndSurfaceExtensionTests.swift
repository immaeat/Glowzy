import AppKit
import SpriteKit
import SwiftUI
import XCTest
@testable import Glowzy

@MainActor
final class StyleAndSurfaceExtensionTests: XCTestCase {
    func testRegisteredStylesAppearInOptionsPreviewAndOverlay() throws {
        let stock = StyleRegistry.standard
        let bulb = TestBulbStyle()
        let strand = TestStrandStyle()
        let catalog = StyleRegistry(
            ornaments: StyleRegistry.builtInOrnaments + [bulb], strands: StyleRegistry.builtInStrands + [strand])
        XCTAssertTrue(catalog.ornaments.all.contains { $0.id == bulb.id })
        XCTAssertTrue(catalog.strands.all.contains { $0.id == strand.id })

        var placement = Placement(surface: .menuBar)
        placement.decoration.ornamentStyle = bulb.id
        placement.decoration.strandStyle = strand.id
        let preview = NSHostingView(
            rootView: DecorationPreview(
                decoration: placement.decoration, styles: catalog, surface: MenuBarSurfaceProvider()
            ).frame(
                width: 400, height: 160))
        preview.frame = CGRect(x: 0, y: 0, width: 400, height: 160)
        preview.layoutSubtreeIfNeeded()
        let view = try XCTUnwrap(firstSurface(in: preview))
        view.layoutSubtreeIfNeeded()
        XCTAssertNotNil(view.decorationScene.childNode(withName: "//test-bulb"))
        XCTAssertNotNil(view.decorationScene.childNode(withName: "//test-strand"))

        guard let display = NSScreen.screens.first else { throw XCTSkip("No display attached") }
        let screen = ScreenTarget(
            id: "display", name: "Display", frame: display.frame,
            visibleFrame: display.frame.insetBy(dx: 0, dy: 28))
        let overlays = OverlayController(styles: catalog)
        defer { overlays.closeAll() }
        overlays.synchronize(
            settings: GlowzySettings(placements: [placement]), snapshot: DesktopSnapshot.desktop(screens: [screen]),
            sessionActive: true)
        let overlay = try XCTUnwrap(
            NSApp.windows.compactMap { $0.contentView as? DecorationSurfaceView }.first {
                $0.decorationScene.childNode(withName: "//test-strand") != nil
            })
        XCTAssertNotNil(overlay.decorationScene.childNode(withName: "//test-bulb"))
        let target = try XCTUnwrap(
            TargetResolver.resolve(
                placement: placement, snapshot: DesktopSnapshot.desktop(screens: [screen])
            )
            .first)
        let layout = target.arrange(placement.decoration, styles: catalog)
        XCTAssertGreaterThan(
            DecorationLayout.renderBounds(in: target.frame, arrangement: layout, styles: catalog).height,
            DecorationLayout.renderBounds(in: target.frame, arrangement: layout, styles: stock).height)
    }

    func testTinselAndBulbSelectionAreIndependentAndPreserveTheStrandOnResize() throws {
        let scene = DecorationScene(size: CGSize(width: 700, height: 150), styles: .standard)
        let mask = CGRect(origin: .zero, size: scene.size)
        var placement = Placement(surface: .window)
        placement.decoration.strandStyle = .tinsel
        let target = CGRect(x: 70, y: 25, width: 340, height: 85)
        scene.configure(
            DecorationLayout.arrange(placement, in: target, edge: .top, styles: .standard),
            targetRect: target, visibleRegions: [mask])
        let tuft = try XCTUnwrap(scene.childNode(withName: "//tinsel"))
        let cable = try XCTUnwrap(scene.childNode(withName: "//cable") as? SKShapeNode)
        XCTAssertGreaterThan(tuft.frame.height, cable.lineWidth * 4)
        let content = try XCTUnwrap(cable.parent)
        XCTAssertTrue(content.children.contains { $0.children.contains { $0 is SKSpriteNode } })

        placement.decoration.ornamentStyle = .off
        let resized = target.insetBy(dx: -40, dy: 0)
        let layout = DecorationLayout.arrange(placement, in: resized, edge: .top, styles: .standard)
        XCTAssertEqual(layout.ornamentCount, 0)
        scene.configure(layout, targetRect: resized, visibleRegions: [mask])
        XCTAssertTrue(scene.childNode(withName: "//tinsel") === tuft)
        XCTAssertFalse(content.children.contains { $0.children.contains { $0 is SKSpriteNode } })
        var wire = layout
        wire.decoration.strandStyle = .wire
        XCTAssertGreaterThan(
            DecorationLayout.renderBounds(in: resized, arrangement: layout, styles: .standard).height,
            DecorationLayout.renderBounds(in: resized, arrangement: wire, styles: .standard).height)
    }

    func testStyleIDsRoundTripWithLegacyDefaultsAndUnknownValues() throws {
        let decoder = JSONDecoder()
        let legacy = try decoder.decode(
            Decoration.self, from: Data(#"{"bulbShape":"star","garlandShape":"straight"}"#.utf8))
        XCTAssertEqual(legacy.ornamentStyle, .star)
        XCTAssertEqual(legacy.strandStyle, .wire)
        XCTAssertEqual(legacy.strandShape, .straight)

        let unknownJSON = #"{"bulbShape":"from-another-build","strandStyle":"custom-tinsel","garlandShape":"straight"}"#
        let unknown = try decoder.decode(Decoration.self, from: Data(unknownJSON.utf8))
        let saved = try JSONEncoder().encode(unknown.sanitized())
        let values = try XCTUnwrap(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        XCTAssertEqual(values["bulbShape"] as? String, "from-another-build")
        XCTAssertEqual(values["strandStyle"] as? String, "custom-tinsel")
        let catalog = StyleRegistry.standard
        XCTAssertEqual(catalog.ornament(for: unknown.ornamentStyle)?.id, .drop)
        XCTAssertEqual(catalog.strands[unknown.strandStyle].id, .wire)
        XCTAssertNil(catalog.ornament(for: .off))
    }

    func testStylesCanBeUndoneAndRedone() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storage = SettingsStorage(url: directory.appending(path: "settings.json"))
        let store = GlowzyStore(storage: storage)
        let original = Placement(surface: .dock)
        store.setPlacement(original)
        var updated = original
        updated.decoration.strandStyle = .tinsel
        updated.decoration.ornamentStyle = .off
        store.setPlacement(updated)
        store.undo()
        XCTAssertEqual(store.settings.placements, [original])
        store.redo()
        XCTAssertEqual(store.settings.placements, [updated])
        try storage.save(store.settings)
        XCTAssertEqual(try storage.load().placements, [updated])
    }

    func testDockAndMenuBarResolveWhileWindowAXIsPendingAndOldWindowReplyIsDiscarded() async throws {
        let frame = CGRect(x: 0, y: 0, width: 1000, height: 700)
        let screen = ScreenTarget(id: "test", name: "Test", frame: frame, visibleFrame: frame.insetBy(dx: 0, dy: 25))
        let windowPID: pid_t = 333_333
        let dockPID: pid_t = 444_444
        let windowFrame = frame.insetBy(dx: 150, dy: 150)
        let dockFrame = CGRect(x: 200, y: 0, width: 600, height: 56)
        let old = WindowTarget(
            id: "\(windowPID):1", number: 1, pid: windowPID, bundleID: "test.app", frame: windowFrame, order: 0)
        var new = old
        new.id = "\(windowPID):2"
        new.number = 2

        let windowStarted = expectation(description: "Window AX started")
        let dockFinished = expectation(description: "Dock AX completed independently")
        let staleReturned = expectation(description: "Old AX query returned")
        let unexpectedWindowUpdate = expectation(description: "Old AX result was applied")
        unexpectedWindowUpdate.isInverted = true
        let freshWindowUpdate = expectation(description: "New AX result was applied")
        var resumeOld: CheckedContinuation<Void, Never>?
        var windowReads = 0
        let windows = WindowSurfaceProvider { _ in
            windowReads += 1
            if windowReads == 1 {
                await withCheckedContinuation { continuation in
                    resumeOld = continuation
                    windowStarted.fulfill()
                }
                staleReturned.fulfill()
                return WindowDiscovery(windows: [old])
            }
            return WindowDiscovery(windows: [new])
        }
        let dock = DockSurfaceProvider { _, _, _ in .init(frame: dockFrame, iconFrames: nil) }
        let menu = MenuBarSurfaceProvider()
        defer {
            resumeOld?.resume()
            windows.reset()
            dock.reset()
        }
        let records = [
            WindowRecord(number: 1, pid: windowPID, frame: windowFrame, layer: 0, alpha: 1),
            WindowRecord(number: 2, pid: windowPID, frame: windowFrame, layer: 0, alpha: 1),
            WindowRecord(
                number: 3, pid: dockPID, frame: screen.frame, layer: Int(CGWindowLevelForKey(.dockWindow)), alpha: 1),
        ]
        let context = SurfaceContext(
            screens: [screen], records: records,
            applications: RunningApplications([
                TrackedApplication(
                    pid: windowPID, bundleID: "test.app", name: "Test", isRegular: true, isHidden: false),
                TrackedApplication(pid: dockPID, bundleID: "com.apple.dock", isRegular: false, isHidden: false),
            ]),
            primaryHeight: frame.height, accessibilityGranted: true, isDecorating: true,
            enabledSurfaces: [.window, .dock, .menuBar])
        windows.update(context: context, event: .discovery) { unexpectedWindowUpdate.fulfill() }
        dock.update(context: context, event: .discovery) { dockFinished.fulfill() }
        menu.update(context: context, event: .discovery) {}
        await fulfillment(of: [windowStarted, dockFinished], timeout: 2)

        dock.update(context: context, event: .cached) {}
        let resolvedDock = dock.targets(in: context)
        XCTAssertEqual(resolvedDock.first?.frame, dockFrame)
        XCTAssertTrue(resolvedDock.first?.isVisible == true)
        XCTAssertFalse(menu.descriptor.requiresAccessibility)
        XCTAssertEqual(menu.targets(in: context).count, 1)
        XCTAssertTrue(windows.targets(in: context).isEmpty)

        windows.reset()
        windows.update(context: context, event: .discovery) { freshWindowUpdate.fulfill() }
        resumeOld?.resume()
        resumeOld = nil
        await fulfillment(of: [freshWindowUpdate, staleReturned], timeout: 2)
        await fulfillment(of: [unexpectedWindowUpdate], timeout: 0.05)
        windows.update(context: context, event: .cached) {}
        XCTAssertEqual(windows.windows.map(\.number), [new.number])
    }

    func testDockDiscardsPendingAXReplyAfterTrackingReset() async {
        let oldFrame = CGRect(x: 0, y: 20, width: 60, height: 500)
        let newFrame = CGRect(x: 200, y: 0, width: 600, height: 60)
        let started = expectation(description: "Old Dock read started")
        let staleReturned = expectation(description: "Old Dock read returned")
        let fresh = expectation(description: "New Dock result was applied")
        let stale = expectation(description: "Old Dock result was applied")
        stale.isInverted = true
        var resume: CheckedContinuation<Void, Never>?
        var reads = 0
        let dock = DockSurfaceProvider { _, _, _ in
            reads += 1
            if reads == 1 {
                await withCheckedContinuation { continuation in
                    resume = continuation
                    started.fulfill()
                }
                staleReturned.fulfill()
                return .init(frame: oldFrame, iconFrames: [oldFrame])
            }
            return .init(frame: newFrame, iconFrames: nil)
        }
        let context = SurfaceContext(
            applications: RunningApplications([
                TrackedApplication(pid: 444_444, bundleID: "com.apple.dock", isRegular: false, isHidden: false)
            ]), primaryHeight: 700, accessibilityGranted: true, enabledSurfaces: [.dock])
        dock.update(context: context, event: .discovery) { stale.fulfill() }
        await fulfillment(of: [started], timeout: 2)
        defer {
            resume?.resume()
            dock.reset()
        }

        dock.reset()
        dock.update(context: context, event: .discovery) { fresh.fulfill() }
        await fulfillment(of: [fresh], timeout: 2)
        resume?.resume()
        resume = nil
        await fulfillment(of: [staleReturned], timeout: 2)
        await fulfillment(of: [stale], timeout: 0.05)
        dock.update(context: context, event: .cached) {}
        XCTAssertEqual(dock.state.frame, newFrame)
        XCTAssertTrue(dock.state.iconFrames.isEmpty)
    }

    func testOverlayReportsVisibilityUsingTheSameDecisionsAsThePanel() throws {
        guard let display = NSScreen.screens.first else { throw XCTSkip("No display attached") }
        let screen = ScreenTarget(id: "test", name: "Test", frame: display.frame, visibleFrame: display.visibleFrame)
        let frame = display.frame.insetBy(dx: 160, dy: 160)
        let window = WindowTarget(
            id: "42:10", number: 10, pid: 42, bundleID: "test.app", frame: frame, order: 1)
        let placement = Placement(surface: .window)
        let settings = GlowzySettings(placements: [placement])
        let overlays = OverlayController(styles: .standard)
        defer { overlays.closeAll() }
        var snapshot = DesktopSnapshot.desktop(screens: [screen], windows: [window])
        XCTAssertEqual(
            overlays.synchronize(settings: settings, snapshot: snapshot, sessionActive: true),
            [placement.id: .visible])
        let numbers = overlays.windowNumbers
        let panel = try XCTUnwrap(
            NSApp.windows.first { CGWindowID(exactly: $0.windowNumber).map(numbers.contains) == true })
        XCTAssertTrue(panel.isVisible)

        let blocker = WindowRecord(number: 11, pid: 43, frame: screen.frame, layer: 0, alpha: 1)
        snapshot = .desktop(screens: [screen], windows: [window], records: [blocker])
        snapshot.fullScreenIDs.insert(screen.id)
        XCTAssertEqual(
            overlays.synchronize(settings: settings, snapshot: snapshot, sessionActive: true),
            [placement.id: .fullScreen])
        XCTAssertFalse(panel.isVisible)

        snapshot.fullScreenIDs.removeAll()
        XCTAssertTrue(
            overlays.synchronize(settings: settings, snapshot: snapshot, sessionActive: true)
                .isEmpty)
        XCTAssertFalse(panel.isVisible)
    }

    private func firstSurface(in view: NSView) -> DecorationSurfaceView? {
        if let surface = view as? DecorationSurfaceView { return surface }
        return view.subviews.lazy.compactMap(firstSurface).first
    }
}

private struct TestBulbStyle: OrnamentStyle {
    let id = OrnamentStyleID(rawValue: "test.kite")
    let title: LocalizedStringResource = "Test bulb"

    func metrics(brightnessBoost: Double) -> OrnamentMetrics {
        OrnamentMetrics(
            size: CGSize(width: 80, height: 80), centerOffset: 35, contactCenter: .zero, contactRadius: 30,
            visualRadius: 75)
    }

    func makeVisual() -> any OrnamentVisual { TestBulbVisual() }
}

private final class TestBulbVisual: OrnamentVisual {
    private let shape = SKShapeNode(circleOfRadius: 33)
    var nodes: [SKNode] { [shape] }
    var position: CGPoint {
        get { shape.position }
        set { shape.position = newValue }
    }

    init() { shape.name = "test-bulb" }

    func configure(color: OrnamentColor, brightnessBoost: Double) { shape.fillColor = color.nsColor }
    func update(_ frame: OrnamentFrame) { shape.alpha = frame.bodyAlpha }
}

private struct TestStrandStyle: StrandStyle {
    let id = StrandStyleID(rawValue: "test.ribbon")
    let title: LocalizedStringResource = "Test strand"
    let outset: CGFloat = 28
    let contactRadius: CGFloat = 10

    func makeVisual() -> any StrandVisual { TestStrandVisual() }
}

private final class TestStrandVisual: StrandVisual {
    private let shape = SKShapeNode()

    init() { shape.name = "test-strand" }
    func attach(to parent: SKNode) { parent.addChild(shape) }

    func configure(_ appearance: StrandAppearance) {
        shape.strokeColor = appearance.color
        shape.lineWidth = 20 * appearance.scale
    }

    func update(_ path: StrandPath) { shape.path = path.cgPath }
}
