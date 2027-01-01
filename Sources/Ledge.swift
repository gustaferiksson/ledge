import AppKit
import SwiftUI

@MainActor @Observable
final class Ledge {
    enum Phase {
        case hidden, tab, drop, open
    }

    static let headerHeight: CGFloat = 36
    static let margin: CGFloat = 20
    static let gridPadding: CGFloat = 8
    private static let screenGap: CGFloat = 12

    let screen: NSScreen
    let shelf: Shelf
    private(set) var phase = Phase.hidden
    private(set) var isTargeted = false
    @ObservationIgnored let grid: FileGrid
    @ObservationIgnored private let panel = OverlayPanel()
    @ObservationIgnored private var hoverTask: Task<Void, Never>?
    @ObservationIgnored private var closeTask: Task<Void, Never>?
    @ObservationIgnored private var shelfTask: Task<Void, Never>?
    @ObservationIgnored private var confirmTask: Task<Void, Never>?
    @ObservationIgnored private var mustLeaveFirst = false
    @ObservationIgnored var isDragOnScreen = false {
        didSet {
            guard isDragOnScreen != oldValue, phase != .open else { return }
            move(to: restingPhase)
        }
    }

    init(screen: NSScreen, shelf: Shelf) {
        self.screen = screen
        self.shelf = shelf
        grid = FileGrid(shelf: shelf)
        let content = DropView(shelf: shelf, content: LedgeView(ledge: self, shelf: shelf))
        content.onTargeted = { [weak self] in self?.isTargeted = $0 }
        content.onDrop = { [weak self] in self?.confirmDrop() }
        content.onHover = { [weak self] in self?.startHover() }
        panel.contentView = content
        shelfTask = Task { [weak self] in
            for await _ in Observations({ shelf.files.count }) {
                if self?.phase == .open { self?.move(to: .open) }
            }
        }
        settle()
    }

    var trailingGap: CGFloat { phase == .open || phase == .drop ? Self.screenGap : 0 }

    func mouseMoved() {
        if !isMouseInside {
            mustLeaveFirst = false
        } else if phase == .hidden {
            startHover()
        }
    }

    func open() {
        guard phase != .open else { return }
        move(to: .open)
        closeTask = Task { await closeWhenMouseLeaves() }
    }

    func close() {
        guard phase == .open else { return }
        closeTask?.cancel()
        move(to: restingPhase)
    }

    func remove() {
        hoverTask?.cancel()
        closeTask?.cancel()
        shelfTask?.cancel()
        confirmTask?.cancel()
        panel.close()
        panel.contentView = nil
    }

    private var restingPhase: Phase {
        isDragOnScreen ? .drop : confirmTask != nil ? .tab : .hidden
    }

    private var hotEdge: CGRect {
        CGRect(x: screen.visibleFrame.maxX - 2, y: screen.visibleFrame.minY + Self.margin, width: 2, height: 160)
    }

    private var isMouseInside: Bool {
        let size = size(in: phase), width = size.width + trailingGap
        let visible = CGRect(x: screen.visibleFrame.maxX - width, y: screen.visibleFrame.minY + Self.margin, width: width, height: size.height)
        return (phase == .hidden ? hotEdge : visible.insetBy(dx: -4, dy: -4)).contains(NSEvent.mouseLocation)
    }

    func size(in phase: Phase) -> CGSize {
        switch phase {
        case .hidden, .tab: return CGSize(width: 52, height: 76)
        case .drop: return CGSize(width: 132, height: 132)
        case .open:
            let rows = min(max((shelf.files.count + FileGrid.columns - 1) / FileGrid.columns, 1), 3)
            let grid = FileGrid.size(rows: rows)
            return CGSize(width: grid.width + Self.gridPadding * 2, height: Self.headerHeight + grid.height + Self.gridPadding)
        }
    }

    private func startHover() {
        guard hoverTask == nil else { return }
        hoverTask = Task { await openOnHover() }
    }

    private func confirmDrop() {
        mustLeaveFirst = true
        confirmTask?.cancel()
        confirmTask = Task {
            repeat { try? await Task.sleep(for: .milliseconds(200)) } while shelf.incomingCount > 0 && !Task.isCancelled
            try? await Task.sleep(for: .seconds(shelf.problem == nil ? 1.5 : 6))
            guard !Task.isCancelled else { return }
            confirmTask = nil
            if phase == .tab { move(to: .hidden) }
        }
        if phase == .hidden { move(to: .tab) }
    }

    private func openOnHover() async {
        defer { hoverTask = nil }
        while phase == .hidden || phase == .tab, (phase == .hidden ? hotEdge : panel.frame).contains(NSEvent.mouseLocation) {
            let wasInside = isMouseInside
            try? await Task.sleep(for: .milliseconds(wasInside ? 150 : 50))
            guard !Task.isCancelled else { return }
            if !isMouseInside {
                mustLeaveFirst = false
            } else if wasInside, !mustLeaveFirst, NSEvent.pressedMouseButtons == 0 {
                open()
            }
        }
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
        panel.setFrame(panel.frame.union(frame(in: next)), display: true)
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.orderFrontRegardless()
        withAnimation(.spring(duration: 0.4, bounce: next == .hidden || next == .tab ? 0 : 0.15)) {
            phase = next
        } completion: { [weak self] in
            if self?.phase == next { self?.settle() }
        }
    }

    private func settle() {
        panel.setFrame(frame(in: phase), display: true)
        if phase == .hidden { panel.orderOut(nil) }
    }

    private func frame(in phase: Phase) -> CGRect {
        let size = size(in: phase)
        let width = size.width + Self.margin + Self.screenGap
        return CGRect(x: screen.visibleFrame.maxX - width, y: screen.visibleFrame.minY, width: width, height: size.height + Self.margin * 2)
    }
}
