import AppKit

@MainActor
final class LedgeController {
    private let shelf: Shelf
    private var ledges: [Ledge] = []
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
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDown, .rightMouseDown, .leftMouseDragged]) { [weak self] event in
            let type = event.type
            MainActor.assumeIsolated { self?.handle(type) }
        }
    }

    func openAtMouse() {
        ledge(at: NSEvent.mouseLocation)?.open()
    }

    private func ledge(at point: NSPoint) -> Ledge? {
        ledges.first { NSMouseInRect(point, $0.screen.frame, false) } ?? ledges.first
    }

    private func makeLedges() {
        ledges.forEach { $0.remove() }
        ledges = NSScreen.screens.map { Ledge(screen: $0, shelf: shelf) }
    }

    private func handle(_ type: NSEvent.EventType) {
        if type == .mouseMoved {
            ledges.forEach { $0.mouseMoved() }
            return
        }
        let pasteboard = NSPasteboard(name: .drag)
        if type != .leftMouseDragged {
            changeCountAtMouseDown = pasteboard.changeCount
            ledges.forEach { $0.close() }
            return
        }
        // Dragging a window or selecting text never writes to the drag pasteboard.
        guard dragTask == nil, pasteboard.changeCount != changeCountAtMouseDown,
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
