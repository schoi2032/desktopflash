import SwiftUI
import AppKit
import UniformTypeIdentifiers
import UserNotifications
#if canImport(Sparkle)
import Sparkle
#endif

private let mint = Color(red: 0.21, green: 0.66, blue: 0.48)
private let ink = Color(red: 0.08, green: 0.23, blue: 0.19)
private let mist = Color(red: 0.86, green: 0.95, blue: 0.89)

enum SectionPage: String, CaseIterable, Identifiable {
    case home = "Home", organize = "Organize", customize = "Customize"
    case mac = "My Mac", workspace = "Workspace", history = "History"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .home: "house"
        case .organize: "square.grid.2x2"
        case .customize: "paintbrush"
        case .mac: "macbook"
        case .workspace: "folder.badge.plus"
        case .history: "clock.arrow.circlepath"
        }
    }
}

@MainActor
private final class AppUpdates: ObservableObject {
    @Published private(set) var canCheck = false

    #if canImport(Sparkle)
    private var controller: SPUStandardUpdaterController?
    private var observation: NSKeyValueObservation?

    init() {
        guard Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") is String else { return }
        let updater = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        controller = updater
        observation = updater.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] _, change in
            let enabled = change.newValue ?? false
            Task { @MainActor in self?.canCheck = enabled }
        }
    }
    #endif

    func check() {
        #if canImport(Sparkle)
        controller?.checkForUpdates(nil)
        #endif
    }
}

@main
struct DesktopFlashApp: App {
    @StateObject private var journal = Journal()
    @StateObject private var updates = AppUpdates()
    @AppStorage("completionNotifications") private var notifications = false

    var body: some Scene {
        Window("DesktopFlash", id: "main") {
            MainView(journal: journal)
                .frame(minWidth: 860, minHeight: 620)
                .tint(mint)
        }
        .defaultSize(width: 1080, height: 740)
        Settings {
            Form {
                LabeledContent("Application", value: "DesktopFlash")
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.3.0")
                checkForUpdates
                Toggle("Notify when changes finish", isOn: $notifications)
                    .disabled(Bundle.main.bundleIdentifier == nil)
                    .onChange(of: notifications) { _, enabled in
                        if enabled {
                            Task {
                                notifications = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])) == true
                            }
                        }
                    }
                Section("Privacy") {
                    Text("DesktopFlash works locally. Choose folders in Finder’s folder picker to grant access.")
                    Button("Show Recovery Folder") {
                        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                        let location = support.appendingPathComponent("DesktopFlash")
                        NSWorkspace.shared.open(exists(location) ? location : support)
                    }
                }
            }
            .formStyle(.grouped)
            .frame(width: 450, height: 280)
        }
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About DesktopFlash") {
                    NSApplication.shared.orderFrontStandardAboutPanel(options: [
                        .applicationName: "DesktopFlash",
                        .credits: NSAttributedString(string: "Give your Mac a fresh start.")
                    ])
                }
                checkForUpdates
            }
            CommandGroup(replacing: .newItem) {}
        }
    }

    private var checkForUpdates: some View {
        Button("Check for Updates…") { updates.check() }
            .disabled(!updates.canCheck)
    }
}

private struct Proposal: Identifiable {
    var id = UUID()
    let title: String
    let changes: [Change]
}

struct MainView: View {
    @ObservedObject var journal: Journal
    @AppStorage("onboardingComplete") private var onboardingComplete = false
    @AppStorage("completionNotifications") private var notifications = false
    @State private var page: SectionPage? = .home
    @State private var step = 0
    @State private var roots: [URL] = []
    @State private var items: [DesktopItem] = []
    @State private var excluded: Set<URL> = []
    @State private var style: Style = .minimal
    @State private var overrides: [Category: String] = [:]
    @State private var category: Category?
    @State private var query = ""
    @State private var scanning = false
    @State private var preparingReview = false
    @State private var includeFolders = false
    @State private var folderDestinations: [URL: String] = [:]
    @State private var choosingDestination: DesktopItem?
    @State private var destinationName = ""
    @State private var scanned = false
    @State private var editingNames = false
    @State private var renaming: DesktopItem?
    @State private var filename = ""
    @State private var filenames: [URL: String] = [:]
    @State private var newestFirst = false
    @State private var proposal: Proposal?
    @State private var message: String?
    @State private var confirmation: (() -> Void)?
    @State private var confirmingUndo = false

