import AppKit

// The Dock drops labels and custom keys from spacers when it saves, so only this sequence of types identifies the gap.
@MainActor
enum DockGap {
    static let length: CGFloat = 2
    private static let types = ["small-spacer-tile", "spacer-tile", "small-spacer-tile"]
    private static let spacers: [[String: Any]] = types.map { ["tile-type": $0, "tile-data": [String: Any]()] }
    private static let dock = UserDefaults(suiteName: "com.apple.dock")

    private static var tiles: [[String: Any]]? { dock?.array(forKey: "persistent-apps") as? [[String: Any]] }

    static var tilesBefore: CGFloat? {
        guard let tiles, let gap = gap(in: tiles) else { return nil }
        return length(of: tiles[..<gap.lowerBound])
    }

    static func add() {
        guard let tiles, gap(in: tiles) == nil else { return }
        save(tiles + spacers)
    }

    static func remove() {
        guard var tiles, let gap = gap(in: tiles) else { return }
        tiles.removeSubrange(gap)
        save(tiles)
    }

    static func move(to start: CGFloat) {
        guard var tiles, let gap = gap(in: tiles) else { return }
        tiles.removeSubrange(gap)
        let starts = (0...tiles.count).map { length(of: tiles[..<$0]) }
        guard let target = starts.indices.min(by: { abs(starts[$0] - start) < abs(starts[$1] - start) }), target != gap.lowerBound else { return }
        tiles.insert(contentsOf: spacers, at: target)
        save(tiles)
    }

    static func metrics(length dockLength: CGFloat) -> DockMetrics {
        let tiles = tiles ?? []
        let showsRecents = dock?.object(forKey: "show-recents") as? Bool ?? true
        let recents = showsRecents ? dock?.array(forKey: "recent-apps") as? [[String: Any]] ?? [] : []
        let running = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.bundleIdentifier)
        let unpinned = Set(running + bundleIDs(of: recents)).subtracting(bundleIDs(of: tiles) + ["com.apple.finder"]).count
        let trashAndOthers = 1 + (dock?.array(forKey: "persistent-others")?.count ?? 0)
        return DockMetrics(
            length: dockLength,
            tileSize: dock?.object(forKey: "tilesize") as? CGFloat ?? 64,
            knownTiles: length(of: tiles[...]) + CGFloat(unpinned + trashAndOthers),
            separators: showsRecents && unpinned > 0 ? 2 : 1
        )
    }

    private static func gap(in tiles: [[String: Any]]) -> Range<Int>? {
        let all = tiles.map { $0["tile-type"] as? String }
        return all.indices.first { all[$0...].starts(with: types) }.map { $0..<$0 + types.count }
    }

    // Finder always comes first and isn't in the list.
    private static func length(of tiles: ArraySlice<[String: Any]>) -> CGFloat {
        tiles.reduce(1) { $0 + ($1["tile-type"] as? String == "small-spacer-tile" ? 0.5 : 1) }
    }

    private static func bundleIDs(of tiles: [[String: Any]]) -> [String] {
        tiles.compactMap { ($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String }
    }

    private static func save(_ tiles: [[String: Any]]) {
        dock?.set(tiles, forKey: "persistent-apps")
        dock?.synchronize()
        // The Dock reads its tiles only when it starts, and launchd starts it again.
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return }
        kill(running.processIdentifier, SIGTERM)
    }
}
