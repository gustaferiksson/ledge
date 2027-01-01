import AppKit
import SwiftUI

@MainActor @Observable
final class DockTile: NSObject {
    private(set) var dock: Dock?
    private(set) var isShown = false
    private(set) var isTargeted = false
    @ObservationIgnored private let panel = OverlayPanel(level: NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) + 1))
    @ObservationIgnored private var followTask: Task<Void, Never>?
    @ObservationIgnored private var shownFrame = CGRect.zero
    fileprivate private(set) var isMoving = false

    init(shelf: Shelf, onClick: @escaping (CGRect, Dock) -> Void) {
        super.init()
        let content = DropView(shelf: shelf, content: DockTileView(tile: self, shelf: shelf))
        content.onTargeted = { [weak self] in self?.isTargeted = $0 }
        content.onClick = { [weak self] in
            guard let self, let dock else { return }
            onClick(panel.frame, dock)
        }
        content.onMove = { [weak self] in self?.move(by: $0) }
        content.onMoveEnd = { [weak self] in self?.endMove() }
        let menu = NSMenu()
        menu.addItem(withTitle: "Ledge Settings…", action: #selector(openSettings), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Remove from Dock", action: #selector(removeFromDock), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Ledge", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "").target = NSApp
        content.menu = menu
        panel.contentView = content
    }

    func start() {
        guard followTask == nil else { return }
        followTask = Task { await followDock() }
    }

    func stop() {
        followTask?.cancel()
        followTask = nil
        hide()
    }

    // Nothing announces that the Dock moved, so this looks more often while the mouse is near it.
    private func followDock() async {
        while !Task.isCancelled {
            let current = Dock.current()
            let mouse = NSEvent.mouseLocation
            if DockGap.index == nil { AppSettings.shared.showInDock = false }
            if !isMoving {
                if let current, current.isVisible, let frame = Self.frame(in: current) {
                    if frame != shownFrame || !isShown { show(in: current, at: frame) }
                } else if isShown {
                    hide()
                }
            }
            let isNear = current?.frame.insetBy(dx: -400, dy: -200).contains(mouse) ?? false
            try? await Task.sleep(for: .milliseconds(isNear ? 50 : 500), tolerance: .milliseconds(isNear ? 10 : 200))
        }
    }

    private func show(in dock: Dock, at frame: CGRect) {
        self.dock = dock
        shownFrame = frame
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        withAnimation(.easeOut(duration: 0.2)) { isShown = true }
    }

    private func hide() {
        withAnimation(.easeIn(duration: 0.2)) {
            isShown = false
        } completion: { [weak self] in
            if self?.isShown == false { self?.panel.orderOut(nil) }
        }
    }

    @objc private func openSettings() {
        showSettingsWindow()
    }

    @objc private func removeFromDock() {
        AppSettings.shared.showInDock = false
    }

    private func move(by distance: CGSize) {
        guard let dock, let frame = Self.frame(in: dock) else { return }
        isMoving = true
        let moved = dock.edge == .bottom ? frame.offsetBy(dx: distance.width, dy: 0) : frame.offsetBy(dx: 0, dy: distance.height)
        let start = min(max(dock.start(of: moved), 0), max(dock.frame.width, dock.frame.height) - dock.metrics.spacing * DockGap.length)
        panel.setFrame(dock.rect(from: start, length: dock.metrics.spacing * DockGap.length), display: true)
    }

    private func endMove() {
        isMoving = false
        shownFrame = .zero
        guard let dock else { return }
        DockGap.move(to: dock.metrics.tiles(before: dock.start(of: panel.frame)))
    }

    private static func frame(in dock: Dock) -> CGRect? {
        DockGap.tilesBefore.map { dock.rect(from: dock.metrics.start(after: $0), length: dock.metrics.spacing * DockGap.length) }
    }
}

private struct DockTileView: View {
    let tile: DockTile
    let shelf: Shelf

    var body: some View {
        GeometryReader { geometry in
            let isBottom = tile.dock?.edge == .bottom
            let thickness = max(0, (isBottom ? geometry.size.height : geometry.size.width) - Dock.screenGap)
            let zone = RoundedRectangle(cornerRadius: thickness * 0.17)
            ZStack {
                zone.fill(.primary.opacity(tile.isTargeted ? 0.25 : 0))
                zone.strokeBorder(.primary.opacity(tile.isTargeted ? 0.9 : 0.45), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                if shelf.incomingCount > 0 {
                    ProgressView().controlSize(.small)
                } else if shelf.problem != nil {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: thickness * 0.3))
                        .foregroundStyle(.orange)
                } else if shelf.files.isEmpty {
                    Image(systemName: "arrow.down")
                        .font(.system(size: thickness * 0.24, weight: .semibold))
                        .foregroundStyle(.primary.opacity(0.8))
                } else {
                    let layout = isBottom ? AnyLayout(HStackLayout(spacing: thickness * 0.12)) : AnyLayout(VStackLayout(spacing: thickness * 0.08))
                    layout {
                        FileFan(files: shelf.files, size: thickness * (isBottom ? 0.5 : 0.4))
                        Text("\(shelf.files.count)")
                            .font(.system(size: thickness * 0.2, weight: .semibold))
                            .monospacedDigit()
                    }
                }
            }
            .glassEffect(tile.isMoving ? .regular : .identity, in: zone)
            .padding(isBottom ? .vertical : .horizontal, thickness * 0.14)
            .padding(isBottom ? .horizontal : .vertical, thickness * 0.05)
            .padding(isBottom ? .bottom : tile.dock?.edge == .left ? .leading : .trailing, Dock.screenGap)
            // Fully clear pixels would let clicks and drops through to the Dock.
            .background(.black.opacity(0.02))
            .offset(offset(hiddenBy: thickness + Dock.screenGap))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Ledge")
        .accessibilityValue(shelf.problem ?? "\(shelf.files.count) items")
        .accessibilityAddTraits(.isButton)
    }

    private func offset(hiddenBy depth: CGFloat) -> CGSize {
        guard !tile.isShown, let edge = tile.dock?.edge else { return .zero }
        return switch edge {
        case .bottom: CGSize(width: 0, height: depth)
        case .left: CGSize(width: -depth, height: 0)
        case .right: CGSize(width: depth, height: 0)
        }
    }
}

private struct FileFan: View {
    let files: [URL]
    let size: CGFloat

    var body: some View {
        ZStack {
            ForEach(Array(files.prefix(3).enumerated().reversed()), id: \.element) { index, url in
                let side: CGFloat = index == 0 ? 0 : index == 1 ? -1 : 1
                FileThumbnail(url: url, size: CGSize(width: size, height: size))
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                    .rotationEffect(.degrees(side * 11))
                    .offset(x: side * size * 0.2)
            }
        }
        .frame(width: size * 1.35, height: size)
    }
}
