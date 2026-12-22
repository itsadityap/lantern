import Foundation

struct Item: Identifiable, Hashable {
    let url: URL
    let label: String
    let isDir: Bool
    let size: Size
    var id: String { url.path }
}

struct Size: Hashable {
    var bytes: Int64 = 0
    var denied = 0      // folders we weren't allowed to read
    var text: String { bytes.formatted(.byteCount(style: .file)) }
}

/// Space allocated on disk. Stays on one volume, never follows symlinks, counts hard links once.
/// ponytail: APFS clones are counted in full (as du does), so freed space can be lower than shown.
func measure(_ path: String) -> Size {
    var out = Size()
    guard let c = strdup(path) else { return out }
    defer { free(c) }
    var argv: [UnsafeMutablePointer<CChar>?] = [c, nil]
    guard let fts = fts_open(&argv, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nil) else { return out }
    defer { fts_close(fts) }
    var linked = Set<UInt64>()
    while let e = fts_read(fts) {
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
func findDirs(_ names: Set<String>, under root: URL) -> [URL] {
    guard let c = strdup(root.path) else { return [] }
    defer { free(c) }
    var argv: [UnsafeMutablePointer<CChar>?] = [c, nil]
    guard let fts = fts_open(&argv, FTS_PHYSICAL | FTS_XDEV | FTS_NOCHDIR, nil) else { return [] }
    defer { fts_close(fts) }
    var hits: [URL] = []
    while let e = fts_read(fts) {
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
func contents(of folder: URL, in spot: Spot) -> [Item]? {
    let searching = !spot.find.isEmpty && folder.path == spot.path
    let urls: [URL]
    if searching {
        urls = findDirs(spot.find, under: folder)
    } else {
        guard let kids = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else { return nil }
        urls = kids
    }
    let prefix = folder.path.count + 1
    return parallelMap(urls) { u in
        Item(url: u, label: searching ? String(u.path.dropFirst(prefix)) : u.lastPathComponent, isDir: isRealDir(u), size: measure(u.path))
    }.sorted { $0.size.bytes > $1.size.bytes }
}

func spotSize(_ s: Spot) -> Size {
    guard !s.find.isEmpty else { return measure(s.path) }
    return parallelMap(findDirs(s.find, under: s.url)) { measure($0.path) }
        .reduce(into: Size()) { $0.bytes += $1.bytes; $0.denied += $1.denied }
}
