// Checks the updater's decisions and the swap itself. Run with scripts/test.sh.
import Foundation

@MainActor
func check(_ condition: Bool, _ message: String) {
    if !condition { print("FAIL: \(message)"); exit(1) }
}

@MainActor
func runTests() throws {
    // Late progress must not undo "ready" or "failed" (2.2 to 2.5 never installed because of this).
    let u = Updater.shared
    u.state = .downloading(0.2); u.progressed(0.6)
    check(u.state == .downloading(0.6), "progress shows while downloading")
    u.state = .ready("9.9.9"); u.progressed(1)
    check(u.state == .ready("9.9.9"), "late progress leaves ready alone")
    u.state = .failed("x"); u.progressed(1)
    check(u.state == .failed("x"), "late progress leaves a failure alone")
    u.state = .idle

    // This fork updates from its own releases, signed with its own key. The original's must never install over it.
    check(Updater.repo == "Reynold29/veylit-diy", "updates come from this repo")
    check(Updater.publicKey != "+lYPkOmN/f8/XrazY6+cKtyvmlowf8dD5/tR0WFh08M=", "the original project's key isn't trusted")

    check(Updater.isNewer("2.10.0", than: "2.9.9") && !Updater.isNewer("2.5.0", than: "2.5.0") && !Updater.isNewer("2.4.9", than: "2.5"), "version order")
    check(Updater.version(of: URL(fileURLWithPath: "/x/Veylit-2.6.0.dmg")) == "2.6.0", "version from the saved download")

    func away(_ idle: Double, locked: Bool = false, playing: Bool = false, busy: Bool = false) -> Bool {
        Updater.isAway(idle: idle, locked: locked, playing: playing, busy: busy)
    }
    check(!away(60) && away(300), "five minutes away")
    check(away(1, locked: true), "locked counts as away")
    check(!away(600, playing: true) && away(1800, playing: true), "waits longer while something plays")
    check(!away(9999, busy: true) && !away(9999, locked: true, busy: true), "never while something is going on")

    let fm = FileManager.default
    let dir = fm.temporaryDirectory.appendingPathComponent("veylit-swap-\(UUID().uuidString)")
    defer { try? fm.removeItem(at: dir) }
    func app(_ path: String, _ text: String) throws -> URL {
        let url = dir.appendingPathComponent(path)
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        try text.write(to: url.appendingPathComponent("v"), atomically: true, encoding: .utf8)
        return url
    }
    func text(_ url: URL) -> String { (try? String(contentsOf: url.appendingPathComponent("v"), encoding: .utf8)) ?? "missing" }
    let old = try app("Apps/Veylit.app", "old"), new = try app("Updates/Veylit.app", "new")
    try Updater.swap(new, into: old)
    check(text(old) == "new" && !fm.fileExists(atPath: new.path), "swap puts the new one in and clears the old")
    check(try fm.contentsOfDirectory(atPath: dir.appendingPathComponent("Apps").path) == ["Veylit.app"], "swap leaves nothing behind")

    // A folder that can't be written to: it must fail and leave the app as it was.
    let next = try app("Updates/Veylit.app", "newer")
    let apps = dir.appendingPathComponent("Apps").path
    try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: apps)
    var failed = false
    do { try Updater.swap(next, into: old) } catch { failed = true }
    try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: apps)
    check(failed && text(old) == "new", "a failed swap keeps the current app")
    print("Updater tests passed")
}

try MainActor.assumeIsolated { try runTests() }
