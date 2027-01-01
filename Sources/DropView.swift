import AppKit
import SwiftUI

final class DropView: NSView {
    static let acceptedTypes = NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) } + [.fileURL]

    var acceptsDrops: () -> Bool = { true }
    var onTargeted: (Bool) -> Void = { _ in }
    var onHover: () -> Void = {}
    var onClick: (() -> Void)?
    var onMove: (CGSize) -> Void = { _ in }
    var onMoveEnd: () -> Void = {}
    private let shelf: Shelf
    private var mouseDownAt = NSPoint.zero
    private var isMoving = false

    init(shelf: Shelf, content: some View) {
        self.shelf = shelf
        super.init(frame: .zero)
        let host = NSHostingView(rootView: content)
        host.safeAreaRegions = []
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        addSubview(host)
        registerForDraggedTypes(Self.acceptedTypes)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    required init?(coder: NSCoder) { nil }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        onClick == nil ? super.hitTest(point) : frame.contains(point) ? self : nil
    }

    override func mouseEntered(with event: NSEvent) {
        onHover()
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownAt = NSEvent.mouseLocation
        isMoving = false
    }

    override func mouseDragged(with event: NSEvent) {
        let distance = CGSize(width: NSEvent.mouseLocation.x - mouseDownAt.x, height: NSEvent.mouseLocation.y - mouseDownAt.y)
        isMoving = isMoving || hypot(distance.width, distance.height) > 4
        if isMoving { onMove(distance) }
    }

    override func mouseUp(with event: NSEvent) {
        if isMoving { onMoveEnd() } else { onClick?() }
    }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingSource == nil, acceptsDrops() else { return [] }
        onTargeted(true)
        return .copy
    }

    override func draggingExited(_ sender: (any NSDraggingInfo)?) {
        onTargeted(false)
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        onTargeted(false)
        // Photos can also offer a file URL, but to a smaller preview inside its library, so the promise comes first.
        let items = sender.draggingPasteboard.readObjects(forClasses: [NSFilePromiseReceiver.self, NSURL.self], options: [.urlReadingFileURLsOnly: true]) ?? []
        let promises = items.compactMap { $0 as? NSFilePromiseReceiver }
        let urls = items.compactMap { $0 as? URL }
        if !promises.isEmpty { shelf.receive(promises) }
        if !urls.isEmpty { Task { [shelf] in await shelf.copyIn(urls) } }
        return !items.isEmpty
    }
}
