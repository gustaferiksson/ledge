import AppKit

@MainActor @objc(DockHalfPlugIn)
final class DockHalfPlugIn: NSObject, @MainActor NSDockTilePlugIn {
    private let isFirst = Bundle(for: DockHalfPlugIn.self).bundlePath.contains("/First/")
    private var tile: NSDockTile?

    func setDockTile(_ dockTile: NSDockTile?) {
        tile = dockTile
        DistributedNotificationCenter.default().removeObserver(self)
        guard dockTile != nil else { return }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(draw), name: DockZoneImage.changed, object: nil, suspensionBehavior: .deliverImmediately)
        draw()
    }

    @objc private func draw() {
        guard let tile, let zone = NSImage(contentsOf: DockZoneImage.url) else { return }
        let side = min(zone.size.width, zone.size.height)
        let isVertical = zone.size.height > zone.size.width
        let origin = isVertical ? NSPoint(x: 0, y: isFirst ? side : 0) : NSPoint(x: isFirst ? 0 : side, y: 0)
        let half = NSImage(size: tile.size, flipped: false) { rect in
            zone.draw(in: rect, from: NSRect(origin: origin, size: NSSize(width: side, height: side)), operation: .copy, fraction: 1)
            return true
        }
        tile.contentView = NSImageView(image: half)
        tile.display()
    }
}
