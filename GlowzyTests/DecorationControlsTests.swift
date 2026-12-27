import XCTest
@testable import Glowzy

@MainActor
final class DecorationControlsTests: XCTestCase {
    private let dock = DockSurfaceProvider.behavior

    func testBulbsOfferEveryControlOnAFreeEdge() {
        let controls = controls(ornament: .drop)
        XCTAssertTrue(controls.palette && controls.lightEffect && controls.brightness && controls.speed)
        XCTAssertTrue(controls.sag && controls.strandShape && controls.ornamentSpacing)
        XCTAssertTrue(controls.pointerResponse && controls.suspensionStiffness && controls.strandStiffness)
    }

    func testOrnamentWithoutLightHidesLightAndBrightness() {
        let free = controls(ornament: PennantStyle().id)
        XCTAssertTrue(free.palette && free.ornamentSpacing && free.pointerResponse)
        XCTAssertFalse(free.lightEffect || free.brightness)
        XCTAssertTrue(free.speed, "The pennant still sways on a free strand")
        XCTAssertFalse(controls(ornament: PennantStyle().id, behavior: dock).speed)
    }

    func testPlainWireOffersOnlyWhatItUses() {
        let controls = controls(ornament: .off)
        XCTAssertTrue(controls.strandColor && controls.pointerResponse && controls.strandStiffness)
        XCTAssertFalse(controls.palette || controls.lightEffect || controls.brightness || controls.speed)
        XCTAssertFalse(controls.ornamentSpacing || controls.suspensionStiffness)
    }

    func testDockHidesSagAndStiffness() {
        let controls = controls(ornament: .drop, behavior: dock)
        XCTAssertFalse(controls.strandShape || controls.sag)
        XCTAssertFalse(controls.suspensionStiffness || controls.strandStiffness)
        XCTAssertTrue(controls.pointerResponse && controls.speed)
    }

    func testAlternatingStyleUsesWhateverItsVariantsUse() {
        func mix(_ styles: any OrnamentStyle...) -> AlternatingOrnamentStyle {
            AlternatingOrnamentStyle(id: OrnamentStyleID(rawValue: "test.mix"), title: "Mix", styles: styles)
        }
        XCTAssertFalse(mix(PennantStyle(), PennantStyle()).usesLight)
        XCTAssertFalse(mix(PennantStyle()).isAnimated)
        let mixed = mix(PennantStyle(), HeartOrnamentStyle())
        XCTAssertTrue(mixed.usesLight && mixed.usesPalette && mixed.isAnimated)
    }

    private func controls(
        ornament: OrnamentStyleID, behavior: SurfaceBehavior = SurfaceBehavior()
    ) -> DecorationControls {
        var decoration = Decoration()
        decoration.ornamentStyle = ornament
        return DecorationControls(decoration: decoration, behavior: behavior, styles: .withPennant)
    }
}
