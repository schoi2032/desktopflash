import SwiftUI
import AppKit
import UniformTypeIdentifiers

private struct FolderLook: Identifiable, Hashable {
    let name: String
    let color: NSColor
    let mark: String
    var id: String { name }

    static let gallery: [Self] = [
        .init(name: "Mint", color: .systemGreen, mark: "sparkle"),
        .init(name: "Sky", color: .systemBlue, mark: "cloud.fill"),
        .init(name: "Iris", color: .systemPurple, mark: "moon.stars.fill"),
        .init(name: "Peach", color: .systemOrange, mark: "sun.max.fill"),
        .init(name: "Rose", color: .systemPink, mark: "heart.fill"),
        .init(name: "Slate", color: .systemGray, mark: "star.fill")
    ]

    func image(symbol: String? = nil, emoji: String = "") -> NSImage {
        let size = NSSize(width: 256, height: 256)
        return NSImage(size: size, flipped: false) { _ in
            let tab = NSBezierPath(roundedRect: NSRect(x: 16, y: 79, width: 114, height: 126), xRadius: 18, yRadius: 18)
            (color.blended(withFraction: 0.2, of: .black) ?? color).setFill()
            tab.fill()
            let body = NSBezierPath(roundedRect: NSRect(x: 16, y: 47, width: 224, height: 136), xRadius: 20, yRadius: 20)
            color.setFill()
            body.fill()
            let selectedSymbol = symbol ?? mark
            if emoji.isEmpty, !selectedSymbol.isEmpty {
                let config = NSImage.SymbolConfiguration(pointSize: 51, weight: .semibold)
                    .applying(.init(paletteColors: [.white]))
                NSImage(systemSymbolName: selectedSymbol, accessibilityDescription: nil)?
                    .withSymbolConfiguration(config)?
                    .draw(in: NSRect(x: 100, y: 88, width: 56, height: 56))
            } else if !emoji.isEmpty {
                let str = NSAttributedString(string: emoji, attributes: [.font: NSFont.systemFont(ofSize: 50)])
                let bounds = str.size()
                str.draw(at: NSPoint(x: (256 - bounds.width) / 2, y: 115 - bounds.height / 2))
            }
            return true
        }
    }

    func data(symbol: String? = nil, emoji: String = "") -> Data? { iconPNG(image(symbol: symbol, emoji: emoji)) }
}

private func iconPNG(_ image: NSImage) -> Data? {
    guard image.size.width > 0, image.size.height > 0 else { return nil }
    let canvas = NSImage(size: NSSize(width: 256, height: 256), flipped: false) { _ in
        let ratio = 256 / max(image.size.width, image.size.height)
        let width = image.size.width * ratio
        let height = image.size.height * ratio
        image.draw(in: NSRect(x: (256 - width) / 2, y: (256 - height) / 2, width: width, height: height))
        return true
    }
    guard let tiff = canvas.tiffRepresentation else { return nil }
    return NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
}

struct IconStudio: View {
    private struct SymbolChoice: Identifiable {
        let name: String
        let icon: String
        var id: String { icon }
    }

    private static let symbols: [SymbolChoice] = [
        .init(name: "Plain", icon: ""), .init(name: "Sparkle", icon: "sparkle"),
        .init(name: "Star", icon: "star.fill"), .init(name: "Heart", icon: "heart.fill"),
        .init(name: "School", icon: "graduationcap.fill"), .init(name: "Books", icon: "books.vertical.fill"),
        .init(name: "Work", icon: "briefcase.fill"), .init(name: "Code", icon: "chevron.left.forwardslash.chevron.right"),
        .init(name: "Photos", icon: "camera.fill"), .init(name: "Video", icon: "film"),
        .init(name: "Music", icon: "music.note"), .init(name: "Design", icon: "paintbrush.fill"),
        .init(name: "Archive", icon: "archivebox.fill"), .init(name: "Travel", icon: "airplane"),
        .init(name: "Home", icon: "house.fill"), .init(name: "Games", icon: "gamecontroller.fill"),
        .init(name: "Documents", icon: "doc.text.fill"), .init(name: "Cloud", icon: "cloud.fill"),
        .init(name: "Moon", icon: "moon.stars.fill"), .init(name: "Sun", icon: "sun.max.fill")
    ]
    let choose: () -> [URL]
    let onPreview: ([Change]) -> Void
    @State private var folders: [URL] = []
    @State private var query = ""
    @State private var look = FolderLook.gallery[0]
    @State private var symbol = "sparkle"
    @State private var emoji = ""
    @State private var imported: Data?
    @State private var error: String?

