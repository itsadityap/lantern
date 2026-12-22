import SwiftUI

private func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
private let titleFont = Font.system(size: 40, weight: .bold)

struct StartView: View {
    @ObservedObject var m: Model
    var body: some View {
        VStack(spacing: 30) {
            Lamp { Orb(title: "Scan", size: 124) { m.scan() }.keyboardShortcut(.defaultAction) }
            VStack(spacing: 10) {
                Text("See what your Mac is hiding").font(titleFont).accessibilityAddTraits(.isHeader)
                Text("Lantern looks in the places Finder doesn't show you. Scanning never deletes anything.").font(.system(size: 17)).foregroundStyle(Color.soft)
            }.multilineTextAlignment(.center)
        }.padding(40)
    }
}

struct ScanningView: View {
    @ObservedObject var m: Model
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var bright = false

    var body: some View {
        HStack(spacing: 64) {
            Lamp(lit: bright ? 1.2 : 0.75) { Orb(title: "Stop", size: 124) { m.stop() }.keyboardShortcut(.cancelAction) }
                .onAppear { if still { bright = true } else { withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { bright = true } } }
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Found so far").font(.system(size: 17)).foregroundStyle(Color.soft)
                    Text(fileSize(m.total(kinds))).font(.system(size: 72, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                }
                VStack(spacing: 0) {
                    ForEach(kinds.filter { k in k.spots.contains { m.present.contains($0) } }) { k in row(k.name, m.isDone(k), m.total([k])) }
                    row("App data", m.sizes["Application Support"] != nil, m.sizes["Application Support"]?.bytes ?? 0)
                }
            }.frame(maxWidth: 440)
        }.padding(48)
    }

    private func row(_ name: String, _ done: Bool, _ bytes: Int64) -> some View {
        HStack(spacing: 14) {
            ZStack {
                if done { Circle().fill(Color.amber); Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(Color.ember) }
                else { ProgressView().controlSize(.small) }
            }.frame(width: 24, height: 24)
            Text(name)
            Spacer()
            Text(done ? fileSize(bytes) : "Looking…").fontWeight(.semibold).monospacedDigit()
        }
        .font(.system(size: 17)).frame(height: 50)
        .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.16)).frame(height: 1) }
    }
}

struct ResultsView: View {
    @ObservedObject var m: Model
    var body: some View {
        let chosen = m.chosen(m.shown)
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(m.shown.isEmpty ? "Nothing to clear" : "\(fileSize(m.total(m.shown))) you can clear").font(titleFont).accessibilityAddTraits(.isHeader)
                    Text("Your apps and tools can recreate or download all of this again.").font(.system(size: 16)).foregroundStyle(Color.soft)
                }
                Spacer()
                Button("Scan again") { m.scan() }.buttonStyle(Pill())
            }
            GeometryReader { g in
                let rows = CGFloat((m.shown.count + 1) / 2)
                ScrollView {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], spacing: 16) {
                        ForEach(m.shown) { card($0).frame(height: max(168, (g.size.height - 16 * (rows - 1)) / max(rows, 1))) }
                    }
                }.scrollBounceBehavior(.basedOnSize)
            }
            if m.blocked { AccessNote() }
            HStack(spacing: 34) {
                Button { m.section = .appData } label: {
                    HStack(spacing: 16) {
                        Image(systemName: "eye").font(.system(size: 20)).foregroundStyle(Color.amber)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(fileSize(m.lookFirst)) to look at first").font(.system(size: 16, weight: .semibold))
                            Text("App data that may be yours. Lantern never selects this for you.").font(.system(size: 14)).foregroundStyle(Color.soft)
                        }
                        Spacer(); Image(systemName: "chevron.right")
                    }.padding(.horizontal, 22).frame(height: 78).background(RoundedRectangle(cornerRadius: 22).fill(.black.opacity(0.3))).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Orb(title: "Clear", detail: fileSize(Model.sum(chosen))) { m.pending = chosen }.commandDelete { m.pending = chosen }.disabled(chosen.isEmpty)
            }.padding(.trailing, 10)
        }.padding(.horizontal, 40).padding(.top, 46).padding(.bottom, 28)
    }

    private func card(_ k: Kind) -> some View {
        let all = m.picks(k), on = m.chosen([k]).count
        return VStack(alignment: .leading) {
            HStack(alignment: .top, spacing: 18) {
                RoundedRectangle(cornerRadius: 22).fill(LinearGradient(colors: [.white, Color(hex: k.color)], startPoint: .topLeading, endPoint: .center)).frame(width: 76, height: 76)
                    .shadow(color: .black.opacity(0.3), radius: 12, y: 8)
                    .overlay(Image(systemName: k.icon).font(.system(size: 34, weight: .medium)).foregroundStyle(Color.ember))
                VStack(alignment: .leading, spacing: 2) {
                    Text(fileSize(m.total([k]))).font(.system(size: 34, weight: .bold)).monospacedDigit()
                    Text(k.name).font(.system(size: 17, weight: .semibold))
                }
                Spacer()
                Check(state: on == 0 ? .off : on == all.count ? .on : .some, label: k.name) { m.toggle(all) }
            }
            Spacer(minLength: 8)
            HStack {
                Text(k.what).font(.system(size: 14)).foregroundStyle(Color.soft).lineLimit(2)
                Spacer()
                Button("Review") { m.section = k.developer ? .developer : .caches }.buttonStyle(Pill()).accessibilityLabel("Review \(k.name)")
            }
        }.padding(20).background(RoundedRectangle(cornerRadius: 22).fill(.white.opacity(0.13)))
    }
}

