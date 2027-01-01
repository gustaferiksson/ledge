import AppKit

// The Dock only has square tiles, and strips anything that would mark a spacer as Ledge's when it saves. Its tile types
// survive, so the gap is a combination nobody makes by accident.
@MainActor
enum DockGap {
    static let length: CGFloat = 2
    private static let types = ["small-spacer-tile", "spacer-tile", "small-spacer-tile"]
    private static let key = "persistent-apps"
    private static let dock = UserDefaults(suiteName: "com.apple.dock")

    static var index: Int? {
        let all = tiles.map(type(of:))
        return all.indices.first { all[$0...].starts(with: types) }
    }

    static var tilesBefore: CGFloat? { index.map { tilesBefore($0, in: tiles) } }

    static func add() {
        guard index == nil, dock?.array(forKey: key) != nil else { return }
        save(tiles + gap)
    }

    static func remove() {
        guard index != nil else { return }
        save(tilesWithoutGap)
    }

    static func move(to start: CGFloat) {
        let others = tilesWithoutGap
        let starts = (0...others.count).map { tilesBefore($0, in: others) }
        guard let target = starts.indices.min(by: { abs(starts[$0] - start) < abs(starts[$1] - start) }), index != nil, target != index else { return }
        save(others[..<target] + gap + others[target...])
    }

    static func metrics(length: CGFloat) -> DockMetrics {
        let pinned = Set(tiles.compactMap { (($0 as? [String: Any])?["tile-data"] as? [String: Any])?["bundle-identifier"] as? String } + ["com.apple.finder"])
        let unpinned = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !pinned.contains($0.bundleIdentifier ?? "") }.count
        let hasRecents = dock?.object(forKey: "show-recents") as? Bool ?? true && (unpinned > 0 || dock?.array(forKey: "recent-apps")?.isEmpty == false)
        let trashAndOthers = 1 + (dock?.array(forKey: "persistent-others")?.count ?? 0)
        return DockMetrics(
            length: length,
            tileSize: dock?.object(forKey: "tilesize") as? CGFloat ?? 64,
            knownTiles: tilesBefore(tiles.count, in: tiles) + CGFloat(unpinned + trashAndOthers),
            separators: hasRecents ? 2 : 1
        )
    }

    private static var tiles: [Any] { dock?.array(forKey: key) ?? [] }

    private static var gap: [Any] { types.map { ["tile-type": $0, "tile-data": [String: Any]()] as [String: Any] } }

    private static var tilesWithoutGap: [Any] {
        var tiles = tiles
        if let index { tiles.removeSubrange(index..<index + types.count) }
        return tiles
    }

    private static func type(of tile: Any) -> String? {
        (tile as? [String: Any])?["tile-type"] as? String
    }

    // Finder always comes first and isn't in the list.
    private static func tilesBefore(_ index: Int, in tiles: [Any]) -> CGFloat {
        tiles[..<index].reduce(1) { $0 + (type(of: $1) == "small-spacer-tile" ? 0.5 : 1) }
    }

    private static func save(_ tiles: [Any]) {
        dock?.set(tiles, forKey: key)
        dock?.synchronize()
        // The Dock reads its tiles only when it starts, and launchd starts it again.
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return }
        kill(running.processIdentifier, SIGTERM)
    }
}
