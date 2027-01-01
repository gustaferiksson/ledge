import XCTest

@MainActor
final class ShelfTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appending(path: "LedgeTests-\(UUID().uuidString)")
    private var source: URL { root.appending(path: "Source") }

    override func setUp() async throws {
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try FileManager.default.removeItem(at: root)
    }

    func testCopyInLeavesTheOriginalAndNeverOverwrites() async throws {
        let shelf = Shelf(root: root)
        try shelf.open()
        let original = source.appending(path: "photo.jpg")
        try Data("one".utf8).write(to: original)
        await shelf.copyIn([original])
        try Data("two".utf8).write(to: original)
        await shelf.copyIn([original])

        let contents = try Dictionary(uniqueKeysWithValues: shelf.files.map { ($0.lastPathComponent, try String(contentsOf: $0, encoding: .utf8)) })
        XCTAssertEqual(contents, ["photo.jpg": "one", "photo 2.jpg": "two"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: original.path))
        XCTAssertEqual(shelf.incomingCount, 0)
        XCTAssertNil(shelf.problem)
    }

    func testFailedCopyIsReportedAndDoesNotStopTheRest() async throws {
        let shelf = Shelf(root: root)
        try shelf.open()
        let good = source.appending(path: "good.txt")
        try Data("good".utf8).write(to: good)
        await shelf.copyIn([source.appending(path: "missing.txt"), good])

        XCTAssertEqual(shelf.files.map(\.lastPathComponent), ["good.txt"])
        XCTAssertNotNil(shelf.problem)
        XCTAssertEqual(shelf.incomingCount, 0)
    }

    func testLockedHiddenAndLinkedFilesAreCopied() async throws {
        let shelf = Shelf(root: root)
        try shelf.open()
        let locked = source.appending(path: "locked.txt"), hidden = source.appending(path: ".hidden"), link = source.appending(path: "link.txt")
        let folder = source.appending(path: "read-only")
        try Data("locked".utf8).write(to: locked)
        try Data("hidden".utf8).write(to: hidden)
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: "locked.txt")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o555])
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: locked.path) }
        await shelf.copyIn([locked, hidden, link, folder])

        XCTAssertNil(shelf.problem)
        XCTAssertEqual(Set(shelf.files.map(\.lastPathComponent)), ["locked.txt", ".hidden", "link.txt", "read-only"])
        let copiedLink = try XCTUnwrap(shelf.files.first { $0.lastPathComponent == "link.txt" })
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: copiedLink.path)[.type] as? FileAttributeType, .typeRegular)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: locked.path)[.immutable] as? Bool, true)
    }

    func testTrashFilesOnlyTakesTheOnesAddedBeforeTheDate() async throws {
        let shelf = Shelf(root: root)
        try shelf.open()
        // An old file dropped today must count from today, not from when it was made.
        let old = source.appending(path: "old.txt")
        try Data("old".utf8).write(to: old)
        try FileManager.default.setAttributes([.creationDate: Date.distantPast, .modificationDate: Date.distantPast], ofItemAtPath: old.path)
        await shelf.copyIn([old])

        shelf.trashFiles(addedBefore: .now.addingTimeInterval(-60))
        XCTAssertEqual(shelf.files.map(\.lastPathComponent), ["old.txt"])
    }

    func testTakenOutFileLeavesTheShelfButStaysOnDiskUntilItIsTrashed() async throws {
        let shelf = Shelf(root: root)
        try shelf.open()
        let source = root.appending(path: "a.txt")
        try Data("a".utf8).write(to: source)
        await shelf.copyIn([source])
        let file = try XCTUnwrap(shelf.files.first)

        shelf.takeOut([file])
        XCTAssertEqual(shelf.files, [])
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))

        await shelf.copyIn([file])
        XCTAssertEqual(shelf.files.map(\.lastPathComponent), ["a.txt"])

        shelf.takeOut([file])
        shelf.trashTakenOut()
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testFilesAddedOrEditedAfterATakeOutAreNotTrashed() async throws {
        let shelf = Shelf(root: root)
        try shelf.open()
        let moved = source.appending(path: "moved.txt"), edited = source.appending(path: "edited.txt")
        for file in [moved, edited] { try Data("old".utf8).write(to: file) }
        await shelf.copyIn([moved, edited])
        let files = shelf.files
        let movedFile = try XCTUnwrap(files.first { $0.lastPathComponent == "moved.txt" })
        let editedFile = try XCTUnwrap(files.first { $0.lastPathComponent == "edited.txt" })

        try FileManager.default.removeItem(at: movedFile)
        shelf.takeOut(files)
        await shelf.copyIn([moved])
        XCTAssertEqual(shelf.files.map(\.lastPathComponent), ["moved.txt"])

        try await Task.sleep(for: .milliseconds(20))
        try Data("new".utf8).write(to: editedFile)
        shelf.trashTakenOut()
        XCTAssertEqual(Set(shelf.files.map(\.lastPathComponent)), ["moved.txt", "edited.txt"])
    }
}
