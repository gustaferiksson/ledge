import AppKit

// Ledge 0.2 left a gap of spacers in the Dock, and 0.3 two icons that no longer exist.
@MainActor
enum OldDockZone {
    private static let gap = ["small-spacer-tile", "spacer-tile", "small-spacer-tile"]

    static func removeFromDock() {
        let isDone = UserDefaults.standard.bool(forKey: "hasLeftDock")
        UserDefaults.standard.set(true, forKey: "hasLeftDock")
        guard !isDone, UserDefaults.standard.bool(forKey: "hasLaunched") else { return }
        try? FileManager.default.removeItem(at: .applicationSupportDirectory.appending(path: "Ledge/Dock.png"))
        let dock = UserDefaults(suiteName: "com.apple.dock")
        guard let apps = dock?.array(forKey: "persistent-apps") as? [[String: Any]] else { return }
        let kept = removed(from: apps)
        guard kept.count != apps.count else { return }
        dock?.set(kept, forKey: "persistent-apps")
        dock?.synchronize()
        // The Dock reads its icons only when it starts. Asked to quit, it can write its old ones back first.
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return }
        kill(running.processIdentifier, SIGKILL)
    }

    static func removed(from apps: [[String: Any]]) -> [[String: Any]] {
        var kept = apps.filter { app in
            let id = (app["tile-data"] as? [String: Any])?["bundle-identifier"] as? String
            return id?.hasPrefix("dev.gustaf.Ledge.Dock") != true
        }
        let types = kept.map { $0["tile-type"] as? String ?? "" }
        if let start = types.indices.first(where: { types[$0...].starts(with: gap) }) {
            kept.removeSubrange(start..<start + gap.count)
        }
        return kept
    }
}
