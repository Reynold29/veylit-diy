// The clipboard shortcut: your copies open inside the island, with the keyboard, and close again.
// Keeps to a folder of its own, and never writes to the clipboard or presses a key.
import AppKit

var failed = 0
func check(_ what: String, _ ok: Bool) { print(ok ? "  ok    \(what)" : "  FAIL  \(what)"); if !ok { failed += 1 } }

_ = NSApplication.shared
NSApp.setActivationPolicy(.accessory)
let tabFromTheStart = MainActor.assumeIsolated { IslandTab.bar.contains(.clips) }
UserDefaults.standard.removeObject(forKey: "clipHours")   // another suite may have left one
UserDefaults.standard.register(defaults: ["clipsTab": false, "tips": false, "haptics": false])
let folder = FileManager.default.temporaryDirectory.appendingPathComponent("veylit-clip-island-\(UUID().uuidString)")
try! FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

MainActor.assumeIsolated {
    ClipboardModel.testFolder = folder
    let island = IslandModel.shared, clips = ClipboardModel.shared, c = ClipboardController.shared
    let down = 125, up = 126, esc = 53
    @MainActor func press(_ key: Int) { _ = c.handle(keyCode: key, command: false, shift: false, option: false, characters: nil) }
    func item(_ text: String, _ age: Double, pinned: Bool = false) -> ClipItem {
        var i = ClipItem(kind: .text, text: text); i.date = Date().addingTimeInterval(-age); i.pinned = pinned; return i
    }
    clips.items = [item("pinned, old", 500, pinned: true), item("newest", 1), item("older", 60)]
    let controller = IslandController()

    check("the Clipboard tab is there from the start", tabFromTheStart)
    check("switched off, it isn't", !IslandTab.bar.contains(.clips))
    UserDefaults.standard.register(defaults: ["clipsTab": true])
    check("switched on, it is", island.bar.contains(.clips))
    let few = clips.items
    clips.items = (0..<120).map { item("copy \($0)", Double($0)) }
    controller.open(.clips)
    check("the tab has the whole history, without taking the keyboard", clips.shown.count == 120 && clips.shown.first?.text == "copy 0" && !clips.inIsland)
    check("as big as with the shortcut", island.expandedContentHeight == ClipsCard.tall)
    clips.query = "left in the window"
    check("a search in the window doesn't hide anything here", clips.shown.count == 120)
    c.toggleInIsland()
    check("the shortcut then takes the keyboard, and stays open", clips.inIsland && island.mode == .expanded)
    // Past copies, and where and when each was copied.
    let day = 86_400.0
    clips.items = [item("6 days", 6 * day), item("8 days", 8 * day), item("8 days, pinned", 8 * day, pinned: true)]
    clips.prune()
    check("copies are kept for 7 days at first", P.clipHours == 168 && clips.newest.map(\.text) == ["6 days", "8 days, pinned"])
    UserDefaults.standard.register(defaults: ["clipHours": 0.0])
    clips.items = (0..<400).map { item("past \($0)", Double($0) * day) }
    clips.trim(); clips.prune()
    check("or until you clear them, if you choose that", clips.newest.count == 400)
    UserDefaults.standard.register(defaults: ["clipHours": 24.0])
    clips.items = [item("new", 60), item("old", 3 * day), item("old, pinned", 3 * day, pinned: true)]
    clips.prune()
    check("a shorter limit spares pinned ones, too", clips.newest.map(\.text) == ["new", "old, pinned"])
    UserDefaults.standard.register(defaults: ["clipHours": 0.0])
    clips.items = (0...ClipboardModel.most).map { item("many \($0)", Double($0)) }
    clips.trim()
    check("the oldest go when there are very many", clips.items.count == ClipboardModel.most && clips.items.last?.text == "many \(ClipboardModel.most - 1)")
    let began = Date(); _ = clips.newest
    let took = Date().timeIntervalSince(began) * 1000
    print("        newest of \(ClipboardModel.most): \(String(format: "%.1f", took)) ms")
    check("a full history is still quick to show", took < 50)
    let cal = Calendar.current, noon = cal.date(from: DateComponents(year: 2026, month: 6, day: 17, hour: 12))!
    func at(_ d: Int, _ m: Int = 6, _ y: Int = 2026) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: 9, minute: 5))! }
    let time = at(17).formatted(date: .omitted, time: .shortened)
    check("today and yesterday by name, with the time", ClipItem.when(at(17), now: noon) == "Today, \(time)" && ClipItem.when(at(16), now: noon) == "Yesterday, \(time)")
    check("other days by date, with the time", ClipItem.when(at(3), now: noon).contains("3") && ClipItem.when(at(3), now: noon).hasSuffix(", \(time)") && !ClipItem.when(at(3), now: noon).contains("2026"))
    check("other years say so", ClipItem.when(at(3, 6, 2025), now: noon).contains("2025"))
    var fromFinder = item("x", 0); fromFinder.appBundleID = "com.apple.finder"
    check("each says which app it's from", fromFinder.origin.hasPrefix("Finder · Today, "))
    fromFinder.appBundleID = "no.such.app"
    check("an app that's gone is left out", fromFinder.origin.hasPrefix("Today, "))
    controller.collapse(); clips.items = few
    UserDefaults.standard.register(defaults: ["clipsTab": false])

    c.toggleInIsland()
    check("the shortcut opens the island on Clipboard", island.mode == .expanded && island.tab == .clips && clips.inIsland)
    check("and not the window", !clips.visible)
    check("the tab shows while it's open, even when it's switched off", island.bar.contains(.clips))
    check("the newest copy comes first, and is chosen", clips.shown.first?.text == "newest" && clips.selection == 0)
    check("it's tall enough for the search and four copies", island.expandedContentHeight == ClipsCard.tall && ClipsCard.tall > ClipsCard.short)
    press(down); check("↓ moves down", clips.selection == 1)
    press(up); press(up); check("↑ stops at the top", clips.selection == 0)
    clips.query = "old"
    check("typing searches", clips.shown.map(\.text) == ["pinned, old", "older"])
    press(esc); check("esc clears the search first", clips.query.isEmpty && clips.inIsland)
    Activities.shared.privacy = true
    press(down); check("keys do nothing while Privacy hides the copies", clips.selection == 0)
    Activities.shared.privacy = false
    press(esc); check("then esc closes the island", island.mode == .compact && !clips.inIsland)
    check("the tab goes away again", island.relevantTab != .clips)

    c.toggleInIsland(); c.toggleInIsland()
    check("the shortcut closes it, too", island.mode == .compact && !clips.inIsland)

    controller.open(.shelf); c.toggleInIsland()
    check("it moves over from another tab", island.mode == .expanded && island.tab == .clips && clips.inIsland)
    island.select(.shelf)
    check("another tab lets go of the keyboard", !clips.inIsland && island.mode == .expanded)
    controller.collapse()

    controller.panel.orderOut(nil)
    try? FileManager.default.removeItem(at: folder)
    print(failed == 0 ? "All clipboard island checks passed." : "\(failed) failed."); exit(failed == 0 ? 0 : 1)
}
