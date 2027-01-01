import Foundation

struct DockLayout {
    static let halfIDs = ["dev.gustaf.Ledge.DockFirst", "dev.gustaf.Ledge.DockSecond"]
    // Ledge 0.2 left a gap of spacers in the Dock.
    private static let oldGap = ["small-spacer-tile", "spacer-tile", "small-spacer-tile"]

    private(set) var apps: [[String: Any]]

    private var ids: [String] {
        apps.map { ($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String ?? "" }
    }

    var hasHalf: Bool { !Set(ids).isDisjoint(with: Self.halfIDs) }

    var start: Int? {
        let ids = ids
        return ids.indices.first { ids[$0...].starts(with: Self.halfIDs) }
    }

    var oldGapStart: Int? {
        let types = apps.map { $0["tile-type"] as? String ?? "" }
        return types.indices.first { types[$0...].starts(with: Self.oldGap) }
    }

    mutating func insert(_ halves: [[String: Any]]) {
        let gap = oldGapStart, place = gap ?? start ?? apps.count
        if let gap { apps.removeSubrange(gap..<gap + Self.oldGap.count) }
        removeHalves()
        apps.insert(contentsOf: halves, at: min(place, apps.count))
    }

    mutating func removeHalves() {
        let ids = ids
        apps = zip(apps, ids).filter { !Self.halfIDs.contains($1) }.map(\.0)
    }

    // The Dock moves one half at a time, so the other one follows the half that is no longer where both started.
    mutating func join(movedFrom start: Int?) {
        let ids = ids
        let indices = Self.halfIDs.compactMap(ids.firstIndex)
        guard indices.count == 2 else { return removeHalves() }
        let halves = indices.map { apps[$0] }
        let positions = [indices[0] - (indices[1] < indices[0] ? 1 : 0), indices[1] - (indices[0] < indices[1] ? 1 : 0)]
        removeHalves()
        apps.insert(contentsOf: halves, at: positions.first { $0 != start } ?? positions[0])
    }
}
