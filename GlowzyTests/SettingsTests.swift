import XCTest
@testable import Glowzy

@MainActor
final class SettingsTests: XCTestCase {
    func testPartialDecorationDecodesWithDefaultsAndIgnoresUnknownKeys() throws {
        for (kind, palette) in [("bauble", "golden"), ("lantern", "classic"), ("garland", "winter")] {
            let json = """
                {"kind":"\(kind)","palette":"\(palette)","pattern":"steady","count":12,
                 "scale":1.4,"brightness":0.7,"speed":0.5,"reaction":0.3,
                 "baubleShape":"diamond","baubleFinish":"velvet"}
                """
            let decoration = try JSONDecoder().decode(Decoration.self, from: Data(json.utf8))
            XCTAssertEqual(decoration.palette.rawValue, palette)
            XCTAssertEqual(decoration.ornamentScale, 1.4)
            XCTAssertEqual(decoration.strandScale, 1.4, "One size used to cover the strand too")
            XCTAssertEqual(decoration.ornamentSpacing, 32)
            XCTAssertEqual(decoration.ornamentStyle, .drop)
            XCTAssertEqual(decoration.strandShape, .scalloped)
            XCTAssertEqual(decoration.sagAmount, 1)
            XCTAssertEqual(decoration.customColors.count, 3)
            XCTAssertEqual(decoration.wireColor, OrnamentColor(hex: 0x000000))
            XCTAssertEqual(decoration.suspensionStiffness, 1)
            XCTAssertEqual(decoration.cableStiffness, 1)
        }
    }

    func testCustomPaletteShapesAndSagSurviveStorageAndUndo() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storage = SettingsStorage(url: directory.appending(path: "settings.json"))
        var placement = Placement(surface: .dock)
        placement.decoration.palette = .custom
        placement.decoration.customColors = [0x123456, 0xABCDEF, 0x987654].map { OrnamentColor(hex: $0) }
        placement.decoration.wireColor = OrnamentColor(hex: 0x123456)
        placement.decoration.ornamentSpacing = 48
        placement.decoration.ornamentStyle = .star
        placement.decoration.strandShape = .straight
        placement.decoration.reaction = 1
        placement.decoration.sagAmount = 0.4
        placement.decoration.suspensionStiffness = 0.5
        placement.decoration.cableStiffness = 1.8
        try storage.save(
            GlowzySettings(placements: [placement], customPaletteColors: placement.decoration.customColors))
        XCTAssertEqual(try storage.load().placements, [placement])
        let store = GlowzyStore(storage: storage)
        var changed = placement
        changed.decoration.customColors[0] = OrnamentColor(hex: 0xFFFFFF)
        changed.decoration.wireColor = OrnamentColor(hex: 0xFFFFFF)
        changed.decoration.ornamentStyle = .round
        changed.decoration.ornamentSpacing = 20
        changed.decoration.reaction = 0
        changed.decoration.suspensionStiffness = 2
        changed.decoration.cableStiffness = 0.25
        store.setPlacement(changed)
        store.undo()
        XCTAssertEqual(store.settings.placements, [placement])

        let oldSelection = Data(#"{"bulbShape":"paperLantern"}"#.utf8)
        let decoded = try JSONDecoder().decode(Decoration.self, from: oldSelection)
        XCTAssertEqual(decoded.ornamentStyle.rawValue, "paperLantern")
        XCTAssertEqual(StyleRegistry.standard.ornament(for: decoded.ornamentStyle)?.id, .drop)
    }

    func testCustomPaletteSanitizationAndAlternatingColors() {
        var placement = Placement(surface: .menuBar)
        placement.decoration.customColors = [OrnamentColor(red: 2, green: -1, blue: .nan)]
        placement.decoration.sagAmount = .infinity
        placement.decoration.wireColor = OrnamentColor(red: -1, green: 2, blue: .nan)
        let decoration = placement.sanitized().decoration
        XCTAssertEqual(decoration.customColors.count, 3)
        XCTAssertEqual(decoration.customColors[0], OrnamentColor(red: 1, green: 0, blue: 1))
        XCTAssertEqual(decoration.sagAmount, 1)
        XCTAssertEqual(decoration.wireColor, OrnamentColor(red: 0, green: 1, blue: 1))
        XCTAssertEqual(StyleRegistry.standard.colors(for: placement.decoration).count, 4)
    }

