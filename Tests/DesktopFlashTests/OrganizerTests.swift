import Foundation

@main
@MainActor
struct OrganizerTests {
    private var fixtures: [URL] = []

    static func main() {
        var suite = Self()
        do {
            defer { for url in suite.fixtures { try? FileManager.default.removeItem(at: url) } }
            try suite.testPreviewConflictAndRestore()
            try suite.testChangedFileAndOccupiedOriginalRemainUntouched()
            try suite.testWorkspaceSkipsChildrenWhenRootWasCreatedExternally()
            try suite.testCorruptRecoveryDataBlocksChanges()
            try suite.testChangedPackageBlocksUndo()
            try suite.testLegacyRecoveryRecordCanBeRestored()
            print("Six DesktopFlash recovery tests passed.")
        } catch {
            FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
            exit(EXIT_FAILURE)
        }
    }

    private func check(_ predicate: @autoclosure () throws -> Bool, file: String = #fileID, line: Int = #line) throws {
        guard try predicate() else { throw FlashError("Check failed at \(file):\(line)") }
    }

    private func require<T>(_ value: T?, file: String = #fileID, line: Int = #line) throws -> T {
        guard let value else { throw FlashError("Expected a value at \(file):\(line)") }
        return value
    }

    private mutating func fixture() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            .resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        let canonical = try require(canonicalDirectory(url))
        fixtures.append(canonical)
        return canonical
    }

    private mutating func testPreviewConflictAndRestore() throws {
        let root = try fixture()
        let storage = try fixture()
        let journal = Journal(directory: storage, requiresSecurityScope: false)
        let roots = try journal.authorize([root])
        let photo = root.appendingPathComponent("Screenshot 2026.png")
        let note = root.appendingPathComponent("Notes.txt")
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        let collision = documents.appendingPathComponent("Notes.txt")
        try Data("image".utf8).write(to: photo)
        try Data("notes".utf8).write(to: note)
        try FileManager.default.createDirectory(at: documents, withIntermediateDirectories: false)
        try Data("original".utf8).write(to: collision)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("Alias.txt"), withDestinationURL: collision)

        let items = try Organizer.scan(roots)
        try check(Set(items.map(\.category)) == [.screenshots, .documents])
        let changes = try Organizer.destinations(items: items, style: .minimal, names: [:])
        try check(changes.filter { $0.issue != nil }.map(\.target) == [collision])
        try check(!exists(root.appendingPathComponent("Media")))
        _ = try journal.apply("Cleanup", changes: changes)
        try check(!exists(photo))
        try check(exists(note))
        try check(try String(contentsOf: collision, encoding: .utf8) == "original")

        let reopened = Journal(directory: storage, requiresSecurityScope: false)
        let session = try require(reopened.sessions.first)
        _ = try reopened.undo(session.id)
        guard exists(photo) else {
            let issues = reopened.sessions.first?.changes.compactMap(\.issue).joined(separator: " ") ?? ""
            throw FlashError("Undo after reopening failed. \(issues)")
        }
        try check(!exists(root.appendingPathComponent("Media")))
    }

    private mutating func testChangedFileAndOccupiedOriginalRemainUntouched() throws {
        let root = try fixture()
        let journal = Journal(directory: try fixture(), requiresSecurityScope: false)
        let roots = try journal.authorize([root])
        let source = root.appendingPathComponent("Notes.txt")
        try Data("notes".utf8).write(to: source)
        let items = try Organizer.scan(roots)
        let changes = try Organizer.destinations(items: items, style: .minimal, names: [:])
        _ = try journal.apply("Cleanup", changes: changes)
        let session = try require(journal.sessions.first)
        let target = try require(session.changes.first { $0.kind == .move }).target

        try Data("new notes".utf8).write(to: source)
        _ = try journal.undo(session.id)
        try check(try String(contentsOf: source, encoding: .utf8) == "new notes")
        try check(try String(contentsOf: target, encoding: .utf8) == "notes")

        try FileManager.default.removeItem(at: source)
        try Data("edited".utf8).write(to: target)
        _ = try journal.undo(session.id)
        try check(!exists(source))
        try check(try String(contentsOf: target, encoding: .utf8) == "edited")
    }

    private mutating func testWorkspaceSkipsChildrenWhenRootWasCreatedExternally() throws {
        let root = try fixture()
        let journal = Journal(directory: try fixture(), requiresSecurityScope: false)
        _ = try journal.authorize([root])
        let workspace = root.appendingPathComponent("Workspace", isDirectory: true)
        let child = workspace.appendingPathComponent("School", isDirectory: true)
        try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: false)

        _ = try journal.apply("Workspace", changes: [.folder(workspace), .folder(child)])
        try check(journal.sessions.first?.changes.map(\.state) == [.failed, .failed])
        try check(!exists(child))
    }

    private mutating func testCorruptRecoveryDataBlocksChanges() throws {
        let storage = try fixture()
        let file = storage.appendingPathComponent("Recovery.json")
        let original = Data("invalid json".utf8)
        try original.write(to: file)
        let journal = Journal(directory: storage, requiresSecurityScope: false)
        try check(journal.storageError != nil)
        try check((try? journal.authorize([storage])) == nil)
        try check(try Data(contentsOf: file) == original)
    }
    private mutating func testChangedPackageBlocksUndo() throws {
        let root = try fixture()
        let journal = Journal(directory: try fixture(), requiresSecurityScope: false)
        let roots = try journal.authorize([root])
        let package = root.appendingPathComponent("Example.app", isDirectory: true)
        let contents = package.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        try Data("original".utf8).write(to: contents.appendingPathComponent("Info.plist"))
        let items = try Organizer.scan(roots)
        try check(items.first?.category == .apps)
        let changes = try Organizer.destinations(items: items, style: .minimal, names: [:])
        _ = try journal.apply("Cleanup", changes: changes)
        let session = try require(journal.sessions.first)
        let app = try require(session.changes.first { $0.kind == .move }).target
        try Data("edited".utf8).write(to: app.appendingPathComponent("Contents/Info.plist"))
        _ = try journal.undo(session.id)
        try check(!exists(package))
        try check(exists(app))
    }

    private mutating func testLegacyRecoveryRecordCanBeRestored() throws {
        let root = try fixture()
        let storage = try fixture()
        let journal = Journal(directory: storage, requiresSecurityScope: false)
        let source = root.appendingPathComponent("Legacy.txt")
        try Data("legacy".utf8).write(to: source)
        let roots = try journal.authorize([root])
        let items = try Organizer.scan(roots)
        let changes = try Organizer.destinations(items: items, style: .minimal, names: [:])
        _ = try journal.apply("Legacy cleanup", changes: changes)

        let manifest = storage.appendingPathComponent("Recovery.json")
        let current = try Data(contentsOf: manifest)
        let legacy = try require(String(data: current, encoding: .utf8))
            .replacingOccurrences(of: #""mode":[0-9]+,?"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: ",}", with: "}")
        try Data(legacy.utf8).write(to: manifest, options: .atomic)
        let reopened = Journal(directory: storage, requiresSecurityScope: false)
        try check(reopened.storageError == nil)
        let session = try require(reopened.sessions.first)
        _ = try reopened.undo(session.id)
        try check(try String(contentsOf: source, encoding: .utf8) == "legacy")
    }

}
