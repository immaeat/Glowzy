import XCTest
@testable import Glowzy

@MainActor
final class ScreenGeometryTests: XCTestCase {
    func testCoordinateConversionAcrossDisplays() {
        let abovePrimary = CGRect(x: -1440, y: -900, width: 1440, height: 900)
        XCTAssertEqual(
            ScreenGeometry.appKitRect(fromQuartz: abovePrimary, primaryScreenHeight: 1080),
            CGRect(x: -1440, y: 1080, width: 1440, height: 900))
        let belowPrimary = CGRect(x: 200, y: 1080, width: 1200, height: 800)
        XCTAssertEqual(ScreenGeometry.appKitRect(fromQuartz: belowPrimary, primaryScreenHeight: 1080).minY, -800)
    }

    func testPartialOcclusionPreservesVisibleAreaWithoutOverlap() {
        let frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        let blocker = CGRect(x: 25, y: 20, width: 50, height: 60)
        let regions = ScreenGeometry.visibleRegions(in: frame, occludedBy: [blocker])
        XCTAssertEqual(regions.reduce(0) { $0 + $1.width * $1.height }, 7000)
        for region in regions {
            let intersection = region.intersection(blocker)
            XCTAssertTrue(intersection.isEmpty || intersection.isNull)
        }
        for (index, region) in regions.enumerated() {
            for other in regions.dropFirst(index + 1) {
                let intersection = region.intersection(other)
                XCTAssertTrue(intersection.isEmpty || intersection.isNull)
            }
        }
    }

    func testCompleteAndDisjointOcclusion() {
        let frame = CGRect(x: 10, y: 20, width: 100, height: 80)
        XCTAssertTrue(ScreenGeometry.visibleRegions(in: frame, occludedBy: [frame]).isEmpty)
        XCTAssertEqual(
            ScreenGeometry.visibleRegions(
                in: frame,
                occludedBy: [CGRect(x: -100, y: -100, width: 5, height: 5)]), [frame])
    }

    func testOverlappingOccludersDoNotDoubleSubtract() {
        let regions = ScreenGeometry.visibleRegions(
            in: CGRect(x: 0, y: 0, width: 100, height: 100),
            occludedBy: [CGRect(x: 0, y: 0, width: 60, height: 100), CGRect(x: 40, y: 0, width: 40, height: 100)])
        XCTAssertEqual(regions.reduce(0) { $0 + $1.width * $1.height }, 2000)
    }
}
