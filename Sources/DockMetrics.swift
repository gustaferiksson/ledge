import CoreGraphics

// The Dock only reports its length, and its tile spacing doesn't follow the tile size evenly. Dividing the length by a
// whole number of tiles gives the exact spacing. The constants are measured on macOS 27 at tile sizes 24 to 80.
struct DockMetrics: Equatable {
    private static let separator: CGFloat = 0.45

    let spacing: CGFloat
    let padding: CGFloat
    let depth: CGFloat

    init(length: CGFloat, tileSize: CGFloat, knownTiles: CGFloat, separators: Int) {
        let estimate = tileSize + (tileSize < 48 ? 1.5 : 3.5)
        let padding = estimate * 0.05 + ((32..<48).contains(tileSize) ? 1 : 4.5)
        let spacing = (0...40)
            .map { (length - padding * 2) / (knownTiles + CGFloat($0) + CGFloat(separators) * Self.separator) }
            .min { abs($0 - estimate) < abs($1 - estimate) } ?? estimate
        self.spacing = spacing
        self.padding = padding
        depth = spacing + (spacing < 50 ? 12 : 16)
    }

    func start(after tiles: CGFloat) -> CGFloat {
        padding + spacing * tiles
    }

    func tiles(before start: CGFloat) -> CGFloat {
        (start - padding) / spacing
    }
}