    var body: some View {
        heading("Customize", "Give your folders a color, a symbol, or an image of your own.")
        HStack {
            Button("Choose Folders…") {
                let selection = choose()
                if !selection.isEmpty { folders = selection }
            }
            Text(folders.isEmpty ? "Select one or more folders" : folders.map(\.lastPathComponent).joined(separator: ", "))
                .foregroundStyle(.secondary).lineLimit(1)
        }
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 18) {
                palette
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 12) {
                Text("Preview").font(.headline)
                Image(nsImage: imported.flatMap(NSImage.init(data:)) ?? look.image(symbol: symbol, emoji: String(emoji.prefix(2))))
                    .resizable().scaledToFit().frame(width: 124, height: 124)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Folder icon preview")
                TextField("Optional emoji", text: $emoji).textFieldStyle(.roundedBorder)
                    .onChange(of: emoji) { _, _ in imported = nil }
                Button("Import Image…") { importImage() }
                if let error { Text(error).foregroundStyle(.orange).font(.caption) }
                Button("Review Icon Changes") { preview(reset: false) }
                    .buttonStyle(.borderedProminent)
                    .disabled(folders.isEmpty)
                Button("Review Reset") { preview(reset: true) }.disabled(folders.isEmpty)
            }
            .padding(16)
            .frame(width: 194, alignment: .leading)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    @ViewBuilder
    private var palette: some View {
        Text("Folder color").font(.headline)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 12)], spacing: 12) {
            ForEach(FolderLook.gallery) { option in
                Button {
                    look = option
                    imported = nil
                } label: {
                    VStack(spacing: 2) {
                        Image(nsImage: option.image(symbol: "")).resizable().scaledToFit().frame(height: 47).accessibilityHidden(true)
                        Text(option.name).font(.callout.weight(.medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 10)
                    .background(option == look && imported == nil ? Color.accentColor.opacity(0.15) : Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(option == look && imported == nil ? .isSelected : [])
            }
        }
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Symbol").font(.headline)
                Spacer()
                TextField("Search symbols", text: $query).textFieldStyle(.roundedBorder).frame(width: 180)
            }
            let choices = Self.symbols.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
            if choices.isEmpty {
                Text("No matching symbols").foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 66), spacing: 8)], spacing: 8) {
                ForEach(choices) { choice in
                    let selected = imported == nil && emoji.isEmpty && symbol == choice.icon
                    Button {
                        symbol = choice.icon
                        emoji = ""
                        imported = nil
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: choice.icon.isEmpty ? "folder" : choice.icon)
                                .font(.system(size: 17))
                                .accessibilityHidden(true)
                            Text(choice.name).font(.caption).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
        }
    }

    private func importImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let image = NSImage(contentsOf: url), let data = iconPNG(image) else {
            error = "Choose an image that macOS can open."
            return
        }
        error = nil
        imported = data
    }

    private func preview(reset: Bool) {
        let data = reset ? nil : (imported ?? look.data(symbol: symbol, emoji: String(emoji.prefix(2))))
        guard reset || data != nil else { error = "The selected icon could not be rendered."; return }
        var changes: [Change] = []
        for folder in folders {
            guard let before = try? Fingerprint(folder), isRealDirectory(folder) else {
                error = "A selected folder is unavailable. Choose it again."
                return
            }
            changes.append(Change(kind: .icon, target: folder, before: before, iconAfter: data))
        }
        error = nil
        onPreview(changes)
    }
}

