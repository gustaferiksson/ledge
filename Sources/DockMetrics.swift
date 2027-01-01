import CoreGraphics

// The Dock reports only its length. The constants are measured on macOS 27 at tile sizes 24 to 80.
struct DockMetrics: Equatable {
    let spacing: CGFloat
    let padding: CGFloat
    let depth: CGFloat

    init(length: CGFloat, tileSize: CGFloat, knownTiles: CGFloat, separators: Int) {
        let estimate = tileSize + (tileSize < 48 ? 1.5 : 3.5)
        let padding = estimate * 0.05 + ((32..<48).contains(tileSize) ? 1 : 4.5)
        let spacing = (0...40)
            .map { (length - padding * 2) / (knownTiles + CGFloat($0) + CGFloat(separators) * 0.45) }
            .first { $0 < estimate + 0.75 } ?? estimate
        self.spacing = spacing
        self.padding = padding
        depth = spacing + (spacing < 50 ? 12 : 16)
    }
}