struct AccessNote: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield")
            Text("macOS blocked some folders, so sizes may be low.")
            Button("Allow Full Disk Access…") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!) }
                .buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(Color.amber)
        }.font(.system(size: 14))
    }
}

/// Every item behind the cards of one section, each with its own tick.
struct ReviewView: View {
    @ObservedObject var m: Model
    let title: String
    let kinds: [Kind]
    @State private var ticker = Ticker()

    var body: some View {
        if m.phase != .results {
            VStack(spacing: 24) {
                Text(title).font(titleFont)
                Text(m.phase == .scanning ? "Still scanning. This fills in when it's done." : "Scan first to see what's here.").font(.system(size: 17)).foregroundStyle(Color.soft)
                if m.phase == .start { Orb(title: "Scan", size: 124) { m.scan() }.padding(12) } else { ProgressView() }
            }
        } else {
            let shown = kinds.filter { m.total([$0]) > 0 }, chosen = m.chosen(shown)
            let rows = shown.map { k in (k, m.picks(k).sorted { $0.item.size.bytes > $1.item.size.bytes }) }
            let order = rows.flatMap { $0.1.map(\.item.id) }
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(titleFont).accessibilityAddTraits(.isHeader)
                    Text("\(fileSize(m.total(shown))) that can be rebuilt. Untick anything you want to keep.").font(.system(size: 16)).foregroundStyle(Color.soft)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(rows, id: \.0.id) { k, all in
                            let on = m.chosen([k]).count
                            HStack(spacing: 10) {
                                Check(state: on == 0 ? .off : on == all.count ? .on : .some, label: "all \(k.name)") { m.toggle(all) }
                                Text(k.name).font(.system(size: 19, weight: .bold))
                                Spacer()
                                Text(fileSize(m.total([k]))).font(.system(size: 17, weight: .bold)).monospacedDigit()
                            }.padding(.top, 18).padding(.bottom, 6)
                            ForEach(all, id: \.item.id) { p in
                                ItemRow(item: p.item, on: !m.off.contains(p.item.id), note: p.spot.whole ? p.spot.why : nil, toggle: {
                                    let on = ticker.click(p.item.id, on: Set(order).subtracting(m.off), order: order)
                                    m.off = m.off.subtracting(order).union(Set(order).subtracting(on))
                                })
                            }
                        }
                    }.padding(.trailing, 14)
                }
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(chosen.count) items selected").font(.system(size: 15))
                        Text("⇧-click to change a range. ⌘⌫ to clear.").font(.system(size: 13))
                    }.foregroundStyle(Color.soft)
                    Spacer()
                    Orb(title: "Clear", detail: fileSize(Model.sum(chosen)), size: 96) { m.pending = chosen }.commandDelete { m.pending = chosen }.disabled(chosen.isEmpty)
                }.padding(.trailing, 10)
            }.padding(.horizontal, 40).padding(.top, 46).padding(.bottom, 26)
        }
    }
}

