import AppKit
import CryptoKit
import UniformTypeIdentifiers

enum Category: String, CaseIterable, Codable, Identifiable {
    case screenshots = "Screenshots", images = "Images", video = "Videos", pdf = "PDFs"
    case documents = "Documents", archives = "Archives", apps = "Applications"
    case audio = "Audio", code = "Code", other = "Miscellaneous", folders = "Folders"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .screenshots: "camera.viewfinder"
        case .images: "photo"
        case .video: "film"
        case .pdf: "doc.richtext"
        case .documents: "doc.text"
        case .archives: "archivebox"
        case .apps: "app.dashed"
        case .audio: "waveform"
        case .code: "chevron.left.forwardslash.chevron.right"
        case .other: "tray"
        case .folders: "folder"
        }
    }

    static func classify(_ url: URL, type: UTType?) -> Category {
        let name = url.lastPathComponent.lowercased()
        let ext = url.pathExtension.lowercased()
        if ["app", "dmg", "pkg", "mpkg"].contains(ext) { return .apps }
        if ["zip", "gz", "tar", "rar", "7z", "bz2", "xz"].contains(ext) || type?.conforms(to: .archive) == true { return .archives }
        if ext == "pdf" { return .pdf }
        if ["swift", "py", "js", "jsx", "ts", "tsx", "html", "css", "rs", "go", "c", "cpp", "sh", "json", "yaml", "sql"].contains(ext) { return .code }
        if ["png", "jpg", "jpeg", "heic", "heif", "gif", "tiff", "tif", "webp", "avif", "bmp", "svg", "raw"].contains(ext) || type?.conforms(to: .image) == true {
            return ["screenshot", "screen shot", "스크린샷"].contains(where: { name.hasPrefix($0) }) ? .screenshots : .images
        }
        if ["mov", "mp4", "m4v", "avi", "mkv", "webm"].contains(ext) || type?.conforms(to: .movie) == true { return .video }
        if ["mp3", "m4a", "wav", "flac", "aiff", "aac", "ogg"].contains(ext) || type?.conforms(to: .audio) == true { return .audio }
        if ["doc", "docx", "pages", "rtf", "md", "txt", "xlsx", "pptx", "numbers", "key", "csv"].contains(ext) || type?.conforms(to: .text) == true { return .documents }
        return .other
    }
}

enum Style: String, CaseIterable, Identifiable {
    case minimal = "Minimal", student = "Student", professional = "Professional"
    case creative = "Creative", developer = "Developer", custom = "Custom"
    var id: String { rawValue }

    var folders: [String] {
        switch self {
        case .minimal: ["Documents", "Media", "Projects", "Archives"]
        case .student: ["Classes", "Assignments", "Notes", "Resources"]
        case .professional: ["Work", "Meetings", "Documents", "Projects"]
        case .creative: ["Design", "Photography", "Video", "Assets"]
        case .developer: ["Projects", "Code", "Documentation", "Resources"]
        case .custom: Category.allCases.filter { $0 != .folders }.map(\.rawValue)
        }
    }

    func destination(for item: DesktopItem, categoryNames: [Category: String], folderNames: [URL: String]) -> String? {
        if item.category == .folders {
            return folderNames[item.url] ?? suggestedGroup(for: item.url.lastPathComponent)
        }
        return categoryNames[item.category] ?? folder(for: item)
    }

