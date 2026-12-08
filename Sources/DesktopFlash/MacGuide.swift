import SwiftUI
import AppKit

struct MacGuide: View {
    private struct Place: Identifiable {
        let name: String
        let symbol: String
        let path: String
        let finder: String
        let purpose: String
        let tip: String
        var id: String { name }
    }

    private static let places: [Place] = [
        .init(name: "Desktop", symbol: "desktopcomputer", path: "~/Desktop", finder: "Go → Desktop", purpose: "A visible landing spot for files and projects you’re working on now.", tip: "Keep only active work here. Move screenshots into a dated folder when you’re finished."),
        .init(name: "Documents", symbol: "doc.text", path: "~/Documents", finder: "Go → Documents", purpose: "A home for PDFs, reports, notes, spreadsheets, and other long-lived files.", tip: "Group files by project or topic so related work stays together."),
        .init(name: "Downloads", symbol: "arrow.down.circle", path: "~/Downloads", finder: "Go → Downloads", purpose: "Browsers and other apps often save downloaded files here.", tip: "Move files you want to keep into project folders once you’ve reviewed them."),
        .init(name: "Applications", symbol: "app", path: "/Applications", finder: "Go → Applications", purpose: "Installed apps and utilities live here.", tip: "Use Spotlight to launch apps without looking through this folder."),
        .init(name: "Pictures", symbol: "photo", path: "~/Pictures", finder: "Go → Home → Pictures", purpose: "A place for images, photography projects, and the Photos library.", tip: "Keep image exports in their own folders. Manage the Photos library through Photos."),
        .init(name: "Movies", symbol: "film", path: "~/Movies", finder: "Go → Home → Movies", purpose: "Keep video files, exports, and movie projects here.", tip: "Separate raw footage from finished exports for easier browsing."),
        .init(name: "Music", symbol: "music.note", path: "~/Music", finder: "Go → Home → Music", purpose: "A home for music, recordings, and audio projects.", tip: "Use project folders for recordings so source audio stays alongside edits."),
        .init(name: "iCloud Drive", symbol: "icloud", path: "~/Library/Mobile Documents/com~apple~CloudDocs", finder: "Finder sidebar → iCloud Drive", purpose: "Files stored here can sync across devices when iCloud Drive is enabled.", tip: "If Desktop and Documents sync is enabled, changes there may appear on your other devices."),
        .init(name: "Home", symbol: "house", path: "~", finder: "Go → Home", purpose: "Your personal folder contains Desktop, Documents, Downloads, Pictures, Movies, and Music.", tip: "Create project folders here or in Documents for work you want to keep close."),
        .init(name: "External Drives", symbol: "externaldrive", path: "/Volumes", finder: "Finder sidebar → Locations", purpose: "Connected storage appears here and can hold backups, archives, or large media files.", tip: "Eject a drive in Finder before unplugging it.")
    ]

    @State private var selection = Self.places[0]
    @State private var status: String?

    var body: some View {
        heading("My Mac", "Get to know the places Finder uses to keep your files within reach.")
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Self.places) { place in
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) { selection = place; status = nil }
                    } label: {
                        Label(place.name, systemImage: place.symbol)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 7)
                            .padding(.horizontal, 10)
                            .background(selection.id == place.id ? Color.accentColor.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection.id == place.id ? .isSelected : [])
                }
            }
            .frame(width: 166)
            VStack(alignment: .leading, spacing: 15) {
                Image(systemName: selection.symbol).font(.system(size: 36)).foregroundStyle(Color.accentColor)
                Text(selection.name).font(.largeTitle.weight(.semibold))
                Text(selection.purpose)
                Label(selection.finder, systemImage: "arrow.turn.down.right").font(.callout).foregroundStyle(.secondary)
                Label(selection.tip, systemImage: "lightbulb")
                    .font(.callout).foregroundStyle(.secondary).padding(.vertical, 8)
                Button("Open in Finder") { openLocation() }.buttonStyle(.borderedProminent)
                if let status { Text(status).foregroundStyle(.orange) }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 17))
        }
        Divider()
        VStack(alignment: .leading, spacing: 10) {
            Text("Finder shortcuts").font(.title2.weight(.semibold))
            LabeledContent("Search with Spotlight", value: "⌘ Space")
            LabeledContent("Preview a selected file with Quick Look", value: "Space")
            LabeledContent("Go to Folder", value: "⇧ ⌘ G")
            LabeledContent("Create a new folder", value: "⇧ ⌘ N")
            LabeledContent("Show a file’s location and size", value: "⌘ I")
        }
    }

    private func openLocation() {
        let path = NSString(string: selection.path).expandingTildeInPath
        let url = URL(fileURLWithPath: path, isDirectory: true)
        status = NSWorkspace.shared.open(url) ? nil : "Finder couldn’t open this location. Check whether it’s available on this Mac."
    }
}