struct ItemRow: View {
    let item: Item
    let on: Bool
    var tag: (String, String, Color)?
    var note: String?
    var toggle: (() -> Void)?
    var open: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            if let toggle { Check(state: on ? .on : .off, label: item.label, action: toggle) }
            else { Image(systemName: "lock").frame(width: 34).foregroundStyle(Color.soft).accessibilityLabel("Can't be removed here") }
            Image(systemName: item.isDir ? "folder.fill" : "doc.fill").foregroundStyle(.white.opacity(0.75)).frame(width: 20).allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 10) {
                    if let open { Button { if let toggle, !Ticker.keys.isDisjoint(with: [.shift, .command]) { toggle() } else { open() } } label: { HStack(spacing: 5) { Text(item.label); Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)) }.contentShape(Rectangle()) }.buttonStyle(.plain).help("Look inside") }
                    else { Text(item.label).allowsHitTesting(false) }
                    if let tag { Label(tag.0, systemImage: tag.1).font(.system(size: 12, weight: .medium)).foregroundStyle(tag.2).fixedSize().allowsHitTesting(false) }
                }.font(.system(size: 15, weight: .medium)).lineLimit(1).truncationMode(.middle)
                if let note { Text(LocalizedStringKey(note)).font(.system(size: 13)).foregroundStyle(Color.soft).lineLimit(2).allowsHitTesting(false) }
            }
            Spacer(minLength: 12)
            Text(item.size.text).font(.system(size: 15, weight: .semibold)).monospacedDigit().fixedSize().allowsHitTesting(false)
            Button { reveal(item.url) } label: { Image(systemName: "magnifyingglass").frame(width: 28, height: 28).contentShape(Rectangle()) }
                .buttonStyle(.plain).help("Show in Finder").accessibilityLabel("Show \(item.label) in Finder")
        }
        .padding(.vertical, 5).frame(minHeight: 46)
        .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.12)).frame(height: 1) }
        
        // A real button behind the row: tap gestures don't fire while Shift is held. The texts let clicks through to it.
        .background { if let toggle { Button(action: toggle) { Color.clear.contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityHidden(true) } }
    }
}

/// Left column entry shared by App data and More places.
struct SideRow: View {
    let name: String, size: Size?, share: Double, on: Bool
    var symbol: String?
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let symbol { Image(systemName: symbol).font(.system(size: 17)).frame(width: 36, height: 36).background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.14))) } else { AppBadge(name: name) }
                VStack(alignment: .leading, spacing: 6) {
                    HStack { Text(name).lineLimit(1).truncationMode(.middle); Spacer(); if let size { Text(size.bytes == 0 && size.denied > 0 ? "No access" : size.text).monospacedDigit().fixedSize() } else { ProgressView().controlSize(.mini) } }
                        .font(.system(size: 14, weight: .semibold))
                    GeometryReader { g in
                        Capsule().fill(.white.opacity(0.16))
                        Capsule().fill(symbol == nil ? hue(name) : .amber).frame(width: max(2, g.size.width * share))
                    }.frame(height: 4).accessibilityHidden(true)
                }
            }.padding(.horizontal, 12).frame(height: 56).background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(on ? 0.2 : 0))).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Right side: what is inside the chosen folder.
struct FolderPane<Icon: View>: View {
    @ObservedObject var m: Model
    @ObservedObject var b: Browser
    let title: String, why: String
    @ViewBuilder let icon: Icon
    @State private var ticker = Ticker()