struct WorkspaceStudio: View {
    private struct Entry: Identifiable {
        var id = UUID()
        var name: String
        var look: FolderLook?
    }

    let choose: () -> URL?
    let onPreview: ([Change]) -> Void
    @State private var base: URL?
    @State private var name = "My Workspace"
    @State private var style = Style.professional
    @State private var entries = Style.professional.folders.map { Entry(name: $0) }
    @State private var error: String?
    @AppStorage("customWorkspaceFolders") private var savedFolders = Data()

    var body: some View {
        heading("Workspace", "Build a folder structure for school, work, personal files, or a new project.")
        HStack {
            Picker("Template", selection: $style) {
                ForEach(Style.allCases) { Text($0.rawValue).tag($0) }
            }
            .onChange(of: style) { _, value in
                let names: [String]
                if value == .custom {
                    names = (try? JSONDecoder().decode([String].self, from: savedFolders)) ?? ["Personal", "Planning", "Reference"]
                } else { names = value.folders }
                entries = names.map { Entry(name: $0) }
            }
            Spacer()
            Button("Choose Location…") {
                if let location = choose() { base = location }
            }
        }
        if let base { Label(base.path, systemImage: "folder").font(.callout).foregroundStyle(.secondary) }
        TextField("Workspace name", text: $name).textFieldStyle(.roundedBorder)
        VStack(alignment: .leading, spacing: 10) {
            Label(name.isEmpty ? "Workspace" : name, systemImage: "folder.fill").font(.headline)
            ForEach($entries) { $entry in
                HStack {
                    Image(systemName: "folder").foregroundStyle(.secondary)
                    TextField("Folder name", text: $entry.name).textFieldStyle(.roundedBorder)
                    Picker("Icon", selection: $entry.look) {
                        Text("Default").tag(Optional<FolderLook>.none)
                        ForEach(FolderLook.gallery) { Text($0.name).tag(Optional($0)) }
                    }
                    .labelsHidden().frame(width: 105)
                    Button {
                        let id = entry.id
                        entries.removeAll { $0.id == id }
                    } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove \(entry.name)")
                }
                .padding(.leading, 20)
            }
            Button { entries.append(Entry(name: "")) } label: {
                Label("Add Folder", systemImage: "plus")
            }
        }
        if let error { Text(error).foregroundStyle(.orange) }
        HStack {
            Button("Save as Custom Template") {
                let names = entries.map { trimmed($0.name) }
                guard validate(names) else { return }
                savedFolders = (try? JSONEncoder().encode(names)) ?? Data()
                error = nil
            }
            Spacer()
            Button("Review Workspace") { preview() }
                .buttonStyle(.borderedProminent)
                .disabled(base == nil)
        }
    }

    private func trimmed(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func validate(_ names: [String]) -> Bool {
        guard names.allSatisfy(Organizer.validFolderName) else {
            error = "Enter a valid name for every folder."
            return false
        }
        guard Set(names.map { $0.precomposedStringWithCanonicalMapping.lowercased() }).count == names.count else {
            error = "Each folder in the workspace needs a unique name."
            return false
        }
        return true
    }

    private func preview() {
        guard let base else { return }
        guard validate([trimmed(name)]), validate(entries.map { trimmed($0.name) }) else { return }
        let root = base.appendingPathComponent(trimmed(name), isDirectory: true)
        guard !exists(root) else {
            error = "A folder or file already uses this workspace name at the selected location."
            return
        }
        var changes: [Change] = [.folder(root)]
        for entry in entries {
            let url = root.appendingPathComponent(trimmed(entry.name), isDirectory: true)
            changes.append(.folder(url))
            if let look = entry.look {
                guard let data = look.data() else { error = "Could not render \(look.name)."; return }
                changes.append(Change(kind: .icon, target: url, iconAfter: data))
            }
        }
        error = nil
        onPreview(changes)
    }
}