    private func suggestedGroup(for name: String) -> String? {
        let groups = [
            ("School", ["class", "classes", "course", "courses", "lecture", "lectures", "homework", "term", "semester", "assignment", "assignments", "school"]),
            ("Work", ["client", "clients", "meeting", "meetings", "invoice", "invoices", "work", "office"]),
            ("Projects", ["project", "projects", "repo", "repos", "prototype", "prototypes", "coding", "code"]),
            ("Photography", ["photo", "photos", "photography", "camera", "shoot", "shoots"]),
            ("Video", ["video", "videos", "footage", "film", "films"]),
            ("Design", ["design", "designs", "illustration", "artwork", "sketches"]),
            ("Archives", ["archive", "archives", "backup", "backups", "archived"])
        ]
        let labels = Set(groups.map { $0.0.lowercased() } + Self.allCases.flatMap(\.folders).map { $0.lowercased() })
        guard !labels.contains(name.lowercased()) else { return nil }
        let words = Set(name.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        let matches = groups.filter { !words.isDisjoint(with: $0.1) }
        guard matches.count == 1, let group = matches.first?.0 else { return nil }
        switch (self, group) {
        case (.student, "School"): return "Classes"
        case (.minimal, "Photography"), (.minimal, "Video"): return "Media"
        default: return group
        }
    }

    private func folder(for file: DesktopItem) -> String {
        let name = file.url.deletingPathExtension().lastPathComponent.lowercased()
        return switch self {
        case .minimal:
            switch file.category {
            case .images, .screenshots, .video, .audio: "Media"
            case .code: "Projects"
            case .apps, .archives: "Archives"
            case .documents, .pdf: "Documents"
            case .other, .folders: "Miscellaneous"
            }
        case .student:
            if name.contains("assignment") || name.contains("homework") { "Assignments" }
            else if name.contains("class") || name.contains("lecture") { "Classes" }
            else if file.category == .documents { "Notes" }
            else { "Resources" }
        case .professional:
            if name.contains("meeting") { "Meetings" }
            else if name.contains("project") || file.category == .code { "Projects" }
            else if [.pdf, .documents].contains(file.category) { "Documents" }
            else { "Work" }
        case .creative:
            switch file.category {
            case .images: "Photography"
            case .screenshots, .documents, .pdf: "Design"
            case .video: "Video"
            default: "Assets"
            }
        case .developer:
            if name.contains("project") { "Projects" }
            else if file.category == .code { "Code" }
            else if [.documents, .pdf].contains(file.category) { "Documentation" }
            else { "Resources" }
        case .custom: file.category.rawValue
        }
    }
}

struct DesktopItem: Identifiable, Sendable {
    let url: URL
    let root: URL
    let category: Category
    let fingerprint: Fingerprint
    let packageSignature: Data?
    var id: URL { url }
}

struct Fingerprint: Codable, Equatable, Sendable {
    let device: Int32
    let inode: UInt64
    let size: Int64
    let mode: mode_t?
    let created: Timestamp?
    let modified: Timestamp
    let changed: Timestamp

    struct Timestamp: Codable, Equatable, Sendable {
        let seconds: Int
        let nanos: Int

        init(_ value: timespec) {
            seconds = value.tv_sec
            nanos = value.tv_nsec
        }
    }

    init(_ url: URL, includeMode: Bool = true) throws {
        var info = stat()
        guard lstat(url.path, &info) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        device = info.st_dev
        inode = info.st_ino
        size = info.st_size
        mode = includeMode ? info.st_mode & S_IFMT : nil
        created = Timestamp(info.st_birthtimespec)
        modified = Timestamp(info.st_mtimespec)
        changed = Timestamp(info.st_ctimespec)
    }

    func sameIdentity(as other: Self) -> Bool {
        device == other.device && inode == other.inode &&
            (created == nil || other.created == nil || created == other.created)
    }

    func matches(_ current: Self) -> Bool {
        sameIdentity(as: current) && size == current.size && modified == current.modified &&
            changed == current.changed && (mode == nil || mode == current.mode)
    }
}

enum Organizer {
    private static let packageExtensions: Set<String> = ["app", "bundle", "framework", "plugin", "pages", "numbers", "key",
                                                         "photoslibrary", "fcpbundle", "band", "logicx", "rtfd", "playground"]

    private static func isPackage(_ url: URL) -> Bool {
        packageExtensions.contains(url.pathExtension.lowercased()) ||
            (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) == true
    }

    static func scan(_ roots: [URL], includeFolders: Bool = false) throws -> [DesktopItem] {
        var items: [DesktopItem] = []
        for root in Set(roots) {
            guard isRealDirectory(root), canonicalDirectory(root)?.path == root.path else {
                throw FlashError("The selected folder is unavailable or has been replaced.")
            }
            let urls = try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
            for url in urls {
                let fingerprint = try Fingerprint(url)
                let isDirectory = fingerprint.mode == S_IFDIR
                guard isDirectory || fingerprint.mode == S_IFREG else { continue }
                let ext = url.pathExtension
                if isDirectory && !isPackage(url) {
                    if includeFolders {
                        items.append(DesktopItem(url: url, root: root, category: .folders, fingerprint: fingerprint, packageSignature: nil))
                    }
                    continue
                }
                let type = UTType(filenameExtension: ext) ?? (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType)
                let category = Category.classify(url, type: type)
                items.append(DesktopItem(url: url, root: root, category: category, fingerprint: fingerprint,
                                         packageSignature: isDirectory ? try packageSignature(url) : nil))
            }
        }
        return items.sorted { $0.url.path.localizedStandardCompare($1.url.path) == .orderedAscending }
    }