    var body: some View {
        let picks = b.picks
        let order = (b.items ?? []).filter { i in b.spot.map { canTrash(i.url, in: $0) } ?? false }.map(\.id)
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 18) {
                icon
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.system(size: 28, weight: .bold)).lineLimit(1).accessibilityAddTraits(.isHeader)
                    Text(LocalizedStringKey(why)).font(.system(size: 14)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
            }
            if b.trail.count > 1 { Trail(b: b, first: title) }
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(b.items ?? []) { item in
                        let allowed = b.spot.map { canTrash(item.url, in: $0) } ?? false
                        ItemRow(item: item, on: b.picked.contains(item.id), tag: tag(item, allowed),
                                toggle: allowed ? { b.picked = ticker.click(item.id, on: b.picked, order: order) } : nil,
                                open: item.isDir ? { b.open(item.url) } : nil)
                    }
                }.padding(.trailing, 14)
            }
            .overlay {
                if b.loading { ProgressView("Measuring…") }
                else if b.items == nil { AccessNote() }
                else if b.items?.isEmpty == true { Text("Nothing here").foregroundStyle(Color.soft) }
            }
            HStack {
                VStack(alignment: .leading, spacing: 8) {
                    if b.spot?.verdict == .viewOnly { Text("Lantern only shows this one.") } else { Text("Quit the app before clearing its data. ⇧-click to change a range.") }
                    if let here = b.trail.last { Button("Show in Finder") { reveal(here) }.buttonStyle(Pill()) }
                }.font(.system(size: 14)).foregroundStyle(Color.soft)
                Spacer()
                if b.spot?.verdict != .viewOnly { Orb(title: "Clear", detail: fileSize(Model.sum(picks)), size: 96) { m.pending = picks }.commandDelete { m.pending = picks }.disabled(picks.isEmpty) }
            }.padding(.trailing, 10)
        }.padding(.horizontal, 32).padding(.top, 46).padding(.bottom, 26)
    }

    private func tag(_ item: Item, _ allowed: Bool) -> (String, String, Color)? {
        guard let v = b.spot?.verdict, v != .viewOnly else { return nil }
        if !allowed { return ("Protected", "lock.fill", .soft) }
        return isRebuildable(item.url.lastPathComponent) ? ("Rebuildable", "arrow.clockwise", Color(hex: 0xC9F2EC)) : ("Look first", "eye", Color(hex: 0xFFD48A))
    }
}

struct Trail: View {
    @ObservedObject var b: Browser
    let first: String
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(b.trail.enumerated()), id: \.offset) { i, u in
                    if i > 0 { Image(systemName: "chevron.right").font(.system(size: 10)) }
                    Button(i == 0 ? first : u.lastPathComponent) { if i < b.trail.count - 1 { b.back(to: i) } }.buttonStyle(.plain).fontWeight(i == b.trail.count - 1 ? .bold : .regular)
                }
            }.font(.system(size: 15))
        }
    }
}

struct AppDataView: View {
    @ObservedObject var m: Model
    @StateObject private var list = Browser()
    @StateObject private var b = Browser()
    private let spot = spots.first { $0.name == "Application Support" }!

    var body: some View {
        let items = list.items ?? [], top = Double(items.first?.size.bytes ?? 1)
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("App data").font(.system(size: 30, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Text(list.loading ? "Measuring…" : "\(fileSize(items.reduce(0) { $0 + $1.size.bytes })) in Application Support").font(.system(size: 14)).foregroundStyle(Color.soft)
                }.padding(.horizontal, 12).padding(.bottom, 10)
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(items.filter(\.isDir)) { i in
                            SideRow(name: i.label, size: i.size, share: Double(i.size.bytes) / max(top, 1), on: b.trail.first == i.url) { b.show(i.url, in: spot) }
                        }
                    }
                }.overlay { if list.loading { ProgressView() } else if list.items == nil { Text("macOS blocked this folder.") } }
            }.padding(.horizontal, 14).padding(.top, 46).padding(.bottom, 16).frame(width: 320).background(.black.opacity(0.14))
            Group {
                if let url = b.trail.first {
                    let name = url.lastPathComponent, size = items.first { $0.url == url }?.size.text ?? ""
                    FolderPane(m: m, b: b, title: name, why: "\(size) of private data. Removing more than the caches can reset the app.") { AppBadge(name: name, size: 72) }
                } else { Text("Pick an app to see what it keeps").font(.system(size: 17)).foregroundStyle(Color.soft) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onAppear { list.show(spot.url, in: spot) }
        .onChange(of: list.items) { _, new in if b.trail.isEmpty, let first = new?.first(where: \.isDir) { b.show(first.url, in: spot) } }
    }
}

