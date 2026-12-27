import SwiftUI
import AppKit
import Network

/// Your calendar and Gmail. Both are read only, and off until you add them. Passwords and links are kept in the Keychain.
/// The Windows version of this is windows/src/Post.cs, and tests/calendar.txt checks that both give the same answers.
enum Post {
    static let kinds: Set<String> = ["diary", "diaryadd", "mail"]
    private static let days = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    private static func rx(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: .caseInsensitive) }
    private static func m(_ t: String, _ p: String) -> [String]? {
        let n = t as NSString; guard let x = rx("^(?:\(p))$").firstMatch(in: t, range: NSRange(location: 0, length: n.length)) else { return nil }
        return (0..<x.numberOfRanges).map { x.range(at: $0).location == NSNotFound ? "" : n.substring(with: x.range(at: $0)) }
    }

    // MARK: understanding

    static func parse(_ raw: String) -> Act? {
        let t = raw.replacingOccurrences(of: "’", with: "'")
        let day = "(?: ?(?:on|for|this)? ?(today|tonight|tomorrow|week|monday|tuesday|wednesday|thursday|friday|saturday|sunday))?", thing = "(?:meetings?|events?|class(?:es)?|appointments?|calls?|lessons?|lectures?)"
        func d(_ s: String) -> String { let l = s.lowercased(); return l.isEmpty || l == "tonight" ? "today" : l }
        if let x = m(t, "(?:when(?:'s| is)|what(?:'s| is)|what time(?:'s| is)) (?:my |the )?first \(thing)\(day)") { return .mac("diary", "first " + d(x[1]), 0) }
        if m(t, "(?:when(?:'s| is)|what(?:'s| is)|what time(?:'s| is)) (?:my |the )?next (?:\(thing)|thing)(?: on my calendar)?|what(?:'s| is) next on my (?:calendar|schedule)") != nil { return .mac("diary", "next", 0) }
        if let x = m(t, "am i (free|busy)\(day)(?: at (\\d{1,2})(?::(\\d\\d))? ?(am|pm)?)?") {
            guard var h = Int(x[3]) else { return .mac("diary", "list " + d(x[2]), 0) }
            if h > 23 { return nil }; if x[5].lowercased() == "pm", h < 12 { h += 12 } else if x[5].lowercased() == "am", h == 12 { h = 0 } else if x[5].isEmpty, h < 7 { h += 12 }
            return .mac("diary", "free \(d(x[2])) \(h):\(x[4].isEmpty ? "00" : x[4])", 0)
        }
        if let x = m(t, "(?:what(?:'s| is)|show(?: me)?|check|read)(?: (?:on|in))? (?:my )?(?:calendar|schedule|agenda|meetings)\(day)|(?:what|which) \(thing) do i have(?: on)?\(day)|(?:what|do) (?:do )?i have (?:any(?:thing)?|a|an)? ?(?:\(thing))?(?: ?(?:on|in) my (?:calendar|schedule|agenda))?(?: on)?\(day)") {
            let w = x[1] + x[2] + x[3]; if w.isEmpty, m(t, ".*(?:calendar|schedule|agenda|\(thing)).*") == nil { return nil }; return .mac("diary", "list " + d(w), 0)
        }
        if let x = m(t, "(?:add|put|schedule|create)(?: an?| the)? (?:event |new event )?(.+?) (?:to|on|in|into) my (?:google )?(?:calendar|schedule)\\b ?(.*)") { return .mac("diaryadd", (x[1] + " " + x[2]).trimmingCharacters(in: .whitespaces), 0) }
        if let x = m(t, "schedule (?:an? )?((?:meeting|call|class|appointment|event|lesson)\\b.*)") { return .mac("diaryadd", x[1], 0) }
        let mail = "(?:e-?mails?|gmails?)"
        if m(t, "(?:do i have |have i got |are there |check (?:for )?|show (?:me )?|read (?:me )?|how many )?(?:any |my |the )?(?:new |unread |latest )(?:\(mail)|mail)(?: do i have)?|(?:do i have |any )(?:any )?(?:\(mail)|mail)|check my (?:\(mail)|mail|inbox)|what(?:'s| is) in my (?:inbox|\(mail)|mail)") != nil, m(t, "(?:read|show) .*latest \(mail)") == nil { return .mac("mail", "unread", 0) }
        if let x = m(t, "(?:read|open|show|summari[sz]e)(?: me)? (?:my |the )?(?:latest|last|newest|most recent) (?:e-?mail|mail)(?: from (.+))?|what did (.+) (?:e-?mail|mail)(?: me)?(?: about)?|what does (.+?)'s (?:e-?mail|mail) say") { return .mac("mail", ("read " + x[1] + x[2] + x[3]).trimmingCharacters(in: .whitespaces), 0) }
        if let x = m(t, "(?:do i have |have i got |did i get |is there |are there |show (?:me )?|find (?:me )?|check for )?(?:any |an? |the |my )?(?:new |unread |recent )?(?:\(mail)|mail) (from|about) (.+)") { return .mac("mail", x[1].lowercased() + " " + x[2].replacingOccurrences(of: "^(?:the|my|an?) ", with: "", options: .regularExpression), 0) }
        return nil
    }

    // MARK: the calendar

    struct Event { var title: String, start: Date, end: Date, allDay: Bool, place: String }

    /// Reads a calendar file and works out what happens between two moments, repeats included.
    static func events(_ ics: String, _ from: Date, _ to: Date, _ here: TimeZone) -> [Event] {
        struct Raw { var one: [String: (tag: String, value: String)] = [:], skip: [(String, String)] = [] }
        var all: [Raw] = [], now: Raw?, deep = 0
        for l in ics.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n ", with: "").replacingOccurrences(of: "\n\t", with: "").split(separator: "\n") {
            if l == "BEGIN:VEVENT" { now = Raw(); deep = 0; continue }; if now == nil { continue }
            if l == "END:VEVENT" { all.append(now!); now = nil; continue }
            if l.hasPrefix("BEGIN:") { deep += 1; continue }; if l.hasPrefix("END:") { deep -= 1; continue }; if deep > 0 { continue }   // alarms inside an event
            var quoted = false; guard let c = l.firstIndex(where: { if $0 == "\"" { quoted.toggle() }; return $0 == ":" && !quoted }) else { continue }
            let head = l[..<c], v = String(l[l.index(after: c)...]), k = String(head.prefix { $0 != ";" }).uppercased(), tag = String(head.dropFirst(k.count))
            if k == "EXDATE" { for d in v.split(separator: ",") { now!.skip.append((tag, String(d))) } } else if now!.one[k] == nil { now!.one[k] = (tag, v) }
        }
        func zone(_ tag: String) -> TimeZone { tag.firstMatch(of: #/(?i)TZID="?([^;"]+)/#).flatMap { TimeZone(identifier: String($0.1)) } ?? here }
        func when(_ tag: String, _ v: String) -> (Date, TimeZone, Bool)? {
            let n = v.compactMap(\.wholeNumberValue); guard n.count >= 8 else { return nil }; func i(_ a: Int, _ b: Int) -> Int { n[a..<b].reduce(0) { $0 * 10 + $1 } }
            let day = n.count < 14, z = v.hasSuffix("Z") ? TimeZone(identifier: "UTC")! : day ? here : zone(tag); var c = Calendar(identifier: .gregorian); c.timeZone = z
            return c.date(from: DateComponents(year: i(0, 4), month: i(4, 6), day: i(6, 8), hour: day ? 0 : i(8, 10), minute: day ? 0 : i(10, 12))).map { ($0, z, day) }
        }
        func text(_ s: String) -> String { s.replacingOccurrences(of: "\\n", with: " ").replacingOccurrences(of: "\\N", with: " ").replacingOccurrences(of: "\\,", with: ",").replacingOccurrences(of: "\\;", with: ";").replacingOccurrences(of: "\\\\", with: "\\").trimmingCharacters(in: .whitespaces) }
        var moved: [String: Set<Date>] = [:]; for r in all { if let x = r.one["RECURRENCE-ID"], let u = r.one["UID"]?.value, let d = when(x.tag, x.value) { moved[u, default: []].insert(d.0) } }
        var out: [Event] = []
        for r in all {
            guard let ds = r.one["DTSTART"], let (s, z, day) = when(ds.tag, ds.value), r.one["STATUS"]?.value != "CANCELLED" else { continue }
            var long: TimeInterval = day ? 86400 : 0; if let e = r.one["DTEND"], let d = when(e.tag, e.value) { long = max(0, d.0.timeIntervalSince(s)) }
            else if let p = r.one["DURATION"]?.value.wholeMatch(of: #/P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:\d+S)?)?/#) { func f(_ x: Substring?) -> Double { Double(x ?? "0") ?? 0 }; long = f(p.1) * 604800 + f(p.2) * 86400 + f(p.3) * 3600 + f(p.4) * 60 }
            let title = text(r.one["SUMMARY"]?.value ?? ""), place = text(r.one["LOCATION"]?.value ?? "")
            func put(_ d: Date) { if d < to, d.addingTimeInterval(long) > from || d >= from { out.append(Event(title: title.isEmpty ? "Busy" : title, start: d, end: d.addingTimeInterval(long), allDay: day, place: place)) } }
            guard let rule = r.one["RRULE"]?.value, r.one["RECURRENCE-ID"] == nil else { put(s); continue }
            var off = Set(r.skip.compactMap { when($0.0, $0.1)?.0 }); off.formUnion(moved[r.one["UID"]?.value ?? ""] ?? [])
            for d in repeats(rule, s, z, from.addingTimeInterval(-long), to, { when("", $0)?.0 }) where !off.contains(d) { put(d) }
        }
        return out.sorted { a, b in a.allDay != b.allDay ? !a.allDay : (a.start, a.title) < (b.start, b.title) }
    }
    /// The moments a repeating event falls on, from its rule.
    private static func repeats(_ rule: String, _ s: Date, _ z: TimeZone, _ from: Date, _ to: Date, _ read: (String) -> Date?) -> [Date] {
        var p: [String: String] = [:]; for x in rule.uppercased().split(separator: ";") { let k = x.split(separator: "=", maxSplits: 1); if k.count == 2 { p[String(k[0])] = String(k[1]) } }
        var c = Calendar(identifier: .gregorian); c.timeZone = z; let n = max(1, Int(p["INTERVAL"] ?? "1") ?? 1), most = p["COUNT"].flatMap { Int($0) }
        var last = to; if let u = p["UNTIL"], let d = read(u) { last = min(to, u.count == 8 ? d.addingTimeInterval(86399) : d) }
        let codes = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"], by: [(Int, Int)] = (p["BYDAY"] ?? "").split(separator: ",").compactMap { x in codes.firstIndex(of: String(x.suffix(2))).map { (Int(x.dropLast(2)) ?? 0, $0) } }
        let t = c.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: s), first = c.startOfDay(for: s); var out: [Date] = [], count = 0
        func at(_ d: Date) -> Date? { c.date(bySettingHour: t.hour!, minute: t.minute!, second: 0, of: d) }
        func month(_ y: Int, _ mo: Int) -> [Date] {
            guard let a = c.date(from: DateComponents(year: y, month: mo, day: 1)), let size = c.range(of: .day, in: .month, for: a)?.count else { return [] }
            var l: [Int] = []; let w = c.component(.weekday, from: a) - 1
            if let md = p["BYMONTHDAY"] { l = md.split(separator: ",").compactMap { Int($0) }.map { $0 < 0 ? size + 1 + $0 : $0 } }
            else if !by.isEmpty { for (nth, wd) in by { let same = Array(stride(from: 1 + (wd - w + 7) % 7, through: size, by: 7)); l += nth == 0 ? same : nth > 0 ? same[safe: nth - 1].map { [$0] } ?? [] : same[safe: same.count + nth].map { [$0] } ?? [] } }
            else { l = [t.day!] }
            l = Array(Set(l.filter { $0 >= 1 && $0 <= size })).sorted(); if let sp = p["BYSETPOS"].flatMap({ Int($0) }), !l.isEmpty { l = (sp > 0 ? l[safe: sp - 1] : l[safe: l.count + sp]).map { [$0] } ?? [] }
            return l.compactMap { c.date(from: DateComponents(year: y, month: mo, day: $0, hour: t.hour, minute: t.minute)) }
        }
        var k = 0; let far = most == nil ? max(0, from.timeIntervalSince(s) / 86400) : 0   // no need to walk through years of old repeats
        if p["FREQ"] == "DAILY" { k = max(0, Int(far) / n - 1) } else if p["FREQ"] == "WEEKLY" { k = max(0, Int(far) / 7 / n - 1) }
        for _ in 0..<4000 {
            var set: [Date] = []
            switch p["FREQ"] {
            case "DAILY": if let d = c.date(byAdding: .day, value: k * n, to: first) { let w = c.component(.weekday, from: d) - 1; if by.isEmpty || by.contains(where: { $0.1 == w }) { set = [at(d)].compactMap { $0 } } }
            case "WEEKLY":
                let start = p["WKST"].flatMap { codes.firstIndex(of: $0) } ?? 1, back = (t.weekday! - 1 - start + 7) % 7
                guard let a = c.date(byAdding: .day, value: k * n * 7 - back, to: first) else { return out }
                set = (by.isEmpty ? [t.weekday! - 1] : by.map(\.1)).map { ($0 - start + 7) % 7 }.sorted().compactMap { c.date(byAdding: .day, value: $0, to: a).flatMap(at) }
            case "MONTHLY": let mo = t.month! - 1 + k * n; set = month(t.year! + mo / 12, mo % 12 + 1)
            case "YEARLY": set = ((p["BYMONTH"] ?? "\(t.month!)").split(separator: ",").compactMap { Int($0) }.sorted()).flatMap { month(t.year! + k * n, $0) }
            default: return [s]
            }
            for d in set where d >= s { count += 1; if d > last || most.map({ count > $0 }) == true { return out }; if d >= from { out.append(d) } }
            k += 1; if p["FREQ"] == "YEARLY", t.year! + k * n > c.component(.year, from: to) + 1 { break }
            if p["FREQ"] == "MONTHLY", let a = c.date(byAdding: .month, value: k * n - 1, to: first), a > to { break }
        }
        return out
    }

    static func answer(_ q: String, _ now: Date, _ zone: TimeZone, _ get: (Date, Date) -> [Event]) -> String {
        var c = Calendar(identifier: .gregorian); c.timeZone = zone; let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = zone; f.dateFormat = "h:mm a"
        let w = q.split(separator: " ").map(String.init), today = c.startOfDay(for: now); func add(_ n: Int) -> Date { c.date(byAdding: .day, value: n, to: today)! }
        func away(_ d: String) -> Int { d == "tomorrow" ? 1 : days.firstIndex(of: d).map { ($0 - (c.component(.weekday, from: now) - 1) + 7) % 7 } ?? 0 }
        func name(_ n: Int) -> String { n == 0 ? "today" : n == 1 ? "tomorrow" : days[(c.component(.weekday, from: now) - 1 + n) % 7].capitalized }
        func big(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
        func line(_ e: Event) -> String { (e.allDay ? "\(e.title)" : "\(f.string(from: e.start)) \(e.title)") + (e.place.isEmpty ? "" : " (\(e.place.prefix(60)))") + (e.allDay ? " (all day)" : "") }
        if w[0] == "next" {
            guard let e = get(now, add(30)).filter({ !$0.allDay && $0.start > now }).min(by: { $0.start < $1.start }) else { return "Nothing in the next 30 days." }
            let n = c.dateComponents([.day], from: today, to: c.startOfDay(for: e.start)).day ?? 0; f.dateFormat = "h:mm a"; let at = f.string(from: e.start); f.dateFormat = "EEEE d MMMM"
            return "Next is \(e.title), \(n < 7 ? (n > 1 ? "on " : "") + name(n) : "on " + f.string(from: e.start)) at \(at)."
        }
        if w[safe: 1] == "week" {
            let l = (0..<7).compactMap { n -> String? in let e = get(n == 0 ? now : add(n), add(n + 1)); return e.isEmpty ? nil : "\(big(name(n))): " + e.map(line).joined(separator: "; ") }; return l.isEmpty ? "The next 7 days are clear." : l.joined(separator: "\n")
        }
        let n = away(w[safe: 1] ?? "today"), l = get(n == 0 ? now : add(n), add(n + 1)), on = n > 1 ? "on " + name(n) : name(n)
        switch w[0] {
        case "first":
            if let e = l.first(where: { !$0.allDay }) { return "Your first one \(on) is \(e.title) at \(f.string(from: e.start))." }
            return n == 0 ? "Nothing more today. " + answer("next", now, zone, get) : "You have nothing \(on)."
        case "free":
            let p = (w[safe: 2] ?? "9:00").split(separator: ":").compactMap { Int($0) }, at = c.date(bySettingHour: p[0], minute: p[1], second: 0, of: add(n))!
            if let e = get(at, at.addingTimeInterval(1800)).first(where: { !$0.allDay }) { return "No, you have \(e.title) from \(f.string(from: e.start)) to \(f.string(from: e.end))." }
            return "Yes, \(name(n)) at \(f.string(from: at)) is free."
        default: return l.isEmpty ? (n == 0 && c.component(.hour, from: now) > 11 ? "Nothing more today." : "\(big(name(n))) is clear.") : "\(big(name(n))): " + l.map(line).joined(separator: "; ") + "."
        }
    }

    static let calendarSlot = "SARATHI Calendar", gmailSlot = "SARATHI Gmail"
    static var hasCalendar: Bool { !testing && UserDefaults.standard.bool(forKey: "calendarSaved") }
    static var hasGmail: Bool { testServer != nil || !testing && UserDefaults.standard.bool(forKey: "gmailSaved") }
    private static var cache: (at: Date, text: String)?
    /// Why a calendar link won't do, or nil once it's saved.
    static func saveCalendar(_ s: String) -> String? {
        cache = nil; let s = s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "webcal://", with: "https://")
        if !s.isEmpty { guard let u = URL(string: s), u.scheme == "https", u.host != nil, u.path.hasSuffix(".ics") else { return "That isn't a calendar link. It starts with https and ends with .ics." } }
        guard Web.store(s, calendarSlot) else { return "The Keychain didn't save it. Please try again." }; UserDefaults.standard.set(!s.isEmpty, forKey: "calendarSaved"); return nil
    }
    static func diary(_ q: String) async -> String {
        guard hasCalendar, let s = Web.stored(calendarSlot), let u = URL(string: s) else { return "I can't see your calendar yet. Open my Setup tab and add its link." }
        if cache == nil || Date().timeIntervalSince(cache!.at) > 600 {
            guard let d = try? await Web.send(URLRequest(url: u)), let t = String(data: d, encoding: .utf8), t.contains("BEGIN:VCALENDAR") else { return "I couldn't get your calendar. Check your internet connection, or add its link again in my Setup tab." }; cache = (Date(), t)
        }
        let t = cache!.text; return await Task.detached { answer(q, Date(), .current) { events(t, $0, $1, .current) } }.value
    }
    /// Google Calendar's own page with the event filled in. You press Save there.
    static func newEvent(_ s: String) -> URL? {
        let (at, rest) = Rules.time(in: s) ?? (Date(), s), timed = Rules.time(in: s) != nil; let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd'T'HHmmss"
        var u = URLComponents(string: "https://calendar.google.com/calendar/render")!; u.queryItems = [.init(name: "action", value: "TEMPLATE"), .init(name: "text", value: rest.prefix(1).uppercased() + rest.dropFirst())]
        if timed { u.queryItems!.append(.init(name: "dates", value: f.string(from: at) + "/" + f.string(from: at.addingTimeInterval(3600)))) }; return u.url
    }

    // MARK: Gmail

    static var testServer: (port: UInt16, user: String, pass: String)?
    struct Mail { var from = "", subject = "", date = "", text = "" }
    struct No: Error { let why: String }
    static func saveGmail(_ user: String, _ pass: String) -> String? {
        let u = user.trimmingCharacters(in: .whitespacesAndNewlines), p = pass.filter { !$0.isWhitespace }
        if !u.isEmpty || !p.isEmpty { if !u.contains("@") { return "Type your whole Gmail address." }; if p.count != 16 { return "That isn't an app password. Google's app passwords have 16 letters. Never use your normal password here." } }
        guard Web.store(u.isEmpty ? "" : u + "\n" + p, gmailSlot) else { return "The Keychain didn't save it. Please try again." }; UserDefaults.standard.set(!u.isEmpty, forKey: "gmailSaved"); return nil
    }
    /// Asks Gmail a question over its mail protocol. The inbox is opened read only, so nothing gets marked, moved or deleted.
    static func mails(_ q: String, body: Bool) async throws -> (count: Int, list: [Mail]) {
        let who: (String, String); if let t = testServer { who = (t.user, t.pass) } else { let p = (Web.stored(gmailSlot) ?? "").components(separatedBy: "\n"); guard p.count == 2 else { throw No(why: "Add your Gmail again in my Setup tab.") }; who = (p[0], p[1]) }
        let l = Wire(testServer?.port); defer { l.close() }; func quote(_ s: String) -> String { "\"" + s.filter { $0.isASCII && !$0.isNewline }.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }
        try await l.open(); do { _ = try await l.ask("LOGIN \(quote(who.0)) \(quote(who.1))") } catch is No { throw No(why: "Gmail didn't accept that app password. Make a new one and add it again in my Setup tab.") }
        _ = try await l.ask("EXAMINE INBOX"); let found = try await l.ask("UID SEARCH X-GM-RAW \(quote(q))")
        let ids = found.compactMap { x -> [Int]? in let s = String(decoding: x, as: UTF8.self); return s.hasPrefix("* SEARCH") ? s.split(separator: " ").compactMap { Int($0) } : nil }.flatMap { $0 }.sorted(by: >)
        var out: [Mail] = []; if ids.isEmpty { return (0, []) }
        for id in ids.prefix(body ? 1 : 5) {
            let d = try await l.ask("UID FETCH \(id) (BODY.PEEK[" + (body ? "]<0.60000>)" : "HEADER.FIELDS (FROM SUBJECT DATE)])")).first { $0.starts(with: Data("* ".utf8)) && $0.range(of: Data("FETCH".utf8)) != nil } ?? Data()
            guard let nl = d.range(of: Data("\r\n".utf8)) else { continue }; out.append(MailText.read(d.subdata(in: nl.upperBound..<d.count)))
        }
        _ = try? await l.ask("LOGOUT"); return (ids.count, out)
    }
    static func mail(_ q: String) async -> String {
        if !hasGmail { return "I can't see your Gmail yet. Open my Setup tab and add it." }
        let p = q.split(separator: " ", maxSplits: 1).map(String.init), x = p.count > 1 ? p[1] : "", plain = x.filter { $0 != "\"" && $0 != "(" && $0 != ")" }
        do {
            switch p[0] {
            case "read":
                let (_, l) = try await mails(x.isEmpty ? "in:inbox" : "from:(\(plain))", body: true); guard let m = l.first else { return x.isEmpty ? "Your inbox is empty." : "I found no email from \(x)." }
                let head = "From \(m.from): \(m.subject)\n"; if m.text.isEmpty { return head + "There are no words in it I can read." }
                let sum = AppleAI.problem != nil ? nil : try? await AppleAI.limited(40) { try await AppleAI.about(m.text, "Say what this email says and what it asks for, in two or three plain sentences") }
                return head + (sum ?? String(m.text.prefix(600)))
            default:
                let (n, l) = try await mails(p[0] == "unread" ? "in:inbox is:unread" : p[0] == "from" ? "from:(\(plain)) newer_than:1y" : "\(plain) newer_than:1y", body: false)
                if n == 0 { return p[0] == "unread" ? "No unread emails." : "I found no email \(p[0]) \(x)." }
                return (p[0] == "unread" ? "\(n) unread. " : "\(n) found. ") + (n > l.count ? "The newest:" : "") + "\n" + l.map { "• \($0.from): \($0.subject)" }.joined(separator: "\n")
            }
        } catch let e as No { return e.why } catch { return "I couldn't reach Gmail. Check your internet connection." }
    }

    /// One encrypted connection to Gmail.
    private final class Wire {
        private let c: NWConnection; private var buf = Data(), n = 0
        init(_ test: UInt16?) { c = test != nil ? NWConnection(host: "127.0.0.1", port: .init(rawValue: test!)!, using: .tcp) : NWConnection(host: "imap.gmail.com", port: 993, using: .tls) }
        func close() { c.cancel() }
        func open() async throws {
            let c = c; Task { try? await Task.sleep(for: .seconds(25)); c.cancel() }   // never hangs
            c.start(queue: .global()); _ = try await line()
        }
        private func more() async throws {
            let d: Data = try await withCheckedThrowingContinuation { k in c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { d, _, end, e in if let d, !d.isEmpty { k.resume(returning: d) } else { k.resume(throwing: e ?? NWError.posix(.ECONNRESET)) } } }
            buf.append(d); if buf.count > 2_000_000 { throw No(why: "That email is too big for me to read.") }
        }
        /// One answer from the server, with any long part it announced.
        private func line() async throws -> Data {
            var out = Data()
            while true {
                var r = buf.range(of: Data("\r\n".utf8)); while r == nil { try await more(); r = buf.range(of: Data("\r\n".utf8)) }
                let l = buf.subdata(in: buf.startIndex..<r!.lowerBound); buf = buf.subdata(in: r!.upperBound..<buf.endIndex); out += l
                guard let m = String(decoding: l.suffix(20), as: UTF8.self).firstMatch(of: #/\{(\d+)\}$/#), let size = Int(m.1), size < 2_000_000 else { return out }
                while buf.count < size { try await more() }; out += Data("\r\n".utf8) + buf.prefix(size); buf = buf.subdata(in: buf.startIndex + size..<buf.endIndex)
            }
        }
        func ask(_ s: String) async throws -> [Data] {
            n += 1; let tag = "a\(n) "; try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in c.send(content: Data((tag + s + "\r\n").utf8), completion: .contentProcessed { e in if let e { k.resume(throwing: e) } else { k.resume() } }) }
            var out: [Data] = []; while true { let l = try await line(); if l.starts(with: Data(tag.utf8)) { if l.dropFirst(tag.utf8.count).starts(with: Data("OK".utf8)) { return out }; throw No(why: "Gmail couldn't do that just now.") }; out.append(l) }
        }
    }
}

