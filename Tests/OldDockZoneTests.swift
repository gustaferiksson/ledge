import XCTest

@MainActor
final class OldDockZoneTests: XCTestCase {
    func testOnlyLedgesOwnTilesAreRemoved() {
        func app(_ id: String) -> [String: Any] { ["tile-type": "file-tile", "tile-data": ["bundle-identifier": id]] }
        let small = ["tile-type": "small-spacer-tile"], full = ["tile-type": "spacer-tile"]
        let apps = [app("a"), full, app("dev.gustaf.Ledge.DockFirst"), app("dev.gustaf.Ledge.DockSecond"), app("b"), small, full, small, app("c"), small]

        let kept = OldDockZone.removed(from: apps)

        XCTAssertEqual(kept as NSArray, [app("a"), full, app("b"), app("c"), small] as NSArray)
    }
}
