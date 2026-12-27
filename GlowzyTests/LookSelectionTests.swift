import XCTest
@testable import Glowzy

/// The choices that replace groups of single settings: motion presets, one look for all surfaces and the first setup.
@MainActor
final class LookSelectionTests: XCTestCase {
    private func makeStore() -> GlowzyStore {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return GlowzyStore(storage: SettingsStorage(url: directory.appending(path: "settings.json")))
    }

    private func theme(_ id: ThemeID) throws -> DecorationTheme {
        try XCTUnwrap(StyleRegistry.standard.themes.first { $0.id == id })
    }

    func testMotionPresetsMatchAfterApplyingAndStayInRange() {
        XCTAssertEqual(MotionPreset.matching(Decoration()), .natural)
        for preset in MotionPreset.allCases {
            var decoration = Decoration()
            preset.apply(to: &decoration)
            XCTAssertEqual(MotionPreset.matching(decoration), preset)
            XCTAssertEqual(decoration.sanitized(), decoration)
        }
        var custom = Decoration()
        custom.reaction = 0.1
        XCTAssertNil(MotionPreset.matching(custom))
    }

    func testApplyEverywhereKeepsSwitchesAndUndoesInOneStep() {
        let store = makeStore()
        var menuBar = store.placement(for: .menuBar)
        menuBar.isEnabled = true
        store.setPlacement(menuBar)
        let before = store.settings

        var decoration = Decoration()
        decoration.ornamentStyle = .star
        store.applyEverywhere(decoration)
        XCTAssertTrue(store.placement(for: .menuBar).isEnabled)
        XCTAssertFalse(store.placement(for: .dock).isEnabled)
        XCTAssertEqual(store.placement(for: .dock).decoration.ornamentStyle, .star)
        store.undo()
        XCTAssertEqual(store.settings, before)
    }

    func testApplyEverywhereCopiesTheLookAndCustomColors() {
        let store = makeStore()
        var decoration = Decoration()
        decoration.palette = .custom
        decoration.customColors = [0x123456, 0xABCDEF, 0x987654].map { OrnamentColor(hex: $0) }
        decoration.ornamentStyle = .star
        store.applyEverywhere(decoration)
        for surface in [SurfaceID.menuBar, .dock, .window] {
            XCTAssertEqual(store.placement(for: surface).decoration, decoration)
        }
    }

    func testFirstSetupEnablesOnlyTheChosenSurfaces() throws {
        let store = makeStore()
        XCTAssertFalse(store.isDecorating)
        store.setUp(theme: try theme(.newYearTinsel), surfaces: [.menuBar])
        XCTAssertTrue(store.isDecorating)
        XCTAssertEqual(store.settings.placements.filter(\.isEnabled).map(\.surface), [.menuBar])
        for surface in [SurfaceID.menuBar, .dock, .window] {
            let decoration = store.placement(for: surface).decoration
            XCTAssertEqual(StyleRegistry.standard.theme(matching: decoration)?.id, .newYearTinsel)
        }
    }

    func testThumbnailsShowTheDecorationAndAreReused() throws {
        let renderer = ThumbnailRenderer(styles: .standard)
        let size = CGSize(width: 132, height: 66)
        let image = try XCTUnwrap(renderer.image(of: Decoration(), size: size))
        XCTAssertEqual(image.width, 264)
        let data = try XCTUnwrap(image.dataProvider?.data) as Data
        // The strand hangs from the top edge, so the upper half has more of the picture than the lower one.
        let half = data.count / 2
        XCTAssertGreaterThan(
            data.prefix(half).count { $0 > 0 }, data.suffix(half).count { $0 > 0 })
        XCTAssertTrue(renderer.image(of: Decoration(), size: size) === image)
    }
}
