import AppKit

@MainActor
final class LedgeController {
    private let shelf: Shelf
    private var ledges: [Ledge] = []
    private var dockLedge: Ledge?
    private var wasDockLedgeOpenAtMouseDown = false
    private var mouseMonitor: Any?
    private var screenObserver: NSObjectProtocol?
    private var dragTask: Task<Void, Never>?
    private var changeCountAtMouseDown = NSPasteboard(name: .drag).changeCount

    init(shelf: Shelf) {
        self.shelf = shelf
    }

    func start() {
        makeLedges()
        screenObserver = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.makeLedges() }
        }
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .leftMouseDragged]) { [weak self] event in
            let type = event.type
            MainActor.assumeIsolated { self?.handle(type) }
        }
    }

    func openAtMouse() {
        let mouse = NSEvent.mouseLocation
        guard AppSettings.shared.showInDock, let dock = Dock.current(), dock.frame.insetBy(dx: -10, dy: -10).contains(mouse) else {
            ledge(at: mouse)?.open()
            return
        }
        // The click that gets here has already closed it.
        guard !wasDockLedgeOpenAtMouseDown else { return }
        let icon = dock.edge == .bottom
            ? CGRect(x: mouse.x, y: dock.frame.minY, width: 0, height: dock.frame.height)
            : CGRect(x: dock.frame.minX, y: mouse.y, width: dock.frame.width, height: 0)
        dockLedge?.remove()
        dockLedge = Ledge(screen: dock.screen, place: .dock(icon, dock.edge), shelf: shelf)
        dockLedge?.open()
    }

    private func ledge(at point: NSPoint) -> Ledge? {
        ledges.first { NSMouseInRect(point, $0.screen.frame, false) } ?? ledges.first
    }

    private func makeLedges() {
        ledges.forEach { $0.remove() }
        ledges = NSScreen.screens.map { Ledge(screen: $0, place: $0.notchSize.map { .notch($0) } ?? .menuBar, shelf: shelf) }
    }

    private func handle(_ type: NSEvent.EventType) {
        let pasteboard = NSPasteboard(name: .drag)
        if type != .leftMouseDragged {
            changeCountAtMouseDown = pasteboard.changeCount
            wasDockLedgeOpenAtMouseDown = dockLedge?.phase == .open
            ledges.forEach { $0.close() }
            dockLedge?.close()
            return
        }
        // Dragging a window or selecting text never writes to the drag pasteboard.
        guard AppSettings.shared.showAtTop, dragTask == nil, pasteboard.changeCount != changeCountAtMouseDown,
              pasteboard.availableType(from: DropView.acceptedTypes) != nil
        else { return }
        dragTask = Task { await followDrag() }
    }

    private func followDrag() async {
        while NSEvent.pressedMouseButtons & 1 != 0 {
            let current = ledge(at: NSEvent.mouseLocation)
            for ledge in ledges { ledge.isDragOnScreen = ledge === current }
            try? await Task.sleep(for: .milliseconds(100))
        }
        changeCountAtMouseDown = NSPasteboard(name: .drag).changeCount
        for ledge in ledges { ledge.isDragOnScreen = false }
        dragTask = nil
    }
}
