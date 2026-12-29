import AppKit
import FoundationModels

/// "Discord keeps launching by itself": works out which of the Mac's own pages or tools you need, opens it, and remembers for next time.
/// The AI only ever picks a name from this list. It can't make up steps of its own. The Windows app has the same thing in Knack.cs.
enum Knack {
    static let none = "none of these"
    /// The name the AI picks, and the words that open its page in Control.
    static let list: [(String, String)] = [
        ("wifi", "wifi"), ("bluetooth", "bluetooth"), ("vpn and network", "network"), ("wallpaper", "wallpaper"), ("appearance and dark mode", "appearance"), ("lock screen", "lock screen"), ("dock, menu bar and hot corners", "dock"), ("sound", "sound"), ("display size and brightness", "display"), ("night shift", "night shift"),
        ("mouse", "mouse"), ("trackpad", "trackpad"), ("keyboard, typing and autocorrect", "keyboard"), ("accessibility and text size", "text size"), ("battery and sleep", "battery"), ("notifications", "notifications"), ("focus and do not disturb", "do not disturb"), ("passwords and touch id", "touch id"), ("users", "users"), ("date and time", "date"),
        ("language and region", "language"), ("default browser", "dock"), ("login items and startup apps", "startup"), ("storage and disk space", "storage"), ("software update", "update"), ("printers and scanners", "print"), ("privacy and permissions", "privacy"), ("spotlight search", "spotlight"), ("siri", "siri"), ("screen saver", "screen saver"),
        ("about this mac", "this mac"), ("airdrop and handoff", "airdrop"), ("show hidden files", "!hidden"), ("show file extensions", "!ext"), ("activity monitor", "!tasks")]
    static let shown = [("i can't hear anything", "sound"), ("make the letters easier to read", "accessibility and text size"), ("the clock is wrong", "date and time"), ("bake me a cake", none), ("discord keeps launching by itself", "login items and startup apps"), ("why is my laptop so slow", "activity monitor"), ("write a film script", none), ("let slack record my screen", "privacy and permissions")]
    static let rules = "You know every setting on a Mac computer. Someone says what they want or what's bothering them. Reply with the one page or tool where that can be changed or seen, copied exactly from the list. People rarely use the page's name, so think about what they mean. Only when it has nothing to do with the computer itself, reply: \(none)\nPages: \(list.map(\.0).joined(separator: "; ")); \(none)"

    private static func has(_ s: String, _ p: String) -> Bool { s.range(of: "(?i)" + p, options: .regularExpression) != nil }
    private static func tidy(_ s: String) -> String { Rules.tidy(s).lowercased() }
    private static var known: [String: String] { get { UserDefaults.standard.dictionary(forKey: "learned") as? [String: String] ?? [:] } set { UserDefaults.standard.set(newValue, forKey: "learned") } }

    /// "show file extensions", or something it has learned. Nil when it has to think.
    static func quick(_ text: String) -> String? {
        let t = tidy(text)
        if has(t, "^(?:show|unhide|turn on|enable|hide|turn off|disable|stop showing)(?: me)?(?: the| my| all)? file(?: ?name)? (?:extensions?|endings?)(?: (?:in|on) .+)?$") { return "show file extensions" }
        if has(t, "^(?:show|unhide|turn on|enable|hide|turn off|disable|stop showing)(?: me)?(?: the| my| all)? hidden (?:files?|folders?|items)(?: and (?:files|folders))?(?: (?:in|on) .+)?$") { return "show hidden files" }
        return known[t]
    }
    /// True when Sarathi isn't sure what you meant, so it's worth asking the AI for the right page.
    static func wonders(_ text: String) -> Bool {
        if text.count > 160 { return false }; if has(text, "^(?:please )?(?:add|set up|connect|install) (?:an?|my|the|another|new)\\b.*\\b(?:keyboard|language|printer|scanner|fingerprint|user|account)$") { return true }
        if Rules.parse(text) != nil || Rules.parts(text).count != 1 || Brain.isQuestion(text) || has(text, "\\?$|^(?:please )?(?:delete|call|phone|pay|book|order|buy|post|send|can|could|will|would|tell|write|give|hi|hello|hey|thank)\\b") { return false }
        guard let g = TinyBrain.guess(text) else { return true }; if g.skill == "brightness" { return !has(text, "\\b(?:bright|dim|dark|light)") }; if g.skill == "close_app" { return !has(text, "\\b(?:close|quit|exit|shut|kill|done with|finished with)") }
        return g.sure < 0.6 || ["cannot_do", "settings", "question"].contains(g.skill)
    }
    static func find(_ text: String) async -> String? {
        if let q = quick(text) { return q }
        guard let r = await AppleAI.choose(rules, shown, text, list.map(\.0) + [none]), r != none else { return nil }
        if !r.hasPrefix("show ") { var k = known; if k.count > 500 { k = [:] }; k[tidy(text)] = r; known = k }; return r
    }
    /// What to do about a request, better understood when that's possible.
    static func plan(_ text: String) async throws -> [Brain.Plan] {
        if let q = quick(text) { return [.act(.mac("knack", q, 0))] }
        if Cloud.ready, Cloud.unsure(text), let p = try await Cloud.plan(text) { return p }
        if wonders(text), let p = await find(text) { return [.act(.mac("knack", p, 0))] }
        try Task.checkCancellation(); return try await Brain.plan(text)
    }
    static func go(_ page: String) -> String {
        guard let to = list.first(where: { $0.0 == page })?.1 else { return "I don't know that page." }
        func finder() { NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser) }
        switch to {
        case "!hidden": finder(); return "Here's Finder. Press Command, Shift and the full stop key together to show or hide hidden files."
        case "!ext": finder(); return "Here's Finder. Press Command and the comma key, click Advanced, and tick “Show all filename extensions”."
        case "!tasks": NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")); return "Here's Activity Monitor. Click CPU or Memory to see the busiest apps at the top."
        default:
            guard let p = Control.anyPage(to), let u = URL(string: "x-apple.systempreferences:" + p) else { return "I don't know that page." }
            NSWorkspace.shared.open(u); return page == "default browser" ? "It's on this page, under “Default web browser”." : "Here's \(page) in System Settings. You can change it there."
        }
    }
}

/// Hands back whichever comes first: the answer, the time limit, or you changing your mind.
final class Once<T>: @unchecked Sendable {
    private let lock = NSLock(); private var wait: CheckedContinuation<T, Error>?, early: Result<T, Error>?, over = false, work: Task<Void, Never>?
    func begin(_ c: CheckedContinuation<T, Error>, _ make: () -> Task<Void, Never>) {
        lock.lock(); if let e = early { lock.unlock(); c.resume(with: e); return }; wait = c; lock.unlock()
        let t = make(); lock.lock(); let late = over; work = t; lock.unlock(); if late { t.cancel() }
    }
    func end(_ r: Result<T, Error>) {
        lock.lock(); if over { lock.unlock(); return }; over = true; let c = wait, t = work; wait = nil; if c == nil { early = r }; lock.unlock()
        c?.resume(with: r); if case .failure = r { t?.cancel() }
    }
}
