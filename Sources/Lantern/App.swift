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
            ContentView().environment(updater).frame(minWidth: 1040, minHeight: 680).preferredColorScheme(.dark)
                .onAppear { updater.startChecking() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1200, height: 760)
        .commands {
            CommandGroup(after: .appInfo) { Button("Check for Updates…") { updater.checkFromMenu() } }
        }
    }
}

struct ContentView: View {
    @StateObject private var m = Model()
    @Environment(Updater.self) private var updater

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(m: m)
            ZStack {
                if m.outcome != nil { DoneView(m: m) }
                else {
                    switch m.section {
                    case .overview:
                        switch m.phase { case .start: StartView(m: m); case .scanning: ScanningView(m: m); case .results: ResultsView(m: m) }
                    case .appData: AppDataView(m: m)
                    case .caches: ReviewView(m: m, title: "Caches", kinds: kinds.filter { !$0.developer })
                    case .developer: ReviewView(m: m, title: "Developer", kinds: kinds.filter(\.developer))
                    case .map: MapView()
                    case .more: MoreView(m: m)
                    }
                }
                if m.clearing { ProgressView("Moving to the Trash…").padding(28).background(RoundedRectangle(cornerRadius: 18).fill(.black.opacity(0.75))) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).disabled(m.clearing)
        }
        .foregroundStyle(.white)
        .background(TitleBarArea())
        .background(Glow(section: m.section, done: m.outcome != nil))
        .overlay(alignment: .top) { TitleBarArea().frame(height: 40) }
        .overlay(alignment: .topTrailing) { updateButton.padding(.trailing, 16).padding(.top, 8) }
        .ignoresSafeArea()
        .confirmationDialog("Move \(m.pending.count == 1 ? "“\(m.pending[0].item.label)”" : "\(m.pending.count) items") (\(fileSize(Model.sum(m.pending)))) to the Trash?",
                            isPresented: Binding(get: { !m.pending.isEmpty }, set: { if !$0 { m.pending = [] } }), presenting: m.pending) { picks in
            Button("Move to Trash", role: .destructive) { m.clear(picks) }
        } message: { picks in
            let top = picks.sorted { $0.item.size.bytes > $1.item.size.bytes }.prefix(5).map { "\($0.item.label), \($0.item.size.text)" }
            Text(top.joined(separator: "\n") + (picks.count > 5 ? "\nand \(picks.count - 5) more" : "") + "\n\nQuit the apps that use these first. Space is freed when you empty the Trash.")
        }
    }

    @ViewBuilder private var updateButton: some View {
        if updater.state == .installing { HStack { ProgressView().controlSize(.small); Text("Updating…") } }
        else if let release = updater.available {
            Button { updater.confirm(release) } label: { Label("Update to \(release.version)", systemImage: "arrow.down.circle") }.buttonStyle(Pill(strong: true))
        }
    }
}

struct Sidebar: View {
    @ObservedObject var m: Model
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Section.allCases) { s in
                let on = m.section == s
                Button { m.outcome = nil; m.section = s } label: {
                    HStack(spacing: 12) {
                        Image(systemName: s.icon).font(.system(size: 16, weight: .medium)).foregroundStyle(on ? Color.amber : .white).frame(width: 22)
                        Text(s.rawValue).font(.system(size: 15, weight: on ? .semibold : .medium))
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14).frame(height: 42)
                    .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(on ? 0.18 : 0))).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer()
            VStack(alignment: .leading, spacing: 8) {
                GeometryReader { g in
                    Capsule().fill(.white.opacity(0.22))
                    Capsule().fill(Color.amber).frame(width: g.size.width * m.used)
                }.frame(height: 6).accessibilityHidden(true)
                Text(m.free).font(.system(size: 12)).foregroundStyle(Color.soft)
            }.padding(.horizontal, 8)
        }
        .padding(.horizontal, 14).padding(.top, 58).padding(.bottom, 20)
        .frame(width: 212).background(.black.opacity(0.26))
        .disabled(m.clearing)
    }
}

/// Acts as the hidden title bar: double-click fills the screen (per the system setting), drag moves the window.
struct TitleBarArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Area() }
    func updateNSView(_ v: NSView, context: Context) {}

    final class Area: NSView {
        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            guard event.clickCount == 2 else { return window.performDrag(with: event) }
            switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
            case "Minimize": window.performMiniaturize(nil)
            case "None": break
            default: window.performZoom(nil)
            }
        }
    }
}
