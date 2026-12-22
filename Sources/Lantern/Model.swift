import SwiftUI

/// One thing the user chose to remove, with the spot whose rules allow it.
struct Pick: Hashable { let item: Item; let spot: Spot }

struct Outcome { var bytes: Int64 = 0; var count = 0; var failed: [String] = [] }

enum Section: String, CaseIterable, Identifiable {
    case overview = "Overview", appData = "App data", caches = "Caches", developer = "Developer", map = "Space map", more = "More places"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .overview: "sparkle.magnifyingglass"; case .appData: "square.grid.2x2"; case .caches: "square.stack.3d.up"
        case .developer: "chevron.left.forwardslash.chevron.right"; case .map: "circle.hexagongrid"; case .more: "folder"
        }
    }
}

func fileSize(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }

@MainActor final class Model: ObservableObject {
    enum Phase { case start, scanning, results }

    @Published var section = Section.overview
    @Published var phase = Phase.start
    @Published var found: [String: [Item]] = [:]    // rebuildable spots: what can be removed
    @Published var sizes: [String: Size] = [:]      // every other spot
    @Published var off: Set<String> = []            // paths the user unticked
    @Published var pending: [Pick] = []             // waiting for confirmation
    @Published var clearing = false
    @Published var outcome: Outcome?
    @Published var blocked = false
    @Published var used = 0.0
    @Published var free = ""
    private var token = StopToken()

    let present = spots.filter { FileManager.default.fileExists(atPath: $0.path) }

    init() { updateFree() }

    func updateFree() {
        let v = try? URL(fileURLWithPath: home).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
        guard let f = v?.volumeAvailableCapacityForImportantUsage, let t = v?.volumeTotalCapacity, t > 0 else { return }
        used = 1 - Double(f) / Double(t)
        free = "\(fileSize(f)) free of \(fileSize(Int64(t)))"
    }

    // MARK: Scan

    func scan() {
        token.stop()
        let mine = StopToken()
        token = mine
        phase = .scanning; section = .overview
        found = [:]; sizes = [:]; off = []; blocked = false; outcome = nil
        updateFree()
        Task {
            await withTaskGroup(of: (Spot, [Item]?, Size).self) { group in
                for s in present {
                    group.addTask(priority: .userInitiated) {
                        s.verdict == .safe ? (s, clearable(s, mine), Size()) : (s, [], measure(s.path, mine))
                    }
                }
                for await (s, items, size) in group where !mine.isStopped {
                    if s.verdict == .safe { found[s.id] = items ?? [] } else { sizes[s.id] = size }
                    if items == nil || size.denied > 0 || items?.contains(where: { $0.size.denied > 0 }) == true { blocked = true }
                }
            }
            if !mine.isStopped { phase = .results }
        }
    }

    func stop() { token.stop(); phase = .start; found = [:]; sizes = [:] }

    // MARK: Results

    func isDone(_ k: Kind) -> Bool { k.spots.allSatisfy { s in found[s.id] != nil || !present.contains(s) } }
    func picks(_ k: Kind) -> [Pick] { k.spots.flatMap { s in (found[s.id] ?? []).map { Pick(item: $0, spot: s) } } }
    func chosen(_ ks: [Kind]) -> [Pick] { ks.flatMap(picks).filter { !off.contains($0.item.id) } }
    func total(_ ks: [Kind]) -> Int64 { Self.sum(ks.flatMap(picks)) }
    static func sum(_ p: [Pick]) -> Int64 { p.reduce(0) { $0 + $1.item.size.bytes } }
    var shown: [Kind] { kinds.filter { total([$0]) > 0 } }

    /// App data and other spots that may be the user's own, without the caches already counted in the cards.
    var lookFirst: Int64 {
        let inside = ["Caches inside App Support", "Aerial wallpaper videos"].flatMap { found[$0] ?? [] }.reduce(Int64(0)) { $0 + $1.size.bytes }
        return max(0, present.filter { $0.verdict == .review }.reduce(Int64(0)) { $0 + (sizes[$1.id]?.bytes ?? 0) } - inside)
    }

