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

    try! fm.createDirectory(at: root.appendingPathComponent("com.apple.foo"), withIntermediateDirectories: true)
    try! data.write(to: root.appendingPathComponent("com.apple.foo/c"))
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
    check(kinds.flatMap(\.spots).count == kinds.flatMap(\.spotNames).count, "every card names real spots")
    check(Set(kinds.flatMap(\.spotNames)) == Set(spots.filter { $0.verdict == .safe }.map(\.name)), "cards cover exactly the rebuildable spots")
    check(clearable(open)?.contains { $0.label == "com.apple.foo" } == false, "protected items never offered")
    let stop = StopToken(); stop.stop()
    check(findDirs(["node_modules"], under: root, stop).isEmpty, "stop ends a scan")

    let rows = ["a", "b", "c", "d", "e"]
    func tick(_ on: Set<String>, _ id: String, _ anchor: String?, _ shift: Bool, _ cmd: Bool) -> Set<String> { ticks(on, clicking: id, anchor: anchor, order: rows, shift: shift, command: cmd) }
    check(tick(["a"], "c", "a", false, false) == ["a", "c"] && tick(["a", "c"], "c", "a", false, true) == ["a"], "click and command-click flip one")
    check(tick(["b"], "d", "b", true, false) == ["b", "c", "d"] && tick(["d"], "b", "d", true, false) == ["b", "c", "d"], "shift ticks a range both ways")
    check(tick(["a", "c", "e"], "d", "b", true, false) == ["a", "e"], "shift unticks from an unticked start")
    check(tick(["a"], "d", "b", true, true) == ["a", "b", "c", "d"], "command-shift always adds")
    check(tick([], "b", nil, true, false) == ["b"] && tick([], "b", "gone", true, false) == ["b"], "shift without a start flips one")

    let area = CGSize(width: 900, height: 540)
    let circles = pack([8.7, 5.8, 3.6, 3.5, 2, 1.5, 1.3, 0.85, 0.5, 0], in: area)
    check(circles.count == 10, "all bubbles placed")
    for (i, a) in circles.enumerated() {
        check(a.x - a.r >= 0 && a.y - a.r >= 0 && a.x + a.r <= area.width && a.y + a.r <= area.height, "bubble inside")
        for b in circles[(i + 1)...] { check(hypot(a.x - b.x, a.y - b.y) >= a.r + b.r, "bubbles don't overlap") }
    }
    check(Updater.isNewer("1.0.10", than: "1.0.9") && !Updater.isNewer("1.0", than: "1.0.0") && !Updater.isNewer("1.0.0", than: "1.1.0"), "version compare")
    print("selftest ok")
}
