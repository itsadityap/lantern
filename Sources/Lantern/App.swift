import SwiftUI

@main
enum Main {
    static func main() {
        if CommandLine.arguments.contains("--selftest") { selftest(); return }
        if CommandLine.arguments.contains("--scan") {
            for s in spots where FileManager.default.fileExists(atPath: s.path) {
                let z = spotSize(s)
                print("\(z.bytes / 1_048_576) MB\t\(s.verdict.rawValue)\t\(s.name)\(z.denied > 0 ? "\t(\(z.denied) unreadable)" : "")")
            }
            return
        }
        LanternApp.main()
    }
}

struct LanternApp: App {
    @State private var updater = Updater()

    var body: some Scene {
        Window("Lantern", id: "main") {
            ContentView().environment(updater).frame(minWidth: 820, minHeight: 520)
                .onAppear { updater.startChecking() }
        }
        .commands {
            CommandGroup(after: .appInfo) { Button("Check for Updates…") { updater.checkFromMenu() } }
        }
    }
}

@MainActor final class Model: ObservableObject {
    @Published var sizes: [String: Size] = [:]
    @Published var scanning = false
    @Published var spot: Spot?
    @Published var trail: [URL] = []      // folders opened, first is the spot itself
    @Published var items: [Item]? = []    // nil = no access
    @Published var loading = false
    @Published var error: String?
    @Published var free = ""
    private var request = 0

    var present: [Spot] {
        spots.filter { FileManager.default.fileExists(atPath: $0.path) }
            .sorted { (sizes[$0.id]?.bytes ?? -1) > (sizes[$1.id]?.bytes ?? -1) }
    }

    func scan() async {
        guard !scanning else { return }
        scanning = true
        updateFree()
        // One spot at a time in the UI, so results appear as they land.
        await withTaskGroup(of: (String, Size).self) { group in
            for s in present { group.addTask(priority: .utility) { (s.id, spotSize(s)) } }
            for await (id, size) in group { sizes[id] = size }
        }
        scanning = false
    }

    func updateFree() {
        let v = try? URL(fileURLWithPath: home).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
        guard let f = v?.volumeAvailableCapacityForImportantUsage, let t = v?.volumeTotalCapacity else { return }
        free = "\(f.formatted(.byteCount(style: .file))) free of \(Int64(t).formatted(.byteCount(style: .file)))"
    }

    func select(_ s: Spot?) { spot = s; trail = s.map { [$0.url] } ?? []; load() }
    func open(_ url: URL) { trail.append(url); load() }
    func back(to i: Int) { trail = Array(trail.prefix(i + 1)); load() }

    func load() {
        guard let spot, let folder = trail.last else { return }
        request += 1
        let mine = request
        loading = true; items = []
        Task {
            let found = await Task.detached(priority: .userInitiated) { contents(of: folder, in: spot) }.value
            guard mine == request else { return }   // a newer click won
            items = found; loading = false
        }
    }

    func trash(_ url: URL) {
        guard let spot, canTrash(url, in: spot) else { error = "Lantern won't remove this item."; return }
        do { try FileManager.default.trashItem(at: url, resultingItemURL: nil) }
        catch { self.error = error.localizedDescription }
        if url.path == spot.path { select(nil) } else { load() }
        Task {
            let size = await Task.detached { spotSize(spot) }.value
            sizes[spot.id] = size
        }
    }
}

struct Badge: View {
    let verdict: Verdict
    var body: some View {
        let color: Color = switch verdict { case .safe: .green; case .review: .orange; case .viewOnly: .secondary }
        Label(verdict.rawValue, systemImage: verdict == .safe ? "arrow.clockwise" : verdict == .review ? "eye" : "lock")
            .font(.caption).foregroundStyle(color)
    }
}

struct ContentView: View {
    @StateObject private var m = Model()
    @Environment(Updater.self) private var updater
    @State private var pending: URL?

