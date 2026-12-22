import Foundation

struct Item: Identifiable, Hashable {
    let url: URL
    let label: String
    let isDir: Bool
    let size: Size
    var id: String { url.path }
}

/// Lets the Stop button end a scan that is running on other threads.
final class StopToken: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    var isStopped: Bool { lock.lock(); defer { lock.unlock() }; return stopped }
    func stop() { lock.lock(); stopped = true; lock.unlock() }
}

struct Size: Hashable {
    var bytes: Int64 = 0
    var denied = 0      // folders we weren't allowed to read
    var text: String { bytes.formatted(.byteCount(style: .file)) }
}

/// Space allocated on disk. Stays on one volume, never follows symlinks, counts hard links once.
/// ponytail: APFS clones are counted in full (as du does), so freed space can be lower than shown.
func measure(_ path: String, _ stop: StopToken? = nil) -> Size {
    var out = Size()
    guard let c = strdup(path) else { return out }
    defer { free(c) }
    var argv: [UnsafeMutablePointer<CChar>?] = [c, nil]
    guard let fts = fts_open(&argv, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nil) else { return out }
    defer { fts_close(fts) }
    var linked = Set<UInt64>()
    var seen = 0
    while let e = fts_read(fts) {
        seen += 1
        if seen % 512 == 0, stop?.isStopped == true { break }
        switch Int32(e.pointee.fts_info) {
        case FTS_DP: continue
        case FTS_DNR: out.denied += 1; continue
        case FTS_ERR, FTS_NS: continue
        default: break
        }
        guard let st = e.pointee.fts_statp?.pointee else { continue }
        if st.st_nlink > 1, st.st_mode & S_IFMT == S_IFREG, !linked.insert(st.st_ino).inserted { continue }
        out.bytes += Int64(st.st_blocks) * 512
    }
    return out
}

private func isRealDir(_ url: URL) -> Bool {
    let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
    return v?.isDirectory == true && v?.isSymbolicLink != true
}

/// Folders with one of `names` below `root`, without looking inside the matches.
func findDirs(_ names: Set<String>, under root: URL, _ stop: StopToken? = nil) -> [URL] {
    guard let c = strdup(root.path) else { return [] }
    defer { free(c) }
    var argv: [UnsafeMutablePointer<CChar>?] = [c, nil]
    guard let fts = fts_open(&argv, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nil) else { return [] }
    defer { fts_close(fts) }
    var hits: [URL] = []
    while let e = fts_read(fts) {
        if stop?.isStopped == true { break }
        guard Int32(e.pointee.fts_info) == FTS_D, e.pointee.fts_level > 0 else { continue }
        let url = URL(fileURLWithPath: String(cString: e.pointee.fts_path), isDirectory: true)
        let hit = names.contains(url.lastPathComponent)
        if hit { hits.append(url) }
        if hit || url.lastPathComponent == ".git" { fts_set(fts, e, FTS_SKIP) }
    }
    return hits
}

func parallelMap<T, R>(_ xs: [T], _ f: @escaping (T) -> R) -> [R] {
    var out = [R?](repeating: nil, count: xs.count)
    let lock = NSLock()
    DispatchQueue.concurrentPerform(iterations: xs.count) { i in
        let r = f(xs[i])
        lock.lock(); out[i] = r; lock.unlock()
    }
    return out.map { $0! }
}

/// What to list for `folder`; nil when macOS refuses access.
func contents(of folder: URL, in spot: Spot, _ stop: StopToken? = nil) -> [Item]? {
    let searching = !spot.find.isEmpty && folder.path == spot.path
    let urls: [URL]
    if searching {
        urls = findDirs(spot.find, under: folder, stop)
    } else {
        guard let kids = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return nil }
        urls = kids
    }
    let prefix = folder.path.count + 1
    return parallelMap(urls) { u in
        Item(url: u, label: searching ? String(u.path.dropFirst(prefix)) : u.lastPathComponent, isDir: isRealDir(u), size: measure(u.path, stop))
    }.sorted { $0.size.bytes > $1.size.bytes }
}

func spotSize(_ s: Spot) -> Size {
    guard !s.find.isEmpty else { return measure(s.path) }
    return parallelMap(findDirs(s.find, under: s.url)) { measure($0.path) }
        .reduce(into: Size()) { $0.bytes += $1.bytes; $0.denied += $1.denied }
}

/// Everything in a rebuildable spot that Lantern is allowed to remove; nil when macOS refuses access.
func clearable(_ s: Spot, _ stop: StopToken? = nil) -> [Item]? {
    if s.whole { return [Item(url: s.url, label: s.name, isDir: true, size: measure(s.path, stop))] }
    return contents(of: s.url, in: s, stop)?.filter { canTrash($0.url, in: s) && $0.size.bytes > 0 }
}