    func toggle(_ ps: [Pick]) {
        let ids = ps.map(\.item.id)
        if ids.contains(where: off.contains) { off.subtract(ids) } else { off.formUnion(ids) }
    }

    // MARK: Clear

    /// Moves what the user confirmed to the Trash. Every item goes through `canTrash` again here.
    func clear(_ picks: [Pick]) {
        guard !clearing, !picks.isEmpty else { return }
        clearing = true
        Task {
            let (out, gone) = await Task.detached { () -> (Outcome, Set<String>) in
                var out = Outcome(), gone = Set<String>()
                for p in picks {
                    guard canTrash(p.item.url, in: p.spot) else { out.failed.append("\(p.item.label): protected"); continue }
                    do {
                        try FileManager.default.trashItem(at: p.item.url, resultingItemURL: nil)
                        out.bytes += p.item.size.bytes; out.count += 1; gone.insert(p.item.id)
                    } catch { out.failed.append("\(p.item.label): \(error.localizedDescription)") }
                }
                return (out, gone)
            }.value
            for key in found.keys { found[key]?.removeAll { gone.contains($0.id) } }
            clearing = false
            outcome = out
            updateFree()
        }
    }
}

/// What is ticked after a click. Plain and Command click flip one item. Shift gives everything from the last
/// clicked item (`anchor`) to this one the anchor's state, and Command-Shift always ticks that range.
func ticks(_ on: Set<String>, clicking id: String, anchor: String?, order: [String], shift: Bool, command: Bool) -> Set<String> {
    guard shift, let anchor, let a = order.firstIndex(of: anchor), let b = order.firstIndex(of: id) else { return on.symmetricDifference([id]) }
    let range = order[min(a, b)...max(a, b)]
    return command || on.contains(anchor) ? on.union(range) : on.subtracting(range)
}

/// Remembers the last clicked row of a list and reads the keys held during a click.
struct Ticker {
    private(set) var anchor: String?
    static var keys: NSEvent.ModifierFlags { NSApp.currentEvent?.modifierFlags ?? [] }

    mutating func click(_ id: String, on: Set<String>, order: [String]) -> Set<String> {
        let shift = Self.keys.contains(.shift)
        let new = ticks(on, clicking: id, anchor: anchor, order: order, shift: shift, command: Self.keys.contains(.command))
        if !shift || anchor.map(order.contains) != true { anchor = id }   // Shift keeps its starting point, as in Finder
        return new
    }
}

/// A folder being looked at: used by App data, More places and the Space map.
@MainActor final class Browser: ObservableObject {
    @Published var spot: Spot?
    @Published var trail: [URL] = []
    @Published var items: [Item]? = []      // nil = no access
    @Published var picked: Set<String> = []
    @Published var loading = false
    private var token = StopToken()

    func show(_ url: URL, in s: Spot) { spot = s; trail = [url]; load() }
    func open(_ url: URL) { trail.append(url); load() }
    func back(to i: Int) { trail = Array(trail.prefix(i + 1)); load() }

    func load() {
        guard let spot, let folder = trail.last else { return }
        token.stop()
        let mine = StopToken()
        token = mine
        loading = true; items = []; picked = []
        Task {
            let got = await Task.detached(priority: .userInitiated) { contents(of: folder, in: spot, mine) }.value
            guard !mine.isStopped else { return }   // a newer click won
            items = got; loading = false
            // Only known caches and logs start ticked. Anything else is the user's call.
            picked = Set((got ?? []).filter { spot.verdict == .review && isRebuildable($0.url.lastPathComponent) && canTrash($0.url, in: spot) }.map(\.id))
        }
    }

    var picks: [Pick] {
        guard let spot else { return [] }
        return (items ?? []).filter { picked.contains($0.id) && canTrash($0.url, in: spot) }.map { Pick(item: $0, spot: spot) }
    }
}