/// Spots that aren't on the cards: the user's own files, and places other tools should clean.
struct MoreView: View {
    @ObservedObject var m: Model
    @StateObject private var b = Browser()
    @State private var sizes: [String: Size] = [:]

    var body: some View {
        let list = m.present.filter { $0.verdict != .safe && $0.name != "Application Support" }.sorted { (sizes[$0.id]?.bytes ?? 0) > (sizes[$1.id]?.bytes ?? 0) }
        let top = Double(list.compactMap { sizes[$0.id]?.bytes }.max() ?? 1)
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("More places").font(.system(size: 30, weight: .bold)).accessibilityAddTraits(.isHeader).padding(.horizontal, 12).padding(.bottom, 10)
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(list) { s in
                            SideRow(name: s.name, size: sizes[s.id], share: Double(sizes[s.id]?.bytes ?? 0) / max(top, 1), on: b.spot == s, symbol: s.verdict == .viewOnly ? "lock" : "eye") { b.show(s.url, in: s) }
                        }
                    }
                }
            }.padding(.horizontal, 14).padding(.top, 46).padding(.bottom, 16).frame(width: 320).background(.black.opacity(0.14))
            Group {
                if let s = b.spot {
                    FolderPane(m: m, b: b, title: s.name, why: s.why) {
                        Image(systemName: s.verdict == .viewOnly ? "lock" : "eye").font(.system(size: 30)).frame(width: 72, height: 72).background(RoundedRectangle(cornerRadius: 20).fill(.white.opacity(0.16)))
                    }
                } else { Text("Pick a place to look inside").font(.system(size: 17)).foregroundStyle(Color.soft) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            sizes = m.sizes
            await withTaskGroup(of: (String, Size).self) { group in
                for s in list where sizes[s.id] == nil { group.addTask { (s.id, measure(s.path)) } }
                for await (id, size) in group { sizes[id] = size }
            }
        }
    }
}

struct MapView: View {
    @StateObject private var b = Browser()
    @State private var bubbles: [Bubble] = []
    @State private var root = "Application Support"
    private static let roots = [("Application Support", home + "/Library/Application Support"), ("Caches", home + "/Library/Caches"), ("Developer", home + "/Developer")]
        .filter { FileManager.default.fileExists(atPath: $0.1) }

