import AppKit

struct Change: Codable, Identifiable {
    enum Kind: String, Codable { case move, folder, icon }
    enum State: String, Codable { case planned, applying, applied, reverting, reverted, failed }

    var id = UUID()
    let kind: Kind
    var source: URL?
    let target: URL
    var before: Fingerprint?
    var packageSignature: Data?
    var after: Fingerprint?
    var parentBefore: Fingerprint?
    var iconBefore: Data?
    var iconAfter: Data?
    var installedIcon: Data?
    var state: State = .planned
    var startedAt: Date?
    var issue: String?

    static func folder(_ url: URL) -> Self { Self(kind: .folder, target: url) }

    var title: String {
        switch kind {
        case .move:
            if let source, source.lastPathComponent != target.lastPathComponent {
                "Move and rename \(source.lastPathComponent)"
            } else { "Move \(target.lastPathComponent)" }
        case .folder: "Create \(target.lastPathComponent)"
        case .icon: "\(iconAfter == nil ? "Reset icon for" : "Set icon for") \(target.lastPathComponent)"
        }
    }
}

struct Session: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    let title: String
    var changes: [Change]
}

private struct SavedState: Codable {
    var version = 1
    var bookmarks: [Data] = []
    var sessions: [Session] = []
}

@MainActor
final class Journal: ObservableObject {
    @Published private(set) var roots: [URL] = []
    @Published private(set) var sessions: [Session] = []
    @Published private(set) var unavailable = 0
    @Published private(set) var storageError: String?
    private let file: URL
    private let requiresSecurityScope: Bool
    private var bookmarks: [Data] = []
    private var activeScopes: [URL] = []

    init(directory: URL? = nil, requiresSecurityScope: Bool = true) {
        self.requiresSecurityScope = requiresSecurityScope
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        file = (directory ?? support.appendingPathComponent("DesktopFlash", isDirectory: true)).appendingPathComponent("Recovery.json")
        do {
            let data = try Data(contentsOf: file)
            let saved = try JSONDecoder().decode(SavedState.self, from: data)
            guard saved.version == 1 else { throw FlashError("This recovery file requires a newer version of DesktopFlash.") }
            bookmarks = saved.bookmarks
            sessions = saved.sessions
            for index in bookmarks.indices {
                do {
                    var stale = false
                    let url = try URL(resolvingBookmarkData: bookmarks[index], options: resolutionOptions, relativeTo: nil, bookmarkDataIsStale: &stale)
                    if requiresSecurityScope {
                        guard url.startAccessingSecurityScopedResource() else { throw FlashError("Folder access has expired.") }
                        activeScopes.append(url)
                    }
                    if stale { bookmarks[index] = try url.bookmarkData(options: creationOptions) }
                    guard let root = canonicalDirectory(url) else { throw FlashError("A bookmarked folder is unavailable.") }
                    roots.append(root)
                } catch { unavailable += 1 }
            }
            if bookmarks != saved.bookmarks { try save() }
            try reconcileMoves()
        } catch let error as NSError where error.domain == NSCocoaErrorDomain &&
            [NSFileNoSuchFileError, NSFileReadNoSuchFileError].contains(error.code) && !exists(file) {
            return
        } catch {
            storageError = "Recovery data is unavailable. DesktopFlash has paused changes to protect your history. \(error.localizedDescription)"
        }
    }

    deinit {
        for url in activeScopes { url.stopAccessingSecurityScopedResource() }
    }

    func authorize(_ urls: [URL]) throws -> [URL] {
        try writable()
        var authorized: [URL] = []
        for selected in urls {
            guard let root = canonicalDirectory(selected) else { throw FlashError("Select an available folder.") }
            if !roots.contains(root) {
                let data = try selected.bookmarkData(options: creationOptions)
                var stale = false
                let scoped = try URL(resolvingBookmarkData: data, options: resolutionOptions, relativeTo: nil, bookmarkDataIsStale: &stale)
                let started = requiresSecurityScope && scoped.startAccessingSecurityScopedResource()
                if requiresSecurityScope && !started {
                    throw FlashError("macOS could not save access to this folder. Select it again in the folder picker.")
                }
                bookmarks.append(data)
                do { try save() } catch {
                    bookmarks.removeLast()
                    if started { scoped.stopAccessingSecurityScopedResource() }
                    throw error
                }
                if started { activeScopes.append(scoped) }
                roots.append(root)
            }
            authorized.append(root)
        }
        try reconcileMoves()
        return authorized
    }

    private var creationOptions: URL.BookmarkCreationOptions {
        requiresSecurityScope ? .withSecurityScope : []
    }

    private var resolutionOptions: URL.BookmarkResolutionOptions {
        requiresSecurityScope ? [.withSecurityScope, .withoutUI] : [.withoutUI]
    }

    private func writable() throws {
        if let storageError { throw FlashError(storageError) }
    }

