import AppKit
import QuickLookThumbnailing
import SwiftUI

@MainActor
final class DockZone: NSObject {
    private static let dock = UserDefaults(suiteName: "com.apple.dock")
    private static let halves = ["First", "Second"].map { Bundle.main.bundleURL.appending(path: "Contents/Helpers/\($0)/Ledge.app", directoryHint: .isDirectory) }
    private static let keys = ["persistent-apps", "orientation", "tilesize"]

    static var isInDock: Bool { layout?.hasHalf == true || layout?.oldGapStart != nil }

    private static var layout: DockLayout? {
        (dock?.array(forKey: "persistent-apps") as? [[String: Any]]).map(DockLayout.init)
    }

    private let shelf: Shelf
    private let look = DockZoneLook()
    private var start: Int?
    private var drawing: Task<Void, Never>?
    private var appearance: NSKeyValueObservation?

    init(shelf: Shelf) {
        self.shelf = shelf
    }

    func show() async {
        guard drawing == nil else { return }
        look.update()
        appearance = NSApp.observe(\.effectiveAppearance) { [look] _, _ in
            MainActor.assumeIsolated { look.update() }
        }
        drawing = Task { [shelf, look] in
            for await zone in Observations({ DockZoneView(files: Array(shelf.files.prefix(3)), count: shelf.files.count, isAdding: shelf.incomingCount > 0, hasProblem: shelf.problem != nil, isVertical: look.isVertical, isDark: look.isDark, iconSize: look.iconSize) }) {
                await zone.save()
            }
        }
        // The Dock only loads the drawing code of apps that have been opened.
        for (half, id) in zip(Self.halves, DockLayout.halfIDs) where NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            _ = try? await NSWorkspace.shared.openApplication(at: half, configuration: configuration)
        }
        guard var layout = Self.layout else { return }
        let paths = layout.apps.compactMap { (($0["tile-data"] as? [String: Any])?["file-data"] as? [String: Any])?["_CFURLString"] as? String }
        if layout.start == nil || !Self.halves.allSatisfy({ paths.contains($0.absoluteString) }) {
            layout.insert(zip(Self.halves, DockLayout.halfIDs).map { url, id in
                ["tile-type": "file-tile", "tile-data": [
                    "bundle-identifier": id,
                    "file-label": "Ledge",
                    "file-data": ["_CFURLString": url.absoluteString, "_CFURLStringType": 15],
                ] as [String: Any]]
            })
            Self.save(layout)
        }
        start = layout.start
        Self.keys.forEach { Self.dock?.addObserver(self, forKeyPath: $0, context: nil) }
    }

    func hide() {
        guard drawing != nil else { return }
        drawing?.cancel()
        drawing = nil
        appearance = nil
        if start != nil { Self.keys.forEach { Self.dock?.removeObserver(self, forKeyPath: $0) } }
        start = nil
        quitHalves()
        guard var layout = Self.layout, layout.hasHalf else { return }
        layout.removeHalves()
        Self.save(layout)
    }

    func quitHalves() {
        DockLayout.halfIDs.flatMap(NSRunningApplication.runningApplications(withBundleIdentifier:)).forEach { $0.terminate() }
    }

    override nonisolated func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        Task { @MainActor in dockChanged() }
    }

    private func dockChanged() {
        look.update()
        guard drawing != nil, var layout = Self.layout else { return }
        if let start = layout.start {
            self.start = start
            return
        }
        layout.join(movedFrom: start)
        guard layout.hasHalf else {
            AppSettings.shared.showInDock = false
            return
        }
        start = layout.start
        Self.save(layout)
    }

    private static func save(_ layout: DockLayout) {
        dock?.set(layout.apps, forKey: "persistent-apps")
        dock?.synchronize()
        // The Dock reads its icons only when it starts. Asked to quit, it can write its old ones back first.
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return }
        kill(running.processIdentifier, SIGKILL)
    }
}

@MainActor @Observable
private final class DockZoneLook {
    private(set) var isVertical = false
    private(set) var isDark = false
    private(set) var iconSize: CGFloat = 64

