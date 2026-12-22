import Foundation

enum Verdict: String {
    case safe = "Rebuildable", review = "Look first", viewOnly = "View only"
}

struct Spot: Identifiable, Hashable {
    let name: String
    let path: String            // absolute
    let verdict: Verdict
    let why: String
    var whole = false           // the folder itself may be trashed, not just things inside it
    var find: Set<String> = []  // non-empty: list folders with these names anywhere below, instead of children
    var id: String { name }
    var url: URL { URL(fileURLWithPath: path) }
}

let home = FileManager.default.homeDirectoryForCurrentUser.path
private let support = home + "/Library/Application Support"

/// Folder names that apps use for data they can recreate.
let cacheNames: Set<String> = ["Cache", "Caches", "Code Cache", "GPUCache", "CachedData", "DawnCache",
                               "DawnGraphiteCache", "DawnWebGPUCache", "GrShaderCache", "ShaderCache",
                               "CachedExtensionVSIXs", "stremio-cache"]

let spots: [Spot] = [
    Spot(name: "Application Support", path: support, verdict: .review,
         why: "Every app's private data: settings, databases, downloads and caches mixed together. Open a folder to see what is big. Removing an app's whole folder resets that app."),
    Spot(name: "Caches inside App Support", path: support, verdict: .safe,
         why: "Cache folders that apps bury inside Application Support. Apps recreate them. Quit the app first.", find: cacheNames),
    Spot(name: "App caches", path: home + "/Library/Caches", verdict: .safe,
         why: "The official cache folder, including leftover app updaters. Quit the app first."),
    Spot(name: "Project build folders", path: home + "/Developer", verdict: .safe,
         why: "node_modules, .build, .next and .venv in ~/Developer. Reinstall or rebuild to get them back.",
         find: ["node_modules", ".build", ".next", ".venv"]),
    Spot(name: "Aerial wallpaper videos", path: support + "/com.apple.wallpaper/aerials/videos", verdict: .safe,
         why: "4K videos macOS downloads for moving wallpapers and screen savers. They download again if selected."),
    Spot(name: "npm cache", path: home + "/.npm/_cacache", verdict: .safe, why: "Every package version npm has downloaded.", whole: true),
    Spot(name: "npx packages", path: home + "/.npm/_npx", verdict: .safe, why: "Tools you once ran with npx.", whole: true),
    Spot(name: "Bun cache", path: home + "/.bun/install/cache", verdict: .safe, why: "Every package version Bun has downloaded.", whole: true),
    Spot(name: "pnpm store", path: home + "/Library/pnpm/store", verdict: .safe,
         why: "Shared package store. Files may be hard linked into projects, so removal can free less than shown. `pnpm store prune` is gentler.", whole: true),
    Spot(name: "Tool caches", path: home + "/.cache", verdict: .review, why: "Command line tools' caches and downloaded runtimes. Some, such as AI models, are slow to download again."),
    Spot(name: "Gradle caches", path: home + "/.gradle/caches", verdict: .safe, why: "Android and Java build downloads.", whole: true),
    Spot(name: "Ollama models", path: home + "/.ollama/models", verdict: .viewOnly, why: "Downloaded AI models. Remove them with `ollama list` and `ollama rm <name>` so the index stays correct."),
    Spot(name: "Xcode DerivedData", path: home + "/Library/Developer/Xcode/DerivedData", verdict: .safe, why: "Xcode build output and indexes."),
    Spot(name: "Xcode Archives", path: home + "/Library/Developer/Xcode/Archives", verdict: .review, why: "Past release builds. You need these to read crash reports from shipped versions."),
    Spot(name: "iOS DeviceSupport", path: home + "/Library/Developer/Xcode/iOS DeviceSupport", verdict: .safe, why: "Debug symbols for each iOS version you have connected."),
    Spot(name: "iOS Simulators", path: home + "/Library/Developer/CoreSimulator", verdict: .viewOnly, why: "Virtual iPhones. Remove with `xcrun simctl delete unavailable`."),
    Spot(name: "iPhone and iPad backups", path: support + "/MobileSync/Backup", verdict: .viewOnly, why: "Often huge. Delete from Finder with the device selected, under Manage Backups."),
    Spot(name: "Docker", path: home + "/Library/Containers/com.docker.docker", verdict: .viewOnly, why: "Images, containers and volumes. Use `docker system prune`."),
    Spot(name: "Sandboxed app data", path: home + "/Library/Containers", verdict: .viewOnly, why: "Application Support for sandboxed apps. Holds real documents, so clear it from inside each app."),
    Spot(name: "Logs", path: home + "/Library/Logs", verdict: .safe, why: "App logs and crash reports."),
    Spot(name: "Downloads", path: home + "/Downloads", verdict: .review, why: "Old installers and zips. These are your files, so check each one."),
    Spot(name: "Trash", path: home + "/.Trash", verdict: .viewOnly, why: "Still uses disk space until you empty it in Finder."),
    Spot(name: "Shared app data", path: "/Library/Application Support", verdict: .viewOnly, why: "Application Support for all users. Use each app's own uninstaller."),
    Spot(name: "Homebrew", path: "/opt/homebrew", verdict: .viewOnly, why: "Installed packages. `brew cleanup` removes old versions."),
    Spot(name: "System temp files", path: "/private/var/folders", verdict: .viewOnly, why: "macOS clears this itself. A restart usually shrinks it."),
    Spot(name: "Swap and sleep image", path: "/private/var/vm", verdict: .viewOnly, why: "Memory written to disk. A restart shrinks it."),
]

