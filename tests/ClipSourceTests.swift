// Where copies came from: tidying what apps report, and writing it out.
// Works on made-up titles and addresses; reads nothing on your Mac.

import Foundation

var failures = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "  ok  \(what)" : "FAIL  \(what)"); if !ok { failures += 1 } }
let chrome = "com.google.Chrome", utc = TimeZone(identifier: "UTC")!

print("Tidying")
check(ClipSource.tidy("A - B - Google Chrome - Work", app: chrome) == "A - B", "drops the browser and profile, keeps dashes in the title")
check(ClipSource.tidy("Page — Mozilla Firefox", app: "org.mozilla.firefox") == "Page" && ClipSource.tidy(" ", app: nil) == nil, "Firefox, and nothing at all")
check(ClipSource.web("https://u:p@example.org/a?utm_source=x&id=5&fbclid=z#part") == "https://example.org/a?id=5#part", "drops tracking and passwords, keeps the rest")
check(ClipSource.web("https://example.org/a?utm_source=x") == "https://example.org/a", "leaves no lone question mark")
check(ClipSource.web("chrome://settings") == nil && ClipSource.web("file:///a.pdf") == nil && ClipSource.web(nil) == nil, "only web pages")
check(ClipSource.path("file:///Users/x/My%20Papers/report.pdf") == "/Users/x/My Papers/report.pdf", "file paths")
check(ClipSource.page("report.pdf – Page 3 of 10") == 3 && ClipSource.page("Homepage 3 of 4") == nil, "page numbers")
check(ClipSource.from(app: chrome, title: "News - Google Chrome (Incognito)", address: "https://example.org") == nil, "nothing from a private window")
check(ClipSource.from(app: nil, title: nil, address: nil) == nil, "nothing when nothing is known")

print("Writing out")
let web = ClipSource.from(app: chrome, title: "EdTech in Schools - Google Chrome", address: "https://www.example.org/a")!
let pdf = ClipSource.from(app: "com.apple.Preview", title: "report.pdf – Page 3 of 10", address: "file:///Users/x/report.pdf")!
check(web.name == "EdTech in Schools" && web.detail == "example.org" && pdf.name == "report.pdf" && pdf.detail == "p. 3", "short names")
check(web.quoted(" Hi ") == "“Hi”\n— EdTech in Schools, https://www.example.org/a" && pdf.quoted("Hi") == "“Hi”\n— report.pdf, p. 3", "with its source")
let day = Date(timeIntervalSince1970: 0)
check(web.reference(copied: day, zone: utc) == "EdTech in Schools. example.org. https://www.example.org/a (accessed 1 January 1970).", "a web reference")
check(pdf.reference(copied: day, zone: utc) == "report.pdf, p. 3 (copied 1 January 1970).", "a file reference")
check((try? JSONDecoder().decode(ClipSource.self, from: JSONEncoder().encode(web))) == web, "saves and loads")

print("The line under each copy")
let cal = Calendar.current, noon = cal.date(from: DateComponents(year: 2026, month: 6, day: 17, hour: 12))!
func at(_ d: Int, _ m: Int = 6, _ y: Int = 2026) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d, hour: 9, minute: 5))! }
let time = at(17).formatted(date: .omitted, time: .shortened)
check(ClipItem.when(at(17), now: noon) == "Today, \(time)" && ClipItem.when(at(16), now: noon) == "Yesterday, \(time)", "today and yesterday by name, with the time")
check(ClipItem.when(at(3), now: noon).contains("3") && ClipItem.when(at(3), now: noon).hasSuffix(", \(time)") && !ClipItem.when(at(3), now: noon).contains("2026"), "other days by date, with the time")
check(ClipItem.when(at(3, 6, 2025), now: noon).contains("2025"), "other years say so")
MainActor.assumeIsolated {
    var copy = ClipItem(kind: .text, text: "Hi", appBundleID: "com.apple.finder")
    check(copy.origin.hasPrefix("Finder · Today, "), "the app comes first")
    copy.source = web
    check(copy.origin.hasSuffix(" · EdTech in Schools · example.org"), "and the page last, when it's known")
    copy.appBundleID = "no.such.app"
    check(copy.origin.hasPrefix("Today, "), "an app that's gone is left out")
}

print(failures == 0 ? "All passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
