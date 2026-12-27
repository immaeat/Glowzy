import XCTest
@testable import Glowzy

@MainActor
final class DecorationLayoutTests: XCTestCase {
    private var screen: ScreenTarget {
        ScreenTarget(
            id: "display", name: "Display", frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 60, width: 1440, height: 812))
    }

    func testLayoutScalesToTheWindow() {
        let placement = Placement(surface: .window)
        let small = DecorationLayout.arrange(
            placement, in: CGRect(x: 0, y: 0, width: 400, height: 300), edge: .top, styles: .standard)
        let wide = DecorationLayout.arrange(
            placement, in: CGRect(x: 0, y: 0, width: 1800, height: 800), edge: .top, styles: .standard)
        XCTAssertEqual(wide.edge, .top)
        XCTAssertGreaterThan(wide.span, 0.98)
        XCTAssertEqual(wide.drop, 6)
        XCTAssertGreaterThan(wide.ornamentCount, small.ornamentCount)
        XCTAssertGreaterThan(DecorationLayout.sectionCount(in: screen.frame, arrangement: wide, styles: .standard), 3)
    }

    func testIntermediateCableFasteningsAndSagAtEverySection() {
        let rect = CGRect(x: -500, y: 100, width: 1600, height: 700)
        let placement = DecorationLayout.arrange(
            Placement(surface: .window), in: rect, edge: .top, styles: .standard)
        let path = DecorationLayout.restingPath(in: rect, arrangement: placement, styles: .standard)
        let count = path.sections
        for section in 0...count {
            let point = path.point(at: Double(section) / Double(count))
            XCTAssertEqual(point.y, rect.maxY - 3, accuracy: 0.001)
        }
        for section in 0..<count {
            let midpoint = path.point(at: (Double(section) + 0.5) / Double(count))
            XCTAssertEqual(midpoint.y, rect.maxY - 3 - placement.sag, accuracy: 0.001)
        }
    }

    func testVerticalDockCableIsStraightAtRest() {
        let rect = CGRect(x: 0, y: 50, width: 70, height: 800)
        for edge in [AttachmentEdge.left, .right] {
            let placement = DecorationLayout.arrange(
                Placement(surface: .dock), in: rect, edge: edge, styles: .standard)
            let expected = DecorationLayout.attachment(in: rect, edge: edge, fraction: 0).x
            for fraction in [0.0, 0.17, 0.5, 0.83, 1] {
                XCTAssertEqual(
                    DecorationLayout.restingPath(in: rect, arrangement: placement, styles: .standard).point(
                        at: fraction
                    )
                    .x, expected)
            }
        }
    }

    func testLowDockKeepsFullBulbSizeAndRoomForSwing() throws {
        for height: Double in [20, 28, 40, 60, 90] {
            for scale: Double in [0.5, 1, 2] {
                let rect = CGRect(x: 300, y: 10, width: 900, height: height)
                var placement = Placement(surface: .dock)
                placement.decoration.ornamentScale = scale
                placement.decoration.strandScale = scale
                let layout = DecorationLayout.arrange(placement, in: rect, edge: .top, styles: .standard)
                XCTAssertEqual(layout.decoration.ornamentScale, scale)
                let width = try XCTUnwrap(StyleRegistry.standard.ornament(for: .drop))
                    .metrics(brightnessBoost: 0).size.width
                let depth = layout.drop + width * 0.4 + width * 1.25 / 2 + min(8, layout.drop / 2)
                let diagonal = hypot(width / 2, depth) * scale
                let path = DecorationLayout.restingPath(in: rect, arrangement: layout, styles: .standard)
                for index in 0...100 {
                    let point = path.point(at: Double(index) / 100)
                    XCTAssertGreaterThanOrEqual(point.y - diagonal, rect.minY + 3 - 0.001)
                }
            }
        }
    }

    func testHorizontalDockCableIsStraightRegardlessOfSavedSag() {
        var placement = Placement(surface: .dock)
        let rect = CGRect(x: 0, y: 0, width: 900, height: 90)
        placement.decoration.sagAmount = 2
        let automatic = DecorationLayout.arrange(placement, in: rect, edge: .top, styles: .standard)
        XCTAssertEqual(automatic.sag, 0)
    }

    func testSagControlAndStraightCablePreserveAutomaticFastenings() {
        let rect = screen.visibleFrame
        var placement = Placement(surface: .window)
        let standard = DecorationLayout.arrange(placement, in: rect, edge: .top, styles: .standard)
        placement.decoration.sagAmount = 0.5
        let shallow = DecorationLayout.arrange(placement, in: rect, edge: .top, styles: .standard)
        XCTAssertEqual(shallow.sag, standard.sag / 2)
        placement.decoration.strandShape = .straight
        let straight = DecorationLayout.arrange(placement, in: rect, edge: .top, styles: .standard)
        for fraction in [0.0, 0.17, 0.5, 0.83, 1] {
            XCTAssertEqual(
                DecorationLayout.restingPath(in: rect, arrangement: straight, styles: .standard).point(at: fraction).y,
                rect.maxY - 3, accuracy: 0.001)
        }
        XCTAssertEqual(straight.ornamentCount, standard.ornamentCount)
    }

    func testBulbSpacingControlsDensityIndependentlyOfScaleOnEveryEdge() {
        let rect = CGRect(x: 100, y: 100, width: 800, height: 600)
        for edge in AttachmentEdge.allCases {
            var style = Placement(surface: .window)
            style.decoration.ornamentSpacing = 24
            let dense = DecorationLayout.arrange(style, in: rect, edge: edge, styles: .standard)
            style.decoration.ornamentSpacing = 72
            let sparse = DecorationLayout.arrange(style, in: rect, edge: edge, styles: .standard)
            XCTAssertGreaterThan(dense.ornamentCount, sparse.ornamentCount)
            for placement in [dense, sparse] {
                let length = edge == .top || edge == .bottom ? rect.width : rect.height
                let actualSpacing = length * placement.span / Double(placement.ornamentCount - 1)
                XCTAssertEqual(actualSpacing, placement.decoration.ornamentSpacing, accuracy: 5)
            }
            style.decoration.ornamentScale = 2
            style.decoration.strandScale = 2
            let larger = DecorationLayout.arrange(style, in: rect, edge: edge, styles: .standard)
            XCTAssertEqual(larger.ornamentCount, sparse.ornamentCount)
        }
    }

    func testBulbSpacingIsBounded() {
        for (value, expected) in [(0.0, 16.0), (1000, 96), (.infinity, 32), (.nan, 32)] {
            var placement = Placement(surface: .dock)
            placement.decoration.ornamentSpacing = value
            XCTAssertEqual(placement.sanitized().decoration.ornamentSpacing, expected)
            let layout = DecorationLayout.arrange(placement, in: screen.frame, edge: .top, styles: .standard)
            XCTAssertTrue((2...160).contains(layout.ornamentCount))
        }
    }

    func testRenderBoundsIncludeLargePendantAndAvoidFullWindowSurface() {
        let frame = screen.visibleFrame
        let compact = DecorationLayout.arrange(
            Placement(surface: .window), in: frame, edge: .top, styles: .standard)
        XCTAssertLessThan(
            DecorationLayout.renderBounds(in: frame, arrangement: compact, styles: .standard).height, frame.height / 2)
        var large = compact
        large.decoration.ornamentScale = 2
        large.decoration.strandScale = 2
        large.edge = .bottom
        large.drop = 100
        let bounds = DecorationLayout.renderBounds(in: frame, arrangement: large, styles: .standard)
        XCTAssertLessThan(bounds.minY, frame.minY - 200)
    }

    func testAttachmentFollowsTheEdgeAsTheSurfaceResizes() {
        for edge in AttachmentEdge.allCases {
            let rect = CGRect(x: -700, y: 150, width: 1400, height: 800)
            let point = DecorationLayout.attachment(in: rect, edge: edge, fraction: 0.37)
            let distance = edge.isHorizontal ? (point.x - rect.minX) / 1400 : (rect.maxY - point.y) / 800
            XCTAssertEqual(distance, 0.37, accuracy: 0.001)
        }
        let resized = CGRect(x: 0, y: 0, width: 2000, height: 400)
        XCTAssertEqual(DecorationLayout.attachment(in: resized, edge: .top, fraction: 0.5).x, 1000)
    }
}