/// Apple-owned folders that don't carry a com.apple. prefix.
private let appleNames: Set<String> = ["addressbook", "callhistorydb", "callhistorytransactions", "clouddocs", "crashreporter",
    "diskimages", "dock", "facetime", "fileprovider", "icloud", "icdd", "identityservicesd", "knowledge",
    "mobilesync", "syncservices", "trustedpeershelper", "cloudkit"]

/// The only gate in front of the Trash. Allowlist: strictly inside a non-view-only spot, or a `whole` spot itself.
func canTrash(_ url: URL, in spot: Spot) -> Bool {
    guard spot.verdict != .viewOnly else { return false }
    // Resolve the parent only: trashing a symlink must hit the link, but a linked parent must not lead outside.
    let clean = url.standardizedFileURL
    let path = clean.deletingLastPathComponent().resolvingSymlinksInPath().appendingPathComponent(clean.lastPathComponent).path
    let root = spot.url.resolvingSymlinksInPath().path
    if path == root { return spot.whole }
    guard path.hasPrefix(root + "/") else { return false }
    let parts = path.dropFirst(root.count + 1).split(separator: "/").map { $0.lowercased() }
    if !spot.find.isEmpty, !parts.contains(where: { p in spot.find.contains { $0.lowercased() == p } }) { return false }
    return !parts.contains { $0.hasPrefix("com.apple.") } && !appleNames.contains(parts[0])
}

/// A card on the results screen: one or more rebuildable spots shown together.
struct Kind: Identifiable {
    let name: String, icon: String, color: UInt32, what: String
    let spotNames: [String]
    let developer: Bool
    var id: String { name }
    var spots: [Spot] { Lantern.spots.filter { spotNames.contains($0.name) } }
}

let kinds: [Kind] = [
    Kind(name: "Package downloads", icon: "shippingbox", color: 0xFF8F5A, what: "Bun, npm, pnpm and other package managers",
         spotNames: ["npm cache", "npx packages", "Bun cache", "pnpm store", "Gradle caches"], developer: true),
    Kind(name: "Project build folders", icon: "hammer", color: 0xFF7F8C, what: "node_modules, .build, .next and .venv",
         spotNames: ["Project build folders"], developer: true),
    Kind(name: "App caches", icon: "square.stack.3d.up", color: 0xFFC04D, what: "Browsers, chat apps, editors and old updaters",
         spotNames: ["App caches", "Caches inside App Support", "Logs"], developer: false),
    Kind(name: "Wallpaper videos", icon: "play.rectangle", color: 0xF08AC0, what: "4K clips for moving wallpapers",
         spotNames: ["Aerial wallpaper videos"], developer: false),
    Kind(name: "Xcode leftovers", icon: "wrench.and.screwdriver", color: 0x8FC7FF, what: "Build output and device symbols",
         spotNames: ["Xcode DerivedData", "iOS DeviceSupport"], developer: true),
]

/// Folders inside app data that the app can recreate.
func isRebuildable(_ name: String) -> Bool { cacheNames.contains(name) || name.lowercased() == "logs" }