    var body: some View {
        NavigationSplitView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 10) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(mist)
                        .frame(width: 36, height: 36)
                        .background(ink, in: RoundedRectangle(cornerRadius: 11))
                    Text("DesktopFlash").font(.system(size: 16, weight: .semibold))
                }
                .padding(.horizontal, 16)
                .padding(.top, 25)
                List(selection: $page) {
                    ForEach(SectionPage.allCases) { entry in
                        Label(entry.rawValue, systemImage: entry.symbol)
                            .padding(.vertical, 5)
                            .tag(entry)
                    }
                }
                .listStyle(.sidebar)
                Spacer()
                SettingsLink {
                    Label("Settings", systemImage: "gearshape").font(.callout)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .padding(20)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 198, max: 224)
        } detail: {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    if let error = journal.storageError { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                    switch page ?? .home {
                    case .home: home
                    case .organize: organize
                    case .customize: IconStudio { chooseFolders() } onPreview: { stage("Folder appearance", $0) }
                    case .mac: MacGuide()
                    case .workspace: WorkspaceStudio { chooseFolders(multiple: false).first } onPreview: { stage("Create workspace", $0) }
                    case .history: history
                    }
                }
                .frame(maxWidth: 940, alignment: .leading)
                .padding(36)
                .frame(maxWidth: .infinity)
            }
            .background(Color(nsColor: .windowBackgroundColor))
            .navigationTitle((page ?? .home).rawValue)
            .toolbar {
                ToolbarItem {
                    Button { page = .organize; pickScan() } label: { Label("Scan Folders", systemImage: "viewfinder") }
                        .keyboardShortcut("o")
                        .help("Choose folders to scan")
                        .disabled(scanning || preparingReview)
                }
            }
        }
        .sheet(isPresented: Binding(get: { !onboardingComplete }, set: { if !$0 { onboardingComplete = true } })) {
            onboarding
                .interactiveDismissDisabled()
        }
        .sheet(item: $proposal) { proposal in
            ReviewView(proposal: proposal) {
                self.proposal = nil
            } onApply: {
                self.proposal = nil
                apply(proposal)
            }
        }
        .alert("DesktopFlash", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: { Text(message ?? "") }
        .confirmationDialog("Restore these changes?", isPresented: $confirmingUndo) {
            Button("Restore") { confirmation?(); confirmation = nil }
            Button("Cancel", role: .cancel) { confirmation = nil }
        } message: {
            Text("DesktopFlash checks each original location and skips items it can’t safely restore.")
        }
    }

    private var home: some View {
        Group {
            VStack(alignment: .leading, spacing: 6) {
                Text("Home").font(.system(size: 35, weight: .semibold))
                Text("A little order makes room for what’s next.").foregroundStyle(.secondary)
            }
            HStack {
                VStack(alignment: .leading, spacing: 14) {
                    Label("DesktopFlash", systemImage: "bolt.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(ink.opacity(0.74))
                    Text("Give your Mac\na fresh start.")
                        .font(.system(size: 40, weight: .semibold))
                        .tracking(-1.8)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Choose a folder and see where your files could go.").font(.callout)
                    Button { page = .organize; pickScan() } label: {
                        Label("Start a cleanup", systemImage: "arrow.right").padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(ink)
                    .foregroundStyle(.white)
                    .disabled(scanning)
                }
                Spacer(minLength: 12)
                ZStack {
                    Circle().fill(.white.opacity(0.49)).frame(width: 182)
                    Image(systemName: "folder.fill")
                        .font(.system(size: 106, weight: .light))
                        .foregroundStyle(mint)
                        .rotationEffect(.degrees(-12))
                        .shadow(color: ink.opacity(0.16), radius: 16, y: 10)
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 37, weight: .medium))
                        .foregroundStyle(.white)
                        .offset(x: 3, y: 4)
                    Image(systemName: "sparkle").font(.system(size: 27)).offset(x: 74, y: -52)
                    Image(systemName: "sparkle").font(.system(size: 14)).offset(x: -78, y: 59)
                }
                .frame(width: 208, height: 210)
                .accessibilityHidden(true)
            }
            .padding(28)
            .foregroundStyle(ink)
            .background(mist, in: RoundedRectangle(cornerRadius: 25))
            VStack(alignment: .leading, spacing: 13) {
                Text("Folder overview").font(.title2.weight(.semibold))
                if scanned {
                    Text("\(items.count) items across \(roots.count) selected locations").foregroundStyle(.secondary)
                    FlowCategories(items: items, selected: $category) { page = .organize }
                } else {
                    Label("Scan a folder to see what’s inside.", systemImage: "folder")
                        .foregroundStyle(.secondary)
                }
                if let url = roots.first, let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeTotalCapacityKey]),
                   let available = values.volumeAvailableCapacity, let total = values.volumeTotalCapacity, total > 0 {
                    ProgressView(value: Double(max(0, total - available)), total: Double(total)) {
                        Text("\(ByteCountFormatter.string(fromByteCount: Int64(available), countStyle: .file)) available on \(url.lastPathComponent)’s volume")
                            .font(.caption)
                    }
                }
            }
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                Text("Recent activity").font(.title2.weight(.semibold))
                if let session = journal.sessions.first {
                    HStack {
                        Label(session.title, systemImage: "clock")
                        Spacer()
                        Button("View History") { page = .history }
                    }
                } else {
                    Text("Changes you approve will appear here.").foregroundStyle(.secondary)
                }
                Button { page = .workspace } label: {
                    Label("Set up folders for your next project", systemImage: "folder.badge.plus")
                }
                .buttonStyle(.link)
            }
        }
    }

    private var filtered: [DesktopItem] {
        let matches = items.filter {
            (category == nil || category == $0.category) &&
            (query.isEmpty || $0.url.lastPathComponent.localizedCaseInsensitiveContains(query))
        }
        if newestFirst {
            return matches.sorted {
                let lhs = $0.fingerprint.modified
                let rhs = $1.fingerprint.modified
                return lhs.seconds == rhs.seconds ? lhs.nanos > rhs.nanos : lhs.seconds > rhs.seconds
            }
        }
        return matches
    }

    private func destination(for item: DesktopItem) -> String? {
        style.destination(for: item, categoryNames: overrides, folderNames: folderDestinations)
    }

    private var includedItems: [DesktopItem] {
        items.filter { !excluded.contains($0.url) && destination(for: $0) != nil }
    }

    private var organize: some View {
        Group {
            heading("Organize", "Scan a location, choose a style, and review each proposed move.")
            HStack {
                Button("Choose Folders…") { pickScan() }.disabled(scanning)
                if !roots.isEmpty {
                    Button("Rescan") { scan(roots) }.disabled(scanning)
                    Text(roots.map(\.lastPathComponent).joined(separator: ", ")).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if scanning { ProgressView().controlSize(.small).accessibilityLabel("Scanning folders") }
            }
            Toggle("Include existing folders", isOn: $includeFolders)
                .help("Suggest a location for each recognizable folder and move it with its contents.")
                .disabled(scanning || preparingReview)
                .onChange(of: includeFolders) { _, _ in
                    if !roots.isEmpty { scan(roots) }
                }
            if !scanned && !scanning && !journal.roots.isEmpty {
                Button("Scan Previously Selected Folders") { scan(journal.roots) }
            }
            if scanning {
                ContentUnavailableView("Scanning folders", systemImage: "viewfinder")
            } else if items.isEmpty {
                ContentUnavailableView(scanned ? "Everything is tucked away" : "Choose a folder to get started",
                                       systemImage: scanned ? "checkmark.circle" : "folder.badge.magnifyingglass",
                                       description: Text(scanned ? "There are no items to organize in the selected folders." : "Desktop, Downloads, or any folder you select in Finder."))
            } else {
                HStack {
                    stylePicker
                    Button("Edit Destinations…") { editingNames = true }
                    Spacer()
                    if preparingReview { ProgressView().controlSize(.small).accessibilityLabel("Checking folder contents") }
                    Button("Review \(includedItems.count) Moves") { previewOrganization() }
                        .buttonStyle(.borderedProminent)
                        .disabled(includedItems.isEmpty || preparingReview)
                }
                FlowCategories(items: items, selected: $category) {}
                HStack {
                    TextField("Search files and folders", text: $query).textFieldStyle(.roundedBorder)
                    Picker("Sort", selection: $newestFirst) {
                        Text("Name").tag(false)
                        Text("Last Modified").tag(true)
                    }
                    .fixedSize()
                }
                if filtered.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(filtered) { item in
                            HStack(spacing: 10) {
                                Toggle(isOn: Binding(get: { !excluded.contains(item.url) && destination(for: item) != nil }, set: {
                                    if $0 { excluded.remove(item.url) } else { excluded.insert(item.url) }
                                })) {
                                    Label(item.url.lastPathComponent, systemImage: item.category.symbol).lineLimit(1)
                                }
                                .toggleStyle(.checkbox)
                                .disabled(destination(for: item) == nil)
                                Spacer()
                                if let name = filenames[item.url] {
                                    Text(name).font(.caption).foregroundStyle(Color.accentColor).lineLimit(1)
                                }
                                if item.category == .folders {
                                    Button(destination(for: item) ?? "Choose Destination…") { editDestination(item) }
                                        .help("Choose a destination group for this folder")
                                } else {
                                    Text(destination(for: item) ?? "").foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            .padding(.vertical, 9)
                            .contextMenu {
                                Button("Rename in Plan…") {
                                    filename = filenames[item.url] ?? item.url.lastPathComponent
                                    renaming = item
                                }
                                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
                            }
                            Divider()
                        }
                    }
                }
            }
        }
        .disabled(preparingReview)
        .sheet(item: $choosingDestination) { item in
            VStack(alignment: .leading, spacing: 16) {
                heading("Choose a destination", "DesktopFlash will move \(item.url.lastPathComponent) into this folder inside \(item.root.lastPathComponent).")
                TextField("Destination folder name", text: $destinationName).textFieldStyle(.roundedBorder)
                HStack {
                    Button("Use Suggestion") {
                        folderDestinations.removeValue(forKey: item.url)
                        choosingDestination = nil
                    }
                    Spacer()
                    Button("Cancel") { choosingDestination = nil }.keyboardShortcut(.cancelAction)
                    Button("Save") {
                        folderDestinations[item.url] = destinationName.trimmingCharacters(in: .whitespacesAndNewlines)
                        excluded.remove(item.url)
                        choosingDestination = nil
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!Organizer.validFolderName(destinationName.trimmingCharacters(in: .whitespacesAndNewlines)))
                }
            }
            .padding(24)
            .frame(width: 510)
        }
        .sheet(item: $renaming) { item in
            VStack(alignment: .leading, spacing: 16) {
                heading("Rename in Plan", "The new filename takes effect when you approve the cleanup.")
                TextField("Filename, including extension", text: $filename).textFieldStyle(.roundedBorder)
                HStack {
                    Button("Use Original Name") {
                        filenames.removeValue(forKey: item.url)
                        renaming = nil
                    }
                    Spacer()
                    Button("Cancel") { renaming = nil }.keyboardShortcut(.cancelAction)
                    Button("Save") {
                        filenames[item.url] = filename
                        renaming = nil
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!Organizer.validFolderName(filename))
                }
            }
            .padding(24)
            .frame(width: 510)
        }
        .sheet(isPresented: $editingNames) {
            VStack(alignment: .leading, spacing: 18) {
                heading("Destination folders", "Leave a category blank to use the selected style’s suggestions.")
                Form {
                    ForEach(Category.allCases.filter { $0 != .folders }) { category in
                        TextField(category.rawValue, text: Binding(get: { overrides[category] ?? "" }, set: { value in
                            let name = value.trimmingCharacters(in: .whitespacesAndNewlines)
                            overrides[category] = name.isEmpty ? nil : name
                        }))
                    }
                }
                Button("Done") { editingNames = false }.keyboardShortcut(.defaultAction)
            }
            .padding(28)
            .frame(width: 480, height: 485)
        }
    }

    private var stylePicker: some View {
        Picker("Style", selection: $style) {
            ForEach(Style.allCases) { Text($0.rawValue).tag($0) }
        }
        .fixedSize()
    }

    private var history: some View {
        Group {
            heading("History", "Review changes and restore items when their original locations are available.")
            if journal.unavailable > 0 {
                Label("Some saved locations are unavailable. Select them again to restore access.", systemImage: "folder.badge.questionmark")
                Button("Select Locations…") { _ = chooseFolders() }
            }
            if journal.unresolved {
                Label("An interrupted change needs review. Check its paths in Finder before making manual changes.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            if journal.sessions.isEmpty {
                ContentUnavailableView("No activity yet", systemImage: "clock.arrow.circlepath",
                                       description: Text("Your organization sessions will appear here after you apply changes."))
            }
            ForEach(journal.sessions) { session in
                DisclosureGroup {
                    ForEach(session.changes) { change in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(change.title).fontWeight(.medium)
                                Spacer()
                                if change.state == .applied {
                                    Button("Undo") { askUndo(session.id, change.id) }
                                }
                            }
                            if let source = change.source { Text(source.path).textSelection(.enabled) }
                            Text(change.target.path).textSelection(.enabled)
                            if let started = change.startedAt {
                                Text(started.formatted(date: .abbreviated, time: .standard)).foregroundStyle(.secondary)
                            }
                            Text(change.issue ?? stateLabel(change.state))
                                .foregroundStyle(change.issue == nil ? Color.secondary : Color.orange)
                        }
                        .font(.callout)
                        .padding(.vertical, 8)
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(session.title).font(.headline)
                            Text(session.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if session.changes.contains(where: { $0.state == .applied }) {
                            Button("Undo Session") { askUndo(session.id, nil) }
                        }
                    }
                    .padding(.vertical, 5)
                }
                Divider()
            }
        }
    }

    private func stateLabel(_ state: Change.State) -> String {
        switch state {
        case .planned: "Not started"
        case .applying, .reverting: "Interrupted · review in Finder"
        case .applied: "Applied"
        case .reverted: "Restored"
        case .failed: "Skipped"
        }
    }

    private var onboarding: some View {
        VStack(alignment: .leading, spacing: 22) {
            Label("DesktopFlash", systemImage: "bolt.fill").font(.headline).foregroundStyle(mint)
            ProgressView(value: Double(step + 1), total: 5).accessibilityLabel("Step \(step + 1) of 5")
            switch step {
            case 0:
                heading("Give your Mac a fresh start.", "A tidy desktop, folders that feel like yours, and a guide to finding your way around your Mac.")
                Image(systemName: "folder.fill.badge.plus").font(.system(size: 70)).foregroundStyle(mint).padding(.vertical, 20)
            case 1:
                heading("Choose a place to start", "Select Desktop or another folder using Finder’s picker. DesktopFlash reads filenames and file metadata in those locations to suggest a layout.")
                Button("Choose and Scan Folders…") { pickScan() }.disabled(scanning)
                if scanning { ProgressView("Scanning…") }
                if scanned { Text("Found \(items.count) loose items in \(roots.count) folders.").foregroundStyle(.secondary) }
            case 2:
                heading("Choose a style", "\(items.count) loose items found. Existing folders stay where they are.")
                stylePicker
                Text(style.folders.joined(separator: " · ")).foregroundStyle(.secondary)
            case 3:
                heading("Review your first cleanup", "Check each destination. You decide when to apply the plan.")
                if items.isEmpty { Text("No files need moving in the selected locations.").foregroundStyle(.secondary) }
                else {
                    List(items.prefix(4)) { item in
                        LabeledContent(item.url.lastPathComponent, value: destination(for: item) ?? "Keep here")
                    }
                    .frame(height: 115)
                }
            default:
                heading("You’re ready to go", "You can review and undo supported changes in History. Try Customize or build a new folder layout in Workspace.")
            }
            if let message {
                Label(message, systemImage: "info.circle").font(.callout).foregroundStyle(.secondary)
                Button("Dismiss Message") { self.message = nil }.buttonStyle(.link)
            }
            Spacer()
            HStack {
                Button("Skip Setup") { message = nil; onboardingComplete = true }
                    .buttonStyle(.link)
                Spacer()
                if step > 0 { Button("Back") { step -= 1 }.disabled(scanning) }
                Button(step == 3 && !items.isEmpty ? "Open Full Preview" : step == 4 ? "Get Started" : "Continue") {
                    message = nil
                    if step == 3 && !items.isEmpty {
                        onboardingComplete = true
                        page = .organize
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(350))
                            previewOrganization()
                        }
                    } else if step == 4 { onboardingComplete = true }
                    else { withAnimation(.easeInOut(duration: 0.2)) { step += 1 } }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(scanning || (step == 1 && !scanned))
            }
        }
        .padding(34)
        .frame(width: 560, height: 430)
    }

    private func chooseFolders(multiple: Bool = true) -> [URL] {
        let panel = NSOpenPanel()
        panel.title = "Choose Folders for DesktopFlash"
        panel.message = "Choose the folders DesktopFlash can access."
        panel.prompt = "Grant Access"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = multiple
        panel.directoryURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK else { return [] }
        do { return try journal.authorize(panel.urls) }
        catch { message = error.localizedDescription; return [] }
    }

    private func pickScan() {
        let selected = chooseFolders()
        if !selected.isEmpty { scan(selected) }
    }

    private func scan(_ locations: [URL]) {
        guard !scanning && !preparingReview else { return }
        scanning = true
        let include = includeFolders && onboardingComplete
        Task {
            defer { scanning = false }
            do {
                let result = try await Task.detached(priority: .userInitiated) { try Organizer.scan(locations, includeFolders: include) }.value
                withAnimation(.easeInOut(duration: 0.2)) {
                    roots = locations
                    items = result
                    excluded = []
                    filenames = [:]
                    folderDestinations = [:]
                    category = nil
                    scanned = true
                }
            } catch {
                message = "Couldn’t scan the selection. \(error.localizedDescription)"
            }
        }
    }

    private func stage(_ title: String, _ changes: [Change]) {
        guard !changes.isEmpty else { message = "There are no changes to preview."; return }
        proposal = Proposal(title: title, changes: changes)
    }

    private func editDestination(_ item: DesktopItem) {
        destinationName = destination(for: item) ?? ""
        choosingDestination = item
    }

    private func previewOrganization() {
        guard !preparingReview && !scanning else { return }
        let title = "Organize \(roots.count == 1 ? roots[0].lastPathComponent : "selected folders")"
        let selection = includedItems
        let selectedStyle = style
        let names = overrides
        let renames = filenames
        let destinations = folderDestinations
        let protected = roots
        preparingReview = true
        Task {
            defer { preparingReview = false }
            do {
                let changes = try await Task.detached(priority: .userInitiated) {
                    try Organizer.destinations(items: selection, style: selectedStyle, names: names, filenames: renames,
                                               folderNames: destinations, protectedRoots: protected)
                }.value
                stage(title, changes)
            } catch { message = error.localizedDescription }
        }
    }

    private func apply(_ proposal: Proposal) {
        do {
            let result = try journal.apply(proposal.title, changes: proposal.changes)
            message = result
            if proposal.changes.contains(where: { $0.kind == .move }) { scan(roots) }
            if notifications && Bundle.main.bundleIdentifier != nil {
                let content = UNMutableNotificationContent()
                content.title = "DesktopFlash"
                content.body = result
                UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
            }
        } catch { message = error.localizedDescription }
    }

    private func askUndo(_ session: UUID, _ change: UUID?) {
        confirmation = {
            do {
                message = try journal.undo(session, changeID: change)
                if !roots.isEmpty { scan(roots) }
            } catch { message = error.localizedDescription }
        }
        confirmingUndo = true
    }
}

