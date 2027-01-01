import XCTest

final class DockMetricsTests: XCTestCase {
    // Read from a Dock with 7 tiles and 2 separators.
    private let measured: [(tileSize: CGFloat, length: CGFloat, spacing: CGFloat)] = [
        (24, 218, 26), (28, 249, 30), (30, 264, 32), (32, 274, 34), (34, 282, 35), (36, 306, 38), (36.34, 306, 38), (38, 314, 39), (40, 338, 42),
        (42, 346, 43), (44, 370, 46), (46, 378, 47), (47, 386, 48), (48, 426, 52), (49, 434, 53), (50, 442, 54), (52, 450, 55), (54, 466, 57),
        (56, 490, 60), (60, 514, 63), (64, 554, 68), (68, 576, 71), (72, 616, 76), (80, 680, 84),
    ]

    func testSpacingMatchesTheDockAlsoWithTilesLedgeDoesNotKnowAbout() {
        for dock in measured {
            for knownTiles: CGFloat in [5, 7] {
                let metrics = DockMetrics(length: dock.length, tileSize: dock.tileSize, knownTiles: knownTiles, separators: 2)
                XCTAssertEqual(metrics.spacing, dock.spacing, accuracy: 0.35, "tile size \(dock.tileSize), \(knownTiles) known tiles")
            }
        }
    }

    func testSpacingInALongDockWithSmallIcons() {
        let metrics = DockMetrics(length: 1124, tileSize: 32, knownTiles: 32, separators: 2)
        XCTAssertEqual(metrics.spacing, 34, accuracy: 0.35)
    }

    func testSpacingInASqueezedDock() {
        let metrics = DockMetrics(length: 2462, tileSize: 64, knownTiles: 38, separators: 2)
        XCTAssertEqual(metrics.spacing, 62.89, accuracy: 0.1)
    }
}