    func testSharedCustomPaletteIsAvailableOnEverySurfaceAndSurvivesStorageAndUndo() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storage = SettingsStorage(url: directory.appending(path: "settings.json"))
        let store = GlowzyStore(storage: storage)
        var dock = store.placement(for: .dock)
        dock.decoration.palette = .custom
        dock.decoration.customColors = [0x123456, 0xABCDEF, 0x987654].map { OrnamentColor(hex: $0) }
        store.setPlacement(dock)
        let originalColors = dock.decoration.customColors
        for kind in [SurfaceID.window, .menuBar] {
            var placement = store.placement(for: kind)
            XCTAssertEqual(placement.decoration.customColors, originalColors)
            placement.decoration.palette = kind == .menuBar ? .winter : .custom
            store.setPlacement(placement)
        }
        var window = store.placement(for: .window)
        window.decoration.customColors[0] = OrnamentColor(hex: 0xFF0000)
        store.setPlacement(window)
        let updatedColors = window.decoration.customColors
        XCTAssertEqual(store.settings.customPaletteColors, updatedColors)
        XCTAssertTrue(store.settings.placements.allSatisfy { $0.decoration.customColors == updatedColors })
        XCTAssertEqual(store.placement(for: .menuBar).decoration.palette, .winter)
        store.undo()
        XCTAssertEqual(store.settings.customPaletteColors, originalColors)
        XCTAssertTrue(store.settings.placements.allSatisfy { $0.decoration.customColors == originalColors })
        store.redo()
        dock = store.placement(for: .dock)
        dock.decoration.palette = .golden
        store.setPlacement(dock)
        dock = store.placement(for: .dock)
        dock.decoration.palette = .custom
        store.setPlacement(dock)
        XCTAssertEqual(
            StyleRegistry.standard.colors(for: store.placement(for: .dock).decoration), updatedColors)
        try storage.save(store.settings)
        let restored = GlowzyStore(storage: storage)
        XCTAssertEqual(restored.settings, store.settings)
        var emptied = restored.settings
        emptied.placements = []
        try storage.save(emptied)
        let empty = GlowzyStore(storage: storage)
        XCTAssertEqual(empty.placement(for: .dock).decoration.customColors, updatedColors)
    }

    func testSharedPaletteIsSanitizedAndOverridesPlacements() {
        var placement = Placement(surface: .dock)
        placement.decoration.customColors = [OrnamentColor(hex: 0x00FF00)]
        let settings = GlowzySettings(
            placements: [placement], customPaletteColors: [OrnamentColor(red: 2, green: -1, blue: .nan)])
        XCTAssertEqual(settings.customPaletteColors.count, 3)
        XCTAssertEqual(settings.customPaletteColors[0], OrnamentColor(red: 1, green: 0, blue: 1))
        XCTAssertEqual(settings.placements[0].decoration.customColors, settings.customPaletteColors)
    }

    func testStiffnessSettingsAreBounded() {
        for (value, expected) in [(0.0, 0.25), (1000, 2), (.infinity, 1), (.nan, 1)] {
            var placement = Placement(surface: .window)
            placement.decoration.suspensionStiffness = value
            placement.decoration.cableStiffness = value
            let decoration = placement.sanitized().decoration
            XCTAssertEqual(decoration.suspensionStiffness, expected)
            XCTAssertEqual(decoration.cableStiffness, expected)
        }
    }

    func testStrandAndOrnamentSizesAreStoredSeparately() throws {
        var decoration = Decoration()
        decoration.ornamentScale = 0.7
        decoration.strandScale = 1.6
        let data = try JSONEncoder().encode(decoration)
        XCTAssertEqual(try JSONDecoder().decode(Decoration.self, from: data), decoration)
    }

    func testInvalidSettingsAreBounded() {
        var placement = Placement(surface: .menuBar)
        placement.decoration.ornamentScale = .infinity
        placement.decoration.strandScale = .infinity
        placement.decoration.brightness = 50
        placement.decoration.speed = -.infinity
        placement.decoration.reaction = .nan
        let result = placement.sanitized().decoration
        XCTAssertEqual(result.ornamentScale, Decoration().ornamentScale)
        XCTAssertEqual(result.strandScale, Decoration().strandScale)
        XCTAssertEqual(result.brightness, Decoration.brightnessRange.upperBound)
        XCTAssertEqual(result.speed, Decoration().speed)
        XCTAssertEqual(result.reaction, Decoration().reaction)
    }

    func testStorageKeepsOnePlacementPerSurface() throws {
        let storage = try temporaryStorage()
        XCTAssertEqual(try storage.load(), GlowzySettings())
        let window = Placement(surface: .window)
        var settings = GlowzySettings(placements: [window, window, Placement(surface: .window)])
        settings.isPaused = true
        try storage.save(settings)
        let restored = try storage.load()
        XCTAssertEqual(restored.placements, [window])
        XCTAssertTrue(restored.isPaused)
    }

    /// The layout of the file is a promise to users. Changing it needs a new settings version.
    func testStoredFormatIsStable() throws {
        let json = #"""
            {"version":1,"isHidden":false,"isPaused":true,"placements":[
              {"id":"10AA2F24-0607-42ED-8A85-B6E18CD6B36D","isEnabled":true,"anchor":{"kind":"dock"},
               "edge":"top","position":0.5,"span":1,"drop":16,"sag":21,
               "decoration":{"count":24,"bulbSpacing":48,"palette":"winter","pattern":"chase","bulbShape":"star","garlandShape":"straight"}}]}
            """#
        let storage = try temporaryStorage()
        try Data(json.utf8).write(to: storage.url)
        let settings = try storage.load()
        let placement = try XCTUnwrap(settings.placements.first)
        XCTAssertEqual(placement.surface, .dock)
        XCTAssertTrue(placement.isEnabled)
        XCTAssertEqual(placement.decoration.ornamentSpacing, 48)
        XCTAssertEqual(placement.decoration.palette, .winter)
        XCTAssertEqual(placement.decoration.lightEffect, .chase)
        XCTAssertEqual(placement.decoration.ornamentStyle, .star)
        XCTAssertEqual(placement.decoration.strandShape, .straight)

        try storage.save(settings)
        XCTAssertEqual(try storage.load(), settings)
        let saved = try XCTUnwrap(
            JSONSerialization.jsonObject(with: Data(contentsOf: storage.url)) as? [String: Any])
        let stored = try XCTUnwrap((saved["placements"] as? [[String: Any]])?.first)
        XCTAssertEqual(Set(stored.keys), ["id", "isEnabled", "anchor", "decoration"])
        let decoration = try XCTUnwrap(stored["decoration"] as? [String: Any])
        XCTAssertEqual(decoration["bulbSpacing"] as? Double, 48)
        XCTAssertEqual(decoration["bulbShape"] as? String, "star")
        XCTAssertEqual(decoration["garlandShape"] as? String, "straight")
        XCTAssertEqual(stored["anchor"] as? [String: String], ["kind": "dock"])
    }

    func testSurfaceFromAnotherBuildIsKept() throws {
        let storage = try temporaryStorage()
        let unknown = Placement(surface: SurfaceID(rawValue: "unknown"))
        try storage.save(GlowzySettings(placements: [unknown]))
        let store = GlowzyStore(storage: storage)
        store.setPlacement(Placement(surface: .dock))
        store.saveChanges()
        XCTAssertEqual(try storage.load().placements.map(\.surface), [unknown.surface, .dock])
    }

    func testUnreadableFileIsSetAsideBeforeTheFirstSave() throws {
        var future = GlowzySettings()
        future.version = 99
        for original in [try JSONEncoder().encode(future), Data("not JSON".utf8)] {
            let storage = try temporaryStorage()
            try original.write(to: storage.url)
            XCTAssertThrowsError(try storage.load())
            let store = GlowzyStore(storage: storage)
            XCTAssertNotNil(store.errorMessage)
            store.stop()
            XCTAssertEqual(try Data(contentsOf: storage.url), original, "Quitting without edits must not write")

            let placement = Placement(surface: .menuBar)
            store.setPlacement(placement)
            store.saveChanges()
            XCTAssertEqual(try storage.load().placements, [placement])
            store.setPlacement(Placement(surface: .dock))
            store.saveChanges()
            let directory = storage.url.deletingLastPathComponent()
            let backups = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent != storage.url.lastPathComponent }
            XCTAssertEqual(try backups.map { try Data(contentsOf: $0) }, [original])
        }
    }

    func testStopSavesPendingChanges() throws {
        let storage = try temporaryStorage()
        let store = GlowzyStore(storage: storage)
        store.stop()
        XCTAssertFalse(FileManager.default.fileExists(atPath: storage.url.path))
        store.togglePaused()
        store.stop()
        XCTAssertTrue(try storage.load().isPaused)
    }

    func testDecoratingRequiresAnEnabledVisiblePlacement() throws {
        let store = GlowzyStore(storage: try temporaryStorage())
        XCTAssertFalse(store.isDecorating)
        var placement = store.placement(for: .menuBar)
        XCTAssertFalse(placement.isEnabled)
        placement.isEnabled = true
        store.setPlacement(placement)
        XCTAssertTrue(store.isDecorating)
        XCTAssertEqual(store.targets.enabledSurfaces, [.menuBar])
        store.toggleHidden()
        XCTAssertFalse(store.isDecorating)
        XCTAssertFalse(store.targets.isDecorating)
    }

    func testUndoRedoRestoresChangesAndClearsRedoAfterNewEdit() {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = GlowzyStore(storage: SettingsStorage(url: url))
        let placement = Placement(surface: .menuBar)
        store.setPlacement(placement)
        store.undo()
        XCTAssertTrue(store.settings.placements.isEmpty)
        XCTAssertTrue(store.canRedo)
        store.redo()
        XCTAssertEqual(store.settings.placements, [placement])
        store.undo()
        store.setPlacement(Placement(surface: .menuBar))
        XCTAssertFalse(store.canRedo)
    }

    func testDragIsOneUndoOperation() throws {
        let store = GlowzyStore(storage: try temporaryStorage())
        var placement = store.placement(for: .menuBar)
        // The first edit of a surface also creates its placement, and it is still one step.
        store.beginGesture()
        for scale in [1.2, 1.4] {
            placement.decoration.ornamentScale = scale
            store.setPlacement(placement)
        }
        store.endGesture()
        store.beginGesture()
        for scale in [1.6, 1.8] {
            placement.decoration.ornamentScale = scale
            store.setPlacement(placement)
        }
        store.endGesture()
        store.undo()
        XCTAssertEqual(store.settings.placements.first?.decoration.ornamentScale, 1.4)
        store.undo()
        XCTAssertTrue(store.settings.placements.isEmpty)
        XCTAssertFalse(store.canUndo)
    }

    private func temporaryStorage() throws -> SettingsStorage {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return SettingsStorage(url: directory.appending(path: "settings.json"))
    }
}
