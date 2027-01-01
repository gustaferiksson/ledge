import AppKit
import Observation

@MainActor @Observable
final class Shelf {
    private(set) var files: [URL] = []
    private(set) var incomingCount = 0
    private(set) var problem: String?

    @ObservationIgnored private let folder: URL
    @ObservationIgnored private let staging: URL
    @ObservationIgnored private let promiseQueue = OperationQueue()
    @ObservationIgnored private var watcher: DispatchSourceFileSystemObject?
    @ObservationIgnored private var takenOut: [String: Date] = [:]

    init(root: URL = .applicationSupportDirectory.appending(path: "Ledge")) {
        folder = root.appending(path: "Files", directoryHint: .isDirectory)
        staging = root.appending(path: "Incoming", directoryHint: .isDirectory)
    }

    func open() throws {
        try? FileManager.default.removeItem(at: staging)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        reload()

        let descriptor = Darwin.open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else { throw CocoaError(.fileReadUnknown) }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.reload() }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        watcher = source
    }

    func copyIn(_ urls: [URL]) async {
        let sources = urls.filter { $0.deletingLastPathComponent().standardizedFileURL != folder.standardizedFileURL }
        for url in Set(urls).subtracting(sources) { takenOut[url.lastPathComponent] = nil }
        reload()
        problem = nil
        incomingCount += sources.count
        for source in sources {
            do {
                let staged = try await Self.stage(source, in: stagingFolder())
                try place(staged)
                rmdir(staged.deletingLastPathComponent().path)
            } catch {
                problem = error.localizedDescription
            }
            incomingCount -= 1
        }
    }

    func receive(_ promises: [NSFilePromiseReceiver]) {
        problem = nil
        do {
            // AppKit requires one destination for all promises in a drag.
            let destination = try stagingFolder()
            for promise in promises {
                promise.receivePromisedFiles(atDestination: destination, operationQueue: promiseQueue) { @Sendable [weak self] file, error in
                    Task { @MainActor in self?.finishPromise(file, error) }
                }
                incomingCount += promise.fileNames.count
            }
        } catch {
            problem = error.localizedDescription
        }
    }

    func trash(_ urls: [URL]) {
        problem = nil
        for url in urls where FileManager.default.fileExists(atPath: url.path) {
            do {
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
            } catch {
                problem = error.localizedDescription
            }
        }
        reload()
    }

    // The app that got a file may not read it until later, such as when a form is sent.
    func takeOut(_ urls: [URL]) {
        let now = Date.now
        for url in urls { takenOut[url.lastPathComponent] = now }
        reload()
        Task {
            try? await Task.sleep(for: .seconds(60 * 60))
            trashTakenOut(by: now)
        }
    }

    // Files edited since they were taken out go back on the shelf.
    func trashTakenOut(by date: Date = .now) {
        let due = takenOut.filter { $0.value <= date }
        takenOut = takenOut.filter { $0.value > date }
        trash(due.map { (folder.appending(path: $0), $1) }.filter { url, taken in
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate).map { $0 <= taken } ?? false
        }.map(\.0))
    }

    func trashFiles(addedBefore date: Date) {
        let expired = files.filter { Self.dateAdded($0).map { $0 < date } ?? false }
        if !expired.isEmpty { trash(expired) }
    }

    private func finishPromise(_ file: URL, _ error: Error?) {
        incomingCount = max(0, incomingCount - 1)
        do {
            if let error { throw error }
            try place(file)
        } catch {
            problem = error.localizedDescription
        }
    }

    private func reload() {
        let contents = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.addedToDirectoryDateKey])) ?? []
        let names = Set(contents.map(\.lastPathComponent))
        takenOut = takenOut.filter { names.contains($0.key) }
        files = contents
            .filter { $0.lastPathComponent != ".DS_Store" && takenOut[$0.lastPathComponent] == nil }
            .map { ($0, Self.dateAdded($0) ?? .distantPast) }
            .sorted { $0.1 > $1.1 }
            .map(\.0)
    }

    private func stagingFolder() throws -> URL {
        let url = staging.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func place(_ staged: URL) throws {
        let name = staged.deletingPathExtension().lastPathComponent
        let suffix = staged.pathExtension.isEmpty ? "" : ".\(staged.pathExtension)"
        var destination = folder.appending(path: staged.lastPathComponent)
        var number = 2
        while FileManager.default.fileExists(atPath: destination.path) {
            destination = folder.appending(path: "\(name) \(number)\(suffix)")
            number += 1
        }
        try FileManager.default.moveItem(at: staged, to: destination)
        reload()
    }

    @concurrent nonisolated private static func stage(_ source: URL, in folder: URL) async throws -> URL {
        let copy = folder.appending(path: source.lastPathComponent)
        try FileManager.default.copyItem(at: source.resolvingSymlinksInPath(), to: copy)

        // Locked files and read-only folders can't be moved out of staging.
        let attributes = try FileManager.default.attributesOfItem(atPath: copy.path)
        try FileManager.default.setAttributes([.immutable: false], ofItemAtPath: copy.path)
        if attributes[.type] as? FileAttributeType == .typeDirectory, let permissions = attributes[.posixPermissions] as? Int {
            try FileManager.default.setAttributes([.posixPermissions: permissions | 0o200], ofItemAtPath: copy.path)
        }
        return copy
    }

    private static func dateAdded(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.addedToDirectoryDateKey]).addedToDirectoryDate
    }
}