/// Turns a raw email into the words a person would read.
enum MailText {
    static func read(_ d: Data) -> Post.Mail {
        let (h, b) = split(d); var m = Post.Mail(); let from = word(h["from"] ?? "")
        m.from = (from.firstMatch(of: #/^"?([^"<]+?)"? *</#).map { String($0.1) } ?? from).trimmingCharacters(in: CharacterSet(charactersIn: " <>")); m.subject = word(h["subject"] ?? ""); if m.subject.isEmpty { m.subject = "(no subject)" }; m.date = h["date"] ?? ""
        m.text = String((part(h, b, 0, "text/plain") ?? part(h, b, 0, "text/html") ?? "").prefix(6000)).trimmingCharacters(in: .whitespacesAndNewlines); return m
    }
    private static func split(_ d: Data) -> ([String: String], Data) {
        let e = d.range(of: Data("\r\n\r\n".utf8)), head = String(decoding: e.map { d[d.startIndex..<$0.lowerBound] } ?? d, as: UTF8.self).replacing(#/\r\n[ \t]+/#, with: " "); var h: [String: String] = [:]
        for l in head.components(separatedBy: "\r\n") { if let c = l.firstIndex(of: ":") { let k = l[..<c].lowercased(); if h[k] == nil { h[k] = l[l.index(after: c)...].trimmingCharacters(in: .whitespaces) } } }
        return (h, e.map { d.subdata(in: $0.upperBound..<d.endIndex) } ?? Data())
    }
    private static func part(_ h: [String: String], _ b: Data, _ deep: Int, _ want: String) -> String? {
        let t = h["content-type"] ?? "text/plain"; if deep > 5 { return nil }
        if t.lowercased().hasPrefix("multipart/"), let k = t.firstMatch(of: #/(?i)boundary="?([^";]+)/#) {
            var at = b.startIndex; let mark = Data(("--" + k.1).utf8); var cuts: [Range<Data.Index>] = []; while let r = b.range(of: mark, in: at..<b.endIndex) { cuts.append(r); at = r.upperBound }
            for (i, r) in cuts.enumerated() { let end = i + 1 < cuts.count ? cuts[i + 1].lowerBound : b.endIndex; guard r.upperBound + 2 < end else { continue }; let (ph, pb) = split(b.subdata(in: (b[r.upperBound] == 13 ? r.upperBound + 2 : r.upperBound)..<end)); if let s = part(ph, pb, deep + 1, want), !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return s } }
            return nil
        }
        guard t.lowercased().hasPrefix(want), h["content-disposition"]?.lowercased().hasPrefix("attachment") != true else { return nil }
        let raw: Data; switch (h["content-transfer-encoding"] ?? "").lowercased() { case "base64": let s = b.filter { $0 > 32 }; raw = Data(base64Encoded: s.prefix(s.count / 4 * 4), options: .ignoreUnknownCharacters) ?? Data(); case "quoted-printable": raw = quoted(b, false); default: raw = b }
        let s = string(raw, t.firstMatch(of: #/(?i)charset="?([^";]+)/#).map { String($0.1) } ?? "utf-8"); return want == "text/html" ? bare(s) : s
    }
    static func bare(_ s: String) -> String {
        var s = s.replacing(#/(?is)<(style|script|head)\b.*?<\/\1>/#, with: " ").replacing(#/(?i)<(?:br|\/p|\/div|\/tr|\/li)[^>]*>/#, with: "\n").replacing(#/<[^>]*>/#, with: "")
        for (a, b) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&zwnj;", ""), ("&amp;", "&")] { s = s.replacingOccurrences(of: a, with: b) }
        return s.replacing(#/[ \t\u{A0}]+/#, with: " ").replacing(#/\s*\n\s*/#, with: "\n")
    }
    private static func string(_ d: Data, _ set: String) -> String { let e = CFStringConvertIANACharSetNameToEncoding(set as CFString); return (e != kCFStringEncodingInvalidId ? String(data: d, encoding: .init(rawValue: CFStringConvertEncodingToNSStringEncoding(e))) : nil) ?? String(decoding: d, as: UTF8.self) }
    private static func quoted(_ d: Data, _ header: Bool) -> Data {
        var o = Data(); let a = [UInt8](d); var i = 0
        while i < a.count { if a[i] == 61, i + 2 < a.count { if a[i + 1] == 13 { i += 3; continue }; if let v = UInt8(String(decoding: a[i + 1...i + 2], as: UTF8.self), radix: 16) { o.append(v); i += 3; continue } }; o.append(header && a[i] == 95 ? 32 : a[i]); i += 1 }
        return o
    }
    /// "=?UTF-8?B?...?=" in a subject or a name.
    static func word(_ s: String) -> String {
        s.replacing(#/\?=\s+=\?/#, with: "?==?").replacing(#/=\?([^?]+)\?([bBqQ])\?([^?]*)\?=/#) { m in string(m.2.lowercased() == "b" ? Data(base64Encoded: String(m.3), options: .ignoreUnknownCharacters) ?? Data() : quoted(Data(m.3.utf8), true), String(m.1)) }
    }
}

/// Where you add your calendar and Gmail.
struct PostCard: View {
    @AppStorage("calendarSaved") var calendar = false
    @AppStorage("gmailSaved") var gmail = false
    @State private var link = ""
    @State private var user = ""
    @State private var pass = ""
    @State private var wrong = ""
    var body: some View {
        Card {
            Text("Calendar and Gmail").font(.system(size: 12, weight: .semibold))
            if calendar { HStack { Text("I can read your calendar."); Spacer(); Button("Remove") { wrong = Post.saveCalendar("") ?? "" } } }
            else {
                HStack { SecureField("Calendar link", text: $link).textFieldStyle(.roundedBorder); Button("Save") { wrong = Post.saveCalendar(link) ?? ""; link = "" }.disabled(link.isEmpty) }
                Text("In Google Calendar on the web: Settings, your calendar's name, then copy “Secret address in iCal format”.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if gmail { HStack { Text("I can read your Gmail."); Spacer(); Button("Remove") { wrong = Post.saveGmail("", "") ?? "" } } }
            else {
                TextField("Gmail address", text: $user).textFieldStyle(.roundedBorder)
                HStack { SecureField("App password", text: $pass).textFieldStyle(.roundedBorder); Button("Save") { wrong = Post.saveGmail(user, pass) ?? ""; pass = "" }.disabled(user.isEmpty || pass.isEmpty) }
                HStack(alignment: .top) { Text("Google makes a 16-letter app password for you. It needs 2-Step Verification switched on.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true); Spacer(); Button("Get one") { NSWorkspace.shared.open(URL(string: "https://myaccount.google.com/apppasswords")!) } }
            }
            Text(wrong.isEmpty ? "I only read. I never send, move or delete email. Both stay in this Mac's Keychain." : wrong).foregroundStyle(wrong.isEmpty ? Color.secondary : Color.red).fixedSize(horizontal: false, vertical: true)
        }.font(.system(size: 11)).controlSize(.small)
    }
}

/// `SARATHI --post tests/calendar.txt tests/calendar.ics`, or `--post --mail port question...` against a stand-in on this Mac.
func postTest(_ a: [String]) async {
    setvbuf(stdout, nil, _IONBF, 0)
    if a[0] == "--mail" { Post.testServer = (UInt16(a[1])!, "me@example.org", "abcdabcdabcdabcd"); for q in a.dropFirst(2) { print("==", q); print(await Post.mail(q)) }; return }
    let z = TimeZone(identifier: "Asia/Kolkata")!; var c = Calendar(identifier: .gregorian); c.timeZone = z; let now = c.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 8))!
    guard let t = try? String(contentsOfFile: a[0], encoding: .utf8), let ics = try? String(contentsOfFile: a[1], encoding: .utf8) else { print("no file"); return }; var ok = 0, all = 0
    for l in t.components(separatedBy: "\n") where l.contains(" => ") {
        let p = l.components(separatedBy: " => "); all += 1; var got = "not understood"; if case .mac("diary", let q, _)? = Post.parse(p[0]) { got = Post.answer(q, now, z) { Post.events(ics, $0, $1, z) } }
        if got == p[1] { ok += 1 } else { print("MISS", p[0], "\n  want", p[1], "\n  got ", got) }
    }
    print("\(ok)/\(all) right")
}