    var body: some View {
        NavigationSplitView {
            List(m.present, selection: Binding(get: { m.spot }, set: { m.select($0) })) { s in
                HStack {
                    VStack(alignment: .leading, spacing: 2) { Text(s.name); Badge(verdict: s.verdict) }
                    Spacer()
                    if let z = m.sizes[s.id] { Text(z.text).monospacedDigit().foregroundStyle(.secondary) }
                    else { ProgressView().controlSize(.small) }
                }.tag(s)
            }
            .navigationSplitViewColumnWidth(min: 280, ideal: 310)
            .safeAreaInset(edge: .bottom) { Text(m.free).font(.caption).foregroundStyle(.secondary).padding(8) }
        } detail: {
            if let s = m.spot { detail(s) }
            else { ContentUnavailableView("Pick a hiding spot", systemImage: "internaldrive", description: Text("Biggest first. Sizes can overlap, so don't add them up.")) }
        }
        .toolbar {
            if updater.state == .installing {
                HStack { ProgressView().controlSize(.small); Text("Updating…") }
            } else if let release = updater.available {
                Button("Update to \(release.version)", systemImage: "arrow.down.circle") { updater.confirm(release) }
                    .labelStyle(.titleAndIcon)
            }
            Button("Rescan", systemImage: "arrow.clockwise") { Task { await m.scan() }; m.load() }.disabled(m.scanning)
        }
        .task { await m.scan() }
        .confirmationDialog("Move “\(pending?.lastPathComponent ?? "")” to the Trash?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }), presenting: pending) { url in
            Button("Move to Trash", role: .destructive) { m.trash(url) }
        } message: { url in
            Text("\(url.path)\n\nQuit the app that uses it first. Space is freed when you empty the Trash.")
        }
        .alert("Couldn't finish", isPresented: Binding(get: { m.error != nil }, set: { if !$0 { m.error = nil } })) {} message: { Text(m.error ?? "") }
    }

    @ViewBuilder private func detail(_ s: Spot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack { Text(s.name).font(.title2.bold()); Badge(verdict: s.verdict); Spacer()
                Button("Show in Finder") { reveal(m.trail.last ?? s.url) }
                if s.whole { Button("Trash All…") { pending = s.url } }
            }
            Text(s.why).foregroundStyle(.secondary).textSelection(.enabled)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(m.trail.enumerated()), id: \.offset) { i, u in
                        if i > 0 { Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary) }
                        Button(i == 0 ? u.path.replacingOccurrences(of: home, with: "~") : u.lastPathComponent) { m.back(to: i) }
                            .buttonStyle(.link).disabled(i == m.trail.count - 1)
                    }
                }
            }
            if m.sizes[s.id]?.denied ?? 0 > 0 || m.items == nil {
                HStack { Label("macOS blocked some folders, so this is incomplete.", systemImage: "lock.shield")
                    Button("Full Disk Access…") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!) }
                }.font(.callout)
            }
        }.padding([.horizontal, .top])
        List(m.items ?? []) { item in row(item, s) }
            .overlay { if m.loading { ProgressView("Measuring…") } else if m.items?.isEmpty == true { Text("Nothing here").foregroundStyle(.secondary) } }
    }

    private func row(_ item: Item, _ s: Spot) -> some View {
        let top = max(m.items?.first?.size.bytes ?? 1, 1)
        return HStack {
            Image(systemName: item.isDir ? "folder.fill" : "doc").foregroundStyle(item.isDir ? Color.accentColor : .secondary)
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    if item.isDir { Button(item.label) { m.open(item.url) }.buttonStyle(.plain).help("Open folder") } else { Text(item.label) }
                    if s.verdict == .review, cacheNames.contains(item.url.lastPathComponent) { Badge(verdict: .safe) }
                }.lineLimit(1).truncationMode(.middle)
                ProgressView(value: Double(item.size.bytes), total: Double(top)).accessibilityHidden(true)
            }
            Text(item.size.text).monospacedDigit().frame(width: 80, alignment: .trailing)
            Button("Show in Finder", systemImage: "magnifyingglass") { reveal(item.url) }.labelStyle(.iconOnly).help("Show in Finder")
            Button("Move to Trash", systemImage: "trash") { pending = item.url }.labelStyle(.iconOnly).help("Move to Trash")
                .disabled(!canTrash(item.url, in: s))
        }.buttonStyle(.borderless)
    }

    private func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
}