private struct ReviewView: View {
    let proposal: Proposal
    let onCancel: () -> Void
    let onApply: () -> Void

    var body: some View {
        let count = proposal.changes.filter { $0.issue == nil }.count
        VStack(alignment: .leading, spacing: 16) {
            heading("Review changes", proposal.title)
            List(proposal.changes) { change in
                VStack(alignment: .leading, spacing: 5) {
                    Label(change.title, systemImage: change.issue != nil ? "exclamationmark.circle" : change.kind == .move ? "arrow.right" : change.kind == .folder ? "folder.badge.plus" : "paintbrush")
                        .font(.headline)
                    if let source = change.source { Text(source.path).textSelection(.enabled) }
                    Text(change.target.path).textSelection(.enabled)
                    if let icon = change.iconAfter.flatMap(NSImage.init(data:)) {
                        Image(nsImage: icon).resizable().scaledToFit().frame(width: 44, height: 44)
                            .accessibilityLabel("New folder icon")
                    }
                    if let issue = change.issue { Text(issue).foregroundStyle(.orange) }
                }
                .font(.callout)
                .padding(.vertical, 5)
            }
            HStack {
                Text("\(proposal.changes.count - count) conflicts will be skipped.").foregroundStyle(.secondary)
                    .opacity(count == proposal.changes.count ? 0 : 1)
                Spacer()
                Button("Cancel", action: onCancel).keyboardShortcut(.cancelAction)
                Button("Apply \(count) Changes", action: onApply)
                    .buttonStyle(.borderedProminent)
                    .disabled(count == 0)
            }
        }
        .padding(24)
        .frame(width: 680, height: 500)
    }
}

private struct FlowCategories: View {
    let items: [DesktopItem]
    @Binding var selected: Category?
    let action: () -> Void

    var body: some View {
        let counts = Dictionary(grouping: items, by: \.category).mapValues(\.count)
        ScrollView(.horizontal) {
            HStack {
                chip("All", "line.3.horizontal.decrease", nil)
                ForEach(Category.allCases.filter { counts[$0] != nil }) { category in
                    chip("\(category.rawValue) \(counts[category, default: 0])", category.symbol, category)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ label: String, _ symbol: String, _ category: Category?) -> some View {
        Button {
            selected = category
            action()
        } label: {
            Label(label, systemImage: symbol)
                .font(.callout)
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(selected == category ? mint.opacity(0.2) : Color.primary.opacity(0.055), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected == category ? .isSelected : [])
    }
}

func heading(_ title: String, _ subtitle: String) -> some View {
    VStack(alignment: .leading, spacing: 7) {
        Text(title).font(.system(size: 35, weight: .semibold)).tracking(-0.8)
        Text(subtitle).font(.callout).foregroundStyle(.secondary)
    }
    .accessibilityElement(children: .combine)
}