    private func save() throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let data = try JSONEncoder().encode(SavedState(bookmarks: bookmarks, sessions: sessions))
        try data.write(to: file, options: .atomic)
    }

    private func checked(_ url: URL) throws {
        let path = url.path
        guard url.isFileURL, path.hasPrefix("/"),
              !path.split(separator: "/").contains(where: { $0 == "." || $0 == ".." }) else {
            throw FlashError("The operation has an invalid file path.")
        }
        let root = roots.filter {
            let prefix = $0.path.hasSuffix("/") ? $0.path : $0.path + "/"
            return (path == $0.path || path.hasPrefix(prefix)) && canonicalDirectory($0)?.path == $0.path
        }.max { $0.path.count < $1.path.count }
        guard let root else { throw FlashError("Select the original location again to grant access.") }
        var parent = path == root.path ? root : url.deletingLastPathComponent()
        while parent.path != root.path {
            guard isRealDirectory(parent) else { throw FlashError("A parent folder is missing or has been replaced.") }
            parent = parent.deletingLastPathComponent()
        }
    }

    var unresolved: Bool {
        sessions.contains { $0.changes.contains { $0.state == .applying || $0.state == .reverting } }
    }

    private func reconcileMoves() throws {
        var updated = false
        for s in sessions.indices {
            for c in sessions[s].changes.indices {
                var change = sessions[s].changes[c]
                guard change.kind == .move, let source = change.source,
                      (try? checked(change.target)) != nil, (try? checked(source)) != nil else { continue }
                if change.state == .applying, let before = change.before {
                    if !exists(source), let current = try? Fingerprint(change.target), current.sameIdentity(as: before),
                       current.modified == before.modified, current.size == before.size, packageMatches(change, at: change.target) {
                        change.after = current
                        change.state = .applied
                    } else if !exists(change.target), (try? before.matches(Fingerprint(source))) == true {
                        change.state = .failed
                        change.issue = "The interrupted move did not take place."
                    }
                } else if change.state == .reverting, let after = change.after {
                    if !exists(change.target), let current = try? Fingerprint(source), current.sameIdentity(as: after),
                       current.modified == after.modified, current.size == after.size, packageMatches(change, at: source) {
                        change.state = .reverted
                    } else if !exists(source), (try? after.matches(Fingerprint(change.target))) == true {
                        change.state = .applied
                    }
                }
                if change.state != sessions[s].changes[c].state {
                    sessions[s].changes[c] = change
                    updated = true
                }
            }
        }
        if updated { try save() }
    }

    func apply(_ title: String, changes: [Change]) throws -> String {
        try writable()
        let planned = changes.filter { $0.issue == nil }
        guard !planned.isEmpty else { throw FlashError("There are no changes ready to apply.") }
        sessions.insert(Session(title: title, changes: planned), at: 0)
        do { try save() } catch { sessions.removeFirst(); throw error }
        let plannedFolders = Set(planned.filter { $0.kind == .folder }.map { $0.target.path })
        var createdFolders: [String: Fingerprint] = [:]
        var completed = 0
        for index in planned.indices {
            var change = planned[index]
            do {
                let parent = change.target.deletingLastPathComponent()
                for path in [parent.path, change.target.path] where plannedFolders.contains(path) {
                    if path == change.target.path && change.kind == .folder { continue }
                    let location = URL(fileURLWithPath: path)
                    guard let created = createdFolders[path], try Fingerprint(location).sameIdentity(as: created) else {
                        throw FlashError("The folder planned for this change could not be created or was replaced.")
                    }
                }
                if let before = change.parentBefore, try !Fingerprint(parent).sameIdentity(as: before) {
                    throw FlashError("The destination folder was replaced after previewing.")
                }
                try prepare(&change)
            } catch {
                change.state = .failed
                change.issue = error.localizedDescription
                try persist(change, session: 0, index: index)
                continue
            }
            change.state = .applying
            change.startedAt = Date()
            try persist(change, session: 0, index: index)
            do {
                switch change.kind {
                case .move:
                    guard let source = change.source else { throw FlashError("Original path unavailable.") }
                    try exclusiveMove(source, change.target)
                case .folder:
                    guard mkdir(change.target.path, 0o777) == 0 else {
                        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                    }
                case .icon:
                    try setIcon(change.iconAfter, at: change.target)
                    change.installedIcon = try customIcon(at: change.target)
                }
            } catch {
                change.state = change.kind == .icon ? .applying : .failed
                change.issue = error.localizedDescription
                try persist(change, session: 0, index: index)
                continue
            }
            change.after = try? Fingerprint(change.target)
            if let after = change.after {
                if change.kind == .folder { createdFolders[change.target.path] = after }
                change.state = .applied
                completed += 1
            } else {
                change.issue = "DesktopFlash could not verify the resulting item."
            }
            try persist(change, session: 0, index: index)
        }
        return "Applied \(completed) of \(planned.count) changes. Open History for details."
    }

    private func prepare(_ change: inout Change) throws {
        try checked(change.target)
        switch change.kind {
        case .move:
            guard let source = change.source, let before = change.before else { throw FlashError("Original file unavailable.") }
            try checked(source)
            guard try before.matches(Fingerprint(source)), packageMatches(change, at: source) else {
                throw FlashError("The file changed after scanning. Scan again.")
            }
            guard !exists(change.target) else { throw FlashError("The destination is already in use.") }
        case .folder:
            guard !exists(change.target) else { throw FlashError("The destination is already in use.") }
        case .icon:
            guard isRealDirectory(change.target) else { throw FlashError("The folder is no longer available.") }
            let current = try Fingerprint(change.target)
            if let before = change.before, !current.sameIdentity(as: before) {
                throw FlashError("The selected folder was replaced.")
            }
            change.before = current
            change.iconBefore = try customIcon(at: change.target)
        }
    }

    func undo(_ sessionID: UUID, changeID: UUID? = nil) throws -> String {
        try writable()
        guard let session = sessions.firstIndex(where: { $0.id == sessionID }) else { throw FlashError("Session unavailable.") }
        var restored = 0
        var blocked = 0
        for index in sessions[session].changes.indices.reversed() {
            var change = sessions[session].changes[index]
            guard change.state == .applied, changeID == nil || change.id == changeID else { continue }
            do {
                try checked(change.target)
                let current = try Fingerprint(change.target)
                guard let after = change.after, current.sameIdentity(as: after) else { throw FlashError("The resulting item was replaced.") }
                switch change.kind {
                case .move:
                    guard after.matches(current), let source = change.source, packageMatches(change, at: change.target) else {
                        throw FlashError("The file changed since the move.")
                    }
                    try checked(source)
                    guard !exists(source) else { throw FlashError("The original path is occupied.") }
                case .folder:
                    guard try FileManager.default.contentsOfDirectory(atPath: change.target.path).isEmpty else {
                        throw FlashError("The folder still contains items.")
                    }
                case .icon:
                    guard try customIcon(at: change.target) == change.installedIcon else {
                        throw FlashError("The folder icon changed after this session.")
                    }
                }
            } catch {
                change.issue = error.localizedDescription
                try persist(change, session: session, index: index)
                blocked += 1
                continue
            }
            change.state = .reverting
            try persist(change, session: session, index: index)
            do {
                switch change.kind {
                case .move:
                    guard let source = change.source else { throw FlashError("Original path unavailable.") }
                    try exclusiveMove(change.target, source)
                case .folder:
                    guard rmdir(change.target.path) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
                case .icon:
                    try setIcon(change.iconBefore, at: change.target)
                }
                change.state = .reverted
                change.issue = nil
                restored += 1
            } catch {
                change.state = change.kind == .icon ? .reverting : .applied
                change.issue = error.localizedDescription
                blocked += 1
            }
            try persist(change, session: session, index: index)
        }
        return "Restored \(restored) changes. \(blocked) require review."
    }

    private func persist(_ change: Change, session: Int, index: Int) throws {
        let previous = sessions[session].changes[index]
        sessions[session].changes[index] = change
        do { try save() } catch {
            sessions[session].changes[index] = previous
            storageError = "DesktopFlash could not update its recovery file. Reopen the app before making more changes. \(error.localizedDescription)"
            throw FlashError(storageError ?? error.localizedDescription)
        }
    }

    private func packageMatches(_ change: Change, at url: URL) -> Bool {
        guard let signature = change.packageSignature else { return true }
        return (try? Organizer.packageSignature(url, includeMode: change.before?.mode != nil)) == signature
    }

    private func exclusiveMove(_ source: URL, _ destination: URL) throws {
        guard renamex_np(source.path, destination.path, UInt32(RENAME_EXCL)) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }

    private func customIcon(at url: URL) throws -> Data? {
        let marker = url.appendingPathComponent("Icon\r")
        guard exists(marker) else { return nil }
        var info = stat()
        guard lstat(marker.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
            throw FlashError("The folder’s icon resource has an unexpected format.")
        }
        let data = try Data(contentsOf: marker.appendingPathComponent("..namedfork/rsrc"))
        guard !data.isEmpty else { throw FlashError("This folder’s custom icon could not be backed up.") }
        return data
    }

    private func setIcon(_ data: Data?, at url: URL) throws {
        let image: NSImage?
        if let data, let decoded = NSImage(data: data) { image = decoded }
        else if let data {
            try restoreIconResource(data, at: url)
            return
        } else { image = nil }
        guard NSWorkspace.shared.setIcon(image, forFile: url.path, options: []) else {
            throw FlashError("Finder could not update this folder icon.")
        }
    }

    private func restoreIconResource(_ data: Data, at url: URL) throws {
        let placeholder = NSImage(systemSymbolName: "folder.fill", accessibilityDescription: nil)
        guard NSWorkspace.shared.setIcon(placeholder, forFile: url.path, options: []) else {
            throw FlashError("Finder could not prepare the folder icon.")
        }
        try data.write(to: url.appendingPathComponent("Icon\r/..namedfork/rsrc"))
        NSWorkspace.shared.noteFileSystemChanged(url.path)
    }
}
