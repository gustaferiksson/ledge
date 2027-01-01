import AppKit
import SwiftUI

@MainActor @Observable
final class Ledge {
    enum Phase {
        case idle, waiting, open
    }

    enum Place {
        case notch(CGSize), menuBar, dock(CGRect, Dock.Edge)
    }

    static let headerHeight: CGFloat = 36
    static let margin: CGFloat = 20
    // Three files wide.
    private static let topWidth: CGFloat = 308
    private static let gap: CGFloat = 8
    private static let dockLabel = CGSize(width: 76, height: 40)

    let screen: NSScreen
    let place: Place
    let shelf: Shelf
    private(set) var phase = Phase.idle
    private(set) var isTargeted = false
    private(set) var isResting = true
    @ObservationIgnored let grid: FileGrid
    @ObservationIgnored private let panel = OverlayPanel()
    @ObservationIgnored private var closeTask: Task<Void, Never>?
    @ObservationIgnored var isDragOnScreen = false {
        didSet {
            guard isDragOnScreen != oldValue, phase != .open else { return }
            move(to: isDragOnScreen ? .waiting : .idle)
        }
    }

    init(screen: NSScreen, place: Place, shelf: Shelf) {
        self.screen = screen
        self.shelf = shelf
        self.place = place
        grid = FileGrid(shelf: shelf)
        if notch != nil { panel.appearance = NSAppearance(named: .darkAqua) }
        let content = DropView(shelf: shelf, content: LedgeView(ledge: self, shelf: shelf))
        content.acceptsDrops = { [weak self] in AppSettings.shared.showAtTop || self?.phase == .open }
        content.onTargeted = { [weak self] isTargeted in
            self?.isTargeted = isTargeted
            if isTargeted { self?.open() }
        }
        content.onHover = { [weak self] in
            Task { await self?.openOnHover() }
        }
        panel.contentView = content
        settle()
    }

    var notch: CGSize? {
        if case .notch(let size) = place { return size }
        return nil
    }

    func size(in phase: Phase) -> CGSize {
        guard let notch else {
            guard case .menuBar = place else { return CGSize(width: 520, height: Self.headerHeight + FileGrid.height) }
            return phase == .open ? CGSize(width: Self.topWidth, height: Self.headerHeight + FileGrid.height) : CGSize(width: 168, height: 44)
        }
        return switch phase {
        case .idle: notch
        case .waiting: CGSize(width: notch.width + 72, height: notch.height + 40)
        case .open: CGSize(width: max(Self.topWidth, notch.width + 112), height: max(Self.headerHeight, notch.height) + FileGrid.height)
        }
    }

    func open() {
        guard phase != .open else { return }
        move(to: .open)
        closeTask = Task { await closeWhenMouseLeaves() }
    }

    func openOnHover() async {
        try? await Task.sleep(for: .milliseconds(150))
        guard notch != nil, AppSettings.shared.showAtTop, phase == .idle, NSEvent.pressedMouseButtons == 0, isMouseInside else { return }
        open()
    }

    func close() {
        guard phase == .open else { return }
        closeTask?.cancel()
        move(to: isDragOnScreen ? .waiting : .idle)
    }

    func remove() {
        closeTask?.cancel()
        panel.close()
        panel.contentView = nil
    }

    private var isMouseInside: Bool {
        panel.frame.insetBy(dx: -4, dy: -4).contains(NSEvent.mouseLocation)
    }

    private func closeWhenMouseLeaves() async {
        var hasBeenInside = false
        var leftAt = ContinuousClock.now
        while !Task.isCancelled {
            if isMouseInside || grid.isMenuOpen {
                hasBeenInside = true
                leftAt = .now
            } else if hasBeenInside, leftAt.duration(to: .now) > .milliseconds(400) {
                close()
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private func move(to next: Phase) {
        isResting = false
        panel.setFrame(panel.frame.union(frame(in: next)), display: true)
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.orderFrontRegardless()
        withAnimation(.spring(duration: next == .idle ? 0.35 : 0.45, bounce: next == .idle ? 0 : 0.15)) {
            phase = next
        } completion: { [weak self] in
            if self?.phase == next { self?.settle() }
        }
    }

    private func settle() {
        isResting = phase == .idle
        panel.setFrame(frame(in: phase), display: true)
        if phase != .idle || notch != nil { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
    }

    private func frame(in phase: Phase) -> CGRect {
        let size = size(in: phase)
        let frame = screen.frame, visible = screen.visibleFrame
        switch place {
        case .notch:
            let margin = phase == .idle ? 0 : Self.margin
            return CGRect(x: frame.midX - size.width / 2 - margin, y: frame.maxY - size.height - margin, width: size.width + margin * 2, height: size.height + margin)
        case .menuBar:
            return CGRect(x: frame.midX - size.width / 2, y: visible.maxY - Self.gap - size.height, width: size.width, height: size.height).insetBy(dx: -Self.margin, dy: -Self.margin)
        case .dock(let tile, let edge):
            let origin = switch edge {
            case .bottom: CGPoint(x: tile.midX - size.width / 2, y: tile.maxY + Self.dockLabel.height)
            case .left: CGPoint(x: tile.maxX + Self.dockLabel.width, y: tile.midY - size.height / 2)
            case .right: CGPoint(x: tile.minX - Self.dockLabel.width - size.width, y: tile.midY - size.height / 2)
            }
            return CGRect(
                x: min(max(origin.x, frame.minX + Self.gap), frame.maxX - Self.gap - size.width),
                y: min(max(origin.y, frame.minY + Self.gap), frame.maxY - Self.gap - size.height),
                width: size.width, height: size.height
            ).insetBy(dx: -Self.margin, dy: -Self.margin)
        }
    }
}

extension NSScreen {
    var notchSize: CGSize? {
        guard let left = auxiliaryTopLeftArea, let right = auxiliaryTopRightArea else { return nil }
        return CGSize(width: right.minX - left.maxX, height: safeAreaInsets.top)
    }
}
