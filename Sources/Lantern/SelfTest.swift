import Foundation

private func check(_ ok: Bool, _ what: String) { if !ok { print("FAIL: \(what)"); exit(1) } }

/// Runs on every build: the Trash gate and the size counter. Touches only its own temp folder.
func selftest() {
    let fm = FileManager.default
    let tmp = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("lantern-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: tmp) }
    let root = tmp.appendingPathComponent("root"), outside = tmp.appendingPathComponent("outside")
    let nm = root.appendingPathComponent("p/node_modules")
    try! fm.createDirectory(at: nm, withIntermediateDirectories: true)
    try! fm.createDirectory(at: outside, withIntermediateDirectories: true)
    let file = nm.appendingPathComponent("a"), data = Data(count: 1_000_000)
    try! data.write(to: file); try! data.write(to: outside.appendingPathComponent("b"))
    let one = measure(root.path).bytes
    check(one >= 1_000_000 && one < 1_200_000, "size of one file")
    try! fm.linkItem(at: file, to: nm.appendingPathComponent("hard"))
    try! fm.createSymbolicLink(at: root.appendingPathComponent("link"), withDestinationURL: outside)
    check(measure(root.path).bytes < 1_200_000, "hard links counted once, symlinks not followed")

    let open = Spot(name: "t", path: root.path, verdict: .review, why: "")
    let whole = Spot(name: "t", path: root.path, verdict: .safe, why: "", whole: true)
    let locked = Spot(name: "t", path: root.path, verdict: .viewOnly, why: "")
    let search = Spot(name: "t", path: root.path, verdict: .safe, why: "", find: ["node_modules"])
    func at(_ s: String) -> URL { root.appendingPathComponent(s) }
    check(canTrash(at("Slack"), in: open), "child allowed")
    check(!canTrash(root, in: open), "root refused")
    check(canTrash(root, in: whole), "whole root allowed")
    check(!canTrash(at("Slack"), in: locked), "view only refused")
    check(!canTrash(at("../outside"), in: open), "dot-dot escape refused")
    check(!canTrash(at("link/b"), in: open), "symlink escape refused")
    check(!canTrash(URL(fileURLWithPath: root.path + "-evil/x"), in: open), "sibling prefix refused")
    check(!canTrash(at("com.apple.foo/x"), in: open), "Apple data refused")
    check(!canTrash(at("AddressBook"), in: open), "contacts refused")
    check(canTrash(nm, in: search) && !canTrash(at("p"), in: search), "search spot limited to matches")
    check(contents(of: root, in: search)?.map(\.label) == ["p/node_modules"], "search finds match")
    check(Updater.isNewer("1.0.10", than: "1.0.9") && !Updater.isNewer("1.0", than: "1.0.0") && !Updater.isNewer("1.0.0", than: "1.1.0"), "version compare")
    print("selftest ok")
}
