import AppKit

final class DockHalf: NSObject, NSApplicationDelegate {
    private let ledge = Bundle.main.bundleURL.appending(path: "../../../..").standardizedFileURL

    func applicationDidFinishLaunching(_ notification: Notification) {
        if NSRunningApplication.runningApplications(withBundleIdentifier: "dev.gustaf.Ledge").isEmpty { openLedge() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.open(urls, withApplicationAt: ledge, configuration: configuration)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openLedge()
        return false
    }

    private func openLedge() {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = ["-openShelf", "YES"]
        NSWorkspace.shared.openApplication(at: ledge, configuration: configuration)
    }
}

let delegate = DockHalf()
NSApplication.shared.delegate = delegate
NSApp.run()
