import AppKit
import SwiftUI

@MainActor
final class FileGrid: NSObject {
    static let columns = 3
    private static let itemSize = CGSize(width: 92, height: 108)
    private static let spacing: CGFloat = 4
    private static let itemID = NSUserInterfaceItemIdentifier("file")

    let scrollView: NSScrollView = ShelfScrollView()
    private(set) var isMenuOpen = false
    private let shelf: Shelf
    private let collectionView = ShelfCollectionView()
    private var dragged: [URL] = []
    private lazy var dataSource = NSCollectionViewDiffableDataSource<Int, URL>(collectionView: collectionView) { collectionView, indexPath, url in
        let item = collectionView.makeItem(withIdentifier: Self.itemID, for: indexPath)
        (item as? FileItem)?.url = url
        return item
    }

    init(shelf: Shelf) {
        self.shelf = shelf
        super.init()
        let layout = NSCollectionViewFlowLayout()
        layout.itemSize = Self.itemSize
        layout.minimumLineSpacing = Self.spacing
        layout.minimumInteritemSpacing = Self.spacing
        layout.sectionInset = NSEdgeInsets(top: Self.spacing, left: Self.spacing, bottom: Self.spacing, right: Self.spacing)
        collectionView.collectionViewLayout = layout
        collectionView.register(FileItem.self, forItemWithIdentifier: Self.itemID)
        collectionView.isSelectable = true
        collectionView.allowsMultipleSelection = true
        collectionView.backgroundColors = [.clear]
        collectionView.delegate = self
        // .move lets Finder take the file off the shelf, and .delete lets the Dock's Trash do it.
        collectionView.setDraggingSourceOperationMask([.copy, .move, .generic, .delete], forLocal: false)
        collectionView.openSelection = { [weak self] in self?.openSelection() }
        let menu = NSMenu()
        menu.delegate = self
        menu.allowsContextMenuPlugIns = false
        collectionView.menu = menu

        scrollView.documentView = collectionView
        scrollView.scrollerStyle = .overlay
        scrollView.drawsBackground = false
        scrollView.automaticallyAdjustsContentInsets = false

        Task { [weak self, shelf] in
            for await files in Observations({ shelf.files }) {
                var snapshot = NSDiffableDataSourceSnapshot<Int, URL>()
                snapshot.appendSections([0])
                snapshot.appendItems(files)
                guard let self else { return }
                dataSource.apply(snapshot, animatingDifferences: scrollView.window?.isVisible == true)
            }
        }
    }

    static func size(rows: Int) -> CGSize {
        CGSize(
            width: CGFloat(columns) * (itemSize.width + spacing) + spacing,
            height: CGFloat(rows) * (itemSize.height + spacing) + spacing
        )
    }

    private var selection: [URL] {
        collectionView.selectionIndexPaths.sorted().compactMap { dataSource.itemIdentifier(for: $0) }
    }

    @objc private func openSelection() {
        for url in selection { NSWorkspace.shared.open(url) }
    }

    @objc private func showInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting(selection)
    }

    @objc private func moveToTrash() {
        shelf.trash(selection)
    }
}

extension FileGrid: NSCollectionViewDelegate {
    func collectionView(_ collectionView: NSCollectionView, pasteboardWriterForItemAt indexPath: IndexPath) -> (any NSPasteboardWriting)? {
        dataSource.itemIdentifier(for: indexPath) as NSURL?
    }

    func collectionView(_ collectionView: NSCollectionView, draggingSession session: NSDraggingSession, willBeginAt screenPoint: NSPoint, forItemsAt indexPaths: Set<IndexPath>) {
        dragged = indexPaths.compactMap { dataSource.itemIdentifier(for: $0) }
    }

    func collectionView(_ collectionView: NSCollectionView, draggingSession session: NSDraggingSession, endedAt screenPoint: NSPoint, dragOperation operation: NSDragOperation) {
        switch operation {
        case .delete: shelf.trash(dragged)
        // Finder moves the file itself, unless a file with that name is in the way and the user stops it.
        case [], .move: break
        default: shelf.takeOut(dragged)
        }
        dragged = []
    }
}

extension FileGrid: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.items = selection.isEmpty ? [] : [
            NSMenuItem(title: "Open", action: #selector(openSelection), keyEquivalent: ""),
            NSMenuItem(title: "Show in Finder", action: #selector(showInFinder), keyEquivalent: ""),
            .separator(),
            NSMenuItem(title: "Move to Trash", action: #selector(moveToTrash), keyEquivalent: ""),
        ]
        for item in menu.items { item.target = self }
    }

    func menuWillOpen(_ menu: NSMenu) {
        isMenuOpen = true
    }

    func menuDidClose(_ menu: NSMenu) {
        isMenuOpen = false
    }
}

struct FileGridView: NSViewRepresentable {
    let grid: FileGrid

    func makeNSView(context: Context) -> NSScrollView { grid.scrollView }

    func updateNSView(_ nsView: NSScrollView, context: Context) {}
}

private final class ShelfScrollView: NSScrollView {
    // AppKit sets this again when a mouse is connected, and a legacy scroll bar takes the third column's space.
    override var scrollerStyle: NSScroller.Style {
        get { super.scrollerStyle }
        set { super.scrollerStyle = .overlay }
    }
}

private final class ShelfCollectionView: NSCollectionView {
    var openSelection: () -> Void = {}

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        super.mouseDown(with: event)
        if event.clickCount == 2 { openSelection() }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let clicked = indexPathForItem(at: convert(event.locationInWindow, from: nil))
        if clicked.map(selectionIndexPaths.contains) != true { selectionIndexPaths = clicked.map { [$0] } ?? [] }
        return super.menu(for: event)
    }
}

private final class FileItem: NSCollectionViewItem {
    var url: URL? { didSet { update() } }
    override var isSelected: Bool { didSet { update() } }
    private let host = NSHostingView(rootView: FileCell(url: nil, isSelected: false))

    // As the item's own view, a hosting view sends accessibility queries into endless recursion.
    override func loadView() {
        view = FileItemView()
        host.autoresizingMask = [.width, .height]
        view.addSubview(host)
    }

    private func update() {
        host.rootView = FileCell(url: url, isSelected: isSelected)
    }
}

// Clicks go past the SwiftUI cell, which would swallow them, and bubble up to the collection view.
private final class FileItemView: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        frame.contains(point) ? self : nil
    }
}

private struct FileCell: View {
    let url: URL?
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 4) {
            if let url {
                FileThumbnail(url: url, size: CGSize(width: 76, height: 72))
            }
            Text(url?.lastPathComponent ?? "")
                .font(.system(size: 11))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 80)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.primary.opacity(isSelected ? 0.16 : 0), in: .rect(cornerRadius: 12))
        .help(url?.lastPathComponent ?? "")
    }
}