    /// The 14 biggest things, then everything else as one bubble.
    private var shown: [Item] {
        let all = (b.items ?? []).filter { $0.size.bytes > 0 }
        guard all.count > 15 else { return all }
        let rest = all[14...].reduce(Int64(0)) { $0 + $1.size.bytes }
        let other = Item(url: URL(fileURLWithPath: "/dev/null"), label: "Everything else", isDir: false, size: Size(bytes: rest))
        return (all.prefix(14) + [other]).sorted { $0.size.bytes > $1.size.bytes }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Space map").font(titleFont).accessibilityAddTraits(.isHeader)
                    Trail(b: b, first: root)
                }
                Spacer()
                Picker("Start from", selection: $root) { ForEach(Self.roots, id: \.0) { Text($0.0) } }.pickerStyle(.segmented).fixedSize()
            }
            GeometryReader { g in
                let items = shown
                ZStack(alignment: .topLeading) {
                    if bubbles.count == items.count {
                        ForEach(Array(zip(items, bubbles)), id: \.0.id) { item, c in bubble(item, c).position(x: c.x, y: c.y) }
                    }
                    if b.loading { ProgressView("Measuring…").frame(maxWidth: .infinity, maxHeight: .infinity) }
                    else if b.items == nil { AccessNote().frame(maxWidth: .infinity, maxHeight: .infinity) }
                    else if items.isEmpty { Text("Nothing here").frame(maxWidth: .infinity, maxHeight: .infinity) }
                }
                .onChange(of: b.items, initial: true) { bubbles = pack(shown.map { Double($0.size.bytes) }, in: g.size) }
                .onChange(of: g.size) { _, size in bubbles = pack(shown.map { Double($0.size.bytes) }, in: size) }
            }
            Text("Click a bubble to look inside. Nothing can be removed from here.").font(.system(size: 14)).foregroundStyle(Color.soft)
        }
        .padding(.horizontal, 40).padding(.top, 46).padding(.bottom, 22)
        .onChange(of: root, initial: true) {
            guard let path = Self.roots.first(where: { $0.0 == root })?.1 else { return }
            b.show(URL(fileURLWithPath: path), in: Spot(name: "Space map", path: path, verdict: .viewOnly, why: ""))
        }
    }

    private func bubble(_ item: Item, _ c: Bubble) -> some View {
        let other = item.url.path == "/dev/null"
        return Button { if item.isDir { b.open(item.url) } else if !other { reveal(item.url) } } label: {
            Circle().fill(RadialGradient(colors: [.white, hue(item.label)], center: UnitPoint(x: 0.35, y: 0.25), startRadius: 0, endRadius: c.r * 0.9))
                .shadow(color: .black.opacity(0.3), radius: 14, y: 8)
                .overlay {
                    if c.r > 30 {
                        VStack(spacing: 1) {
                            Text(item.label).font(.system(size: min(24, max(12, c.r / 5.5)), weight: .bold)).lineLimit(2).minimumScaleFactor(0.7)
                            Text(item.size.text).font(.system(size: min(19, max(12, c.r / 7)))).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                        }.multilineTextAlignment(.center).foregroundStyle(Color(hex: 0x10153A)).padding(.horizontal, c.r * 0.16)
                    }
                }
                .frame(width: c.r * 2, height: c.r * 2).contentShape(Circle())
        }
        .buttonStyle(.plain).help("\(item.label), \(item.size.text)").accessibilityLabel("\(item.label), \(item.size.text)")
        .contextMenu { if !other { Button("Show in Finder") { reveal(item.url) } } }
    }
}

struct DoneView: View {
    @ObservedObject var m: Model
    var body: some View {
        let o = m.outcome ?? Outcome()
        VStack(spacing: 26) {
            Lamp(width: 220, lit: 1.2) { ZStack { OrbFace(size: 92); Image(systemName: o.count > 0 ? "checkmark" : "exclamationmark").font(.system(size: 40, weight: .bold)).foregroundStyle(Color.ember) }.accessibilityHidden(true) }
            VStack(spacing: 10) {
                Text(o.count > 0 ? "\(fileSize(o.bytes)) moved to the Trash" : "Nothing was moved").font(titleFont).accessibilityAddTraits(.isHeader)
                if o.count > 0 { Text("Empty the Trash to free the space. Until then, everything is still there.").font(.system(size: 17)).foregroundStyle(Color.soft) }
            }
            if !o.failed.isEmpty {
                VStack(spacing: 6) {
                    Text(o.failed.count == 1 ? "1 item couldn't be moved" : "\(o.failed.count) items couldn't be moved").fontWeight(.semibold)
                    ScrollView { Text(o.failed.joined(separator: "\n")).font(.system(size: 13)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxWidth: 560, maxHeight: min(110, CGFloat(o.failed.count) * 20))
                }.padding(16).background(RoundedRectangle(cornerRadius: 16).fill(.black.opacity(0.28)))
            }
            HStack(spacing: 14) {
                if o.count > 0 { Button("Open Trash") { NSWorkspace.shared.open(URL(fileURLWithPath: home + "/.Trash")) }.buttonStyle(Pill(strong: true)) }
                Button("Continue") { m.outcome = nil }.buttonStyle(Pill())
            }
        }.padding(40)
    }
}