    static func packageSignature(_ url: URL, includeMode: Bool = true) throws -> Data {
        struct Entry: Encodable {
            let path: String
            let fingerprint: Fingerprint
        }

        var failure: Error?
        guard let descendants = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, errorHandler: { _, error in
            failure = error
            return false
        }) else { throw FlashError("The folder contents could not be checked.") }
        let urls = descendants.compactMap { $0 as? URL }.sorted { $0.path < $1.path }
        if let failure { throw failure }
        var hasher = SHA256()
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        for child in urls {
            let relative = String(child.path.dropFirst(url.path.count))
            hasher.update(data: try encoder.encode(Entry(path: relative, fingerprint: Fingerprint(child, includeMode: includeMode))))
        }
        return Data(hasher.finalize())
    }

    static func validFolderName(_ name: String) -> Bool {
        !name.isEmpty && !name.hasPrefix(".") && !name.contains("/") && !name.contains(":") && !name.contains("\0")
    }

    static func destinations(
        items: [DesktopItem], style: Style, names: [Category: String], filenames: [URL: String] = [:],
        folderNames: [URL: String] = [:], protectedRoots: [URL] = []
    ) throws -> [Change] {
        let proposed = items.compactMap { item -> (item: DesktopItem, name: String)? in
            guard let name = style.destination(for: item, categoryNames: names, folderNames: folderNames) else { return nil }
            return (item, name)
        }
        let destinationKeys = Set(proposed.map { pathKey($0.item.root.appendingPathComponent($0.name)) })
        let protectedPaths = protectedRoots.map(pathKey)
        var changes: [Change] = []
        var directories: [String: URL] = [:]
        var reserved: Set<String> = []
        for (item, name) in proposed {
            guard validFolderName(name) else { throw FlashError("Enter a valid folder name for \(item.category.rawValue).") }
            let directoryKey = pathKey(item.root.appendingPathComponent(name))
            let directory = directories[directoryKey] ?? item.root.appendingPathComponent(name, isDirectory: true)
            if !exists(directory), directories[directoryKey] == nil { changes.append(.folder(directory)) }
            directories[directoryKey] = directory
            let filename = filenames[item.url] ?? item.url.lastPathComponent
            if filenames[item.url] != nil, !validFolderName(filename) {
                throw FlashError("Enter a valid name for \(item.url.lastPathComponent).")
            }
            let target = directory.appendingPathComponent(filename, isDirectory: item.fingerprint.mode == S_IFDIR)
            let key = pathKey(target)
            let sourceKey = pathKey(item.url)
            var change = Change(kind: .move, source: item.url, target: target, before: item.fingerprint, packageSignature: item.packageSignature)
            if item.category == .folders && destinationKeys.contains(sourceKey) {
                change.issue = "This folder is a destination in the plan. Choose a different destination to keep both moves."
            } else if item.category == .folders && protectedPaths.contains(where: { $0 == sourceKey || $0.hasPrefix(sourceKey + "/") }) {
                change.issue = "This folder contains a location you selected. Organize that location separately."
            } else if exists(directory) && (!isRealDirectory(directory) || isPackage(directory)) {
                change.issue = "The destination is occupied by a file, alias, or package."
            } else if exists(target) || !reserved.insert(key).inserted {
                change.issue = "Name conflict. Choose a different destination folder."
            } else if item.category == .folders {
                do {
                    guard try item.fingerprint.matches(Fingerprint(item.url)) else {
                        throw FlashError("The folder changed after scanning. Scan again.")
                    }
                    change.packageSignature = try packageSignature(item.url)
                } catch { change.issue = error.localizedDescription }
            }
            if change.issue == nil && isRealDirectory(directory) { change.parentBefore = try Fingerprint(directory) }
            changes.append(change)
        }
        let usableDirectories = Set(changes.filter { $0.kind == .move && $0.issue == nil }.map { $0.target.deletingLastPathComponent().path })
        return changes.filter { $0.kind != .folder || usableDirectories.contains($0.target.path) }
    }

    private static func pathKey(_ url: URL) -> String {
        url.path.precomposedStringWithCanonicalMapping.lowercased()
    }
}

struct FlashError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

func exists(_ url: URL) -> Bool {
    var info = stat()
    if lstat(url.path, &info) == 0 { return true }
    return errno != ENOENT && errno != ENOTDIR
}

func isRealDirectory(_ url: URL) -> Bool {
    var info = stat()
    return lstat(url.path, &info) == 0 && info.st_mode & S_IFMT == S_IFDIR
}

func canonicalDirectory(_ url: URL) -> URL? {
    guard let path = realpath(url.path, nil) else { return nil }
    defer { free(path) }
    let physical = URL(fileURLWithPath: String(cString: path), isDirectory: true)
    return isRealDirectory(physical) ? physical : nil
}