    func update() {
        let dock = UserDefaults(suiteName: "com.apple.dock")
        isVertical = ["left", "right"].contains(dock?.string(forKey: "orientation"))
        iconSize = (dock?.object(forKey: "tilesize") as? CGFloat ?? 64).rounded(.down)
        isDark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
}

private struct DockZoneView: View {
    static let side: CGFloat = 128

    let files: [URL]
    let count: Int
    let isAdding: Bool
    let hasProblem: Bool
    let isVertical: Bool
    let isDark: Bool
    let iconSize: CGFloat
    var thumbnails: [NSImage] = []

    var body: some View {
        let layout = isVertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        layout {
            ZStack {
                if thumbnails.isEmpty {
                    Image(systemName: "arrow.down").font(.system(size: 42, weight: .semibold))
                }
                ForEach(Array(thumbnails.enumerated().reversed()), id: \.offset) { index, thumbnail in
                    let side: CGFloat = index == 0 ? 0 : index == 1 ? -1 : 1
                    Image(nsImage: thumbnail)
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: 8))
                        .frame(width: 66, height: 66)
                        .shadow(color: .black.opacity(0.3), radius: 4, y: 2)
                        .rotationEffect(.degrees(side * 11))
                        .offset(x: side * 10)
                }
            }
            .scaleEffect(isVertical ? 0.85 : 1)
            .offset(x: isVertical ? 0 : 16, y: isVertical ? 16 : 0)
            .frame(width: Self.side, height: Self.side)
            Group {
                if hasProblem {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                } else if isAdding {
                    Image(systemName: "ellipsis")
                } else {
                    Text("\(count)").monospacedDigit()
                }
            }
            .font(.system(size: 42, weight: .semibold))
            .offset(x: isVertical ? 0 : -24, y: isVertical ? -30 : 0)
            .frame(width: Self.side, height: Self.side)
        }
        .foregroundStyle(.primary.opacity(0.85))
        .background {
            HStack(spacing: 0) {
                HalfBorder(iconSize: iconSize)
                HalfBorder(iconSize: iconSize).scaleEffect(x: -1)
            }
            .rotationEffect(.degrees(isVertical ? 90 : 0))
        }
        .environment(\.colorScheme, isDark ? .dark : .light)
    }

    func save() async {
        var zone = self
        for file in files {
            let request = QLThumbnailGenerator.Request(fileAt: file, size: CGSize(width: 66, height: 66), scale: 4, representationTypes: .thumbnail)
            let thumbnail = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
            zone.thumbnails.append(thumbnail ?? NSWorkspace.shared.icon(forFile: file.path))
        }
        let renderer = ImageRenderer(content: zone)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
              (try? data.write(to: DockZoneImage.url, options: .atomic)) != nil
        else { return }
        DistributedNotificationCenter.default().postNotificationName(DockZoneImage.changed, object: nil, deliverImmediately: true)
    }
}

// The Dock leaves a gap between its icons, so the dashes are spaced to make that gap look like one of theirs.
private struct HalfBorder: View {
    let iconSize: CGFloat

    var body: some View {
        let side = DockZoneView.side
        let point = side / iconSize
        let lineWidth = 1.5 * point
        let gap = (iconSize < 48 ? 2 : 4) * point
        let inset = (iconSize * 0.1).rounded() * point + lineWidth / 2
        let radius = side * 0.2
        let length = (side - inset - radius) * 2 + side - (inset + radius) * 2 + .pi * radius
        let dashCount = ((length + gap) / (gap * 3.5)).rounded()

        Path { path in
            path.move(to: CGPoint(x: side, y: inset))
            path.addArc(tangent1End: CGPoint(x: inset, y: inset), tangent2End: CGPoint(x: inset, y: side / 2), radius: radius)
            path.addArc(tangent1End: CGPoint(x: inset, y: side - inset), tangent2End: CGPoint(x: side, y: side - inset), radius: radius)
            path.addLine(to: CGPoint(x: side, y: side - inset))
        }
        .stroke(.primary.opacity(0.6), style: StrokeStyle(lineWidth: lineWidth, dash: [(length + gap) / dashCount - gap, gap]))
        .frame(width: side, height: side)
    }
}
