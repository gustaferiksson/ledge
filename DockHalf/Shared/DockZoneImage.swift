import Foundation

enum DockZoneImage {
    static let url = URL.applicationSupportDirectory.appending(path: "Ledge/Dock.png")
    static let changed = Notification.Name("dev.gustaf.Ledge.dockZoneImageChanged")
}
