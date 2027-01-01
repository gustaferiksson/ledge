import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let updater = AppUpdater()
    private let shelf = Shelf()
    private lazy var ledges = LedgeController(shelf: shelf)
    private lazy var dockZone = DockZone(shelf: shelf)

    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if let output = SettingsSnapshot.output {
            Task { await SettingsSnapshot.capture(to: output) { showSettingsWindow() } }
            return
        }
        #endif
        do {
            try shelf.open()
        } catch {
            NSAlert(error: error).runModal()
            NSApp.terminate(nil)
        }
        ledges.start()
        updater.start()
        Task { await emptyOldFiles() }
        Task { [dockZone] in
            for await isOn in Observations({ AppSettings.shared.showInDock }) {
                if isOn { await dockZone.show() } else { dockZone.hide() }
            }
        }
        offerDropZoneInDock()
        let isFirstLaunch = !UserDefaults.standard.bool(forKey: "hasLaunched")
        UserDefaults.standard.set(true, forKey: "hasLaunched")
        if isFirstLaunch || UserDefaults.standard.bool(forKey: "openShelf") { ledges.openAtMouse() }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard shelf.incomingCount > 0 else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Files are still being added"
        alert.informativeText = "If you quit now, they won't be in Ledge."
        alert.addButton(withTitle: "Keep Ledge Open")
        alert.addButton(withTitle: "Quit Anyway")
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        shelf.trashTakenOut()
        dockZone.quitHalves()
        updater.installOnQuit()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        Task { await shelf.copyIn(urls) }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        ledges.openAtMouse()
        return false
    }

    private func offerDropZoneInDock() {
        guard !AppSettings.shared.showInDock, !UserDefaults.standard.bool(forKey: "hasOfferedDock"),
              // macOS runs a fresh download from a folder that changes at every launch.
              !Bundle.main.bundlePath.contains("/AppTranslocation/")
        else { return }
        UserDefaults.standard.set(true, forKey: "hasOfferedDock")
        let alert = NSAlert()
        alert.messageText = "Add a drop zone to the Dock?"
        alert.informativeText = "It takes the space of two icons, and you can drag it where you want it. The Dock restarts to make room."
        alert.addButton(withTitle: "Add to Dock")
        alert.addButton(withTitle: "Not Now")
        NSApp.activate()
        AppSettings.shared.showInDock = alert.runModal() == .alertFirstButtonReturn
    }

    private func emptyOldFiles() async {
        while !Task.isCancelled {
            let days = AppSettings.shared.daysUntilTrash
            if days > 0 {
                shelf.trashFiles(addedBefore: .now.addingTimeInterval(-Double(days) * 24 * 60 * 60))
            }
            try? await Task.sleep(for: .seconds(60 * 60))
        }
    }
}

// SwiftUI rejects showSettingsWindow: sent from code ("use SettingsLink") but honours its own app-menu item.
@MainActor
func showSettingsWindow() {
    guard let menu = NSApp.mainMenu?.items.first?.submenu,
          let index = menu.items.firstIndex(where: { $0.keyEquivalent == "," })
    else { return }
    NSApp.activate()
    menu.performActionForItem(at: index)
}
