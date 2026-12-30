import AppKit
import AVFoundation
import Speech
import Vision

/// Memory, routines, weather, the morning brief, the clipboard, the screen and looking after the Mac.
/// The Windows version of this is windows/src/Extras.cs.
enum Extras {
    static let kinds: Set<String> = ["remember", "recall", "forget", "routine", "routines", "unroutine", "city", "weather", "brief", "clip", "clipsum", "screen", "look", "status", "usage", "talk", "again", "wake"]

    // MARK: understanding

    static func parse(_ t: String) -> Act? {
        func m(_ p: String) -> [String]? {
            let n = t as NSString; guard let x = try! NSRegularExpression(pattern: "^(?:\(p))$", options: .caseInsensitive).firstMatch(in: t, range: NSRange(location: 0, length: n.length)) else { return nil }
            return (0..<x.numberOfRanges).map { x.range(at: $0).location == NSNotFound ? "" : n.substring(with: x.range(at: $0)) }
        }
        if let x = m("(?:when|whenever|if) i say [\"“']?(.+?)[\"”']?(?:, ?| then )(?:then |please |you )?(.+)") { return .mac("routine", x[1].lowercased() + ": " + x[2], 0) }
        if m("(?:what are |show |list )?(?:me )?my routines") != nil { return .mac("routines", "", 0) }
        if let x = m("(?:forget|delete|remove) (?:the |my )?(?:routine (?:called )?(.+)|(.+?) routine)") { return .mac("unroutine", (x[1] + x[2]).lowercased(), 0) }
        if let x = m("(?:my (?:home )?(?:city|town) is|i live in|set my (?:home )?(?:city|town) to) (.+)") { return .mac("city", x[1], 0) }
        if let x = m("(?:remember|don't forget) that (.+)|remember (my .+ (?:is|are) .+|i (?:parked|left|put|kept|like|love|hate|prefer|am) .+)") { return .mac("remember", x[1] + x[2], 0) }
        if m("what do you (?:remember|know)(?: about me)?|what have i told you|show (?:me )?(?:your|my) memor(?:y|ies)") != nil { return .mac("recall", "", 0) }
        if m("forget everything(?: about me)?|clear your memory") != nil { return .mac("forget", "", 0) }
        if let x = m("forget (?:that |about |what i said about )?(.+)"), !["it", "that", "this"].contains(x[1].lowercased()) { return .mac("forget", x[1], 0) }
        if m("good morning|(?:give me |show me |what's |tell me )?(?:my |the )?(?:(?:morning |daily )(?:update|summary)|(?:morning |daily )?brief(?:ing)?)|brief me|(?:what's|how's|what does|how does) my day(?: look(?:ing)?)?(?: like)?(?: today)?") != nil { return .mac("brief", "", 0) }
        if m("(?:read|show|what's (?:on|in)|what is (?:on|in))(?: me)? (?:my |the )?clipboard|what did i (?:just )?copy") != nil { return .mac("clip", "", 0) }
        if let x = m("(summari[sz]e|explain|translate|simplify|fix|rewrite|shorten)(?: what's (?:on|in))? (?:my |the )?(?:clipboard|what i (?:just )?copied|copied text)(.*)") { return .mac("clipsum", x[1].lowercased() + " this" + x[2], 0) }
        if m("what(?:'s| is| am i| do i have)(?: (?:this|that|it))?(?: i'm| am i)? (?:holding|in my hand|in front of (?:the |my )?(?:camera|webcam|you))(?: up)?|(?:look|have a look|take a look) (?:at (?:this|me|what i'm holding)|through (?:the |my )?(?:camera|webcam))|(?:what (?:do|can) you see|read this|what does this say|look|see)(?: (?:with|through|on|in|using)) (?:the |my )?(?:camera|webcam)|(?:use|open) (?:the |my )?(?:camera|webcam) (?:to|and) (?:read|look|see|tell) .+|scan (?:this |a |the )?(?:qr|bar)(?: ?code)?(?: with (?:the |my )?(?:camera|webcam))?|read (?:this |the )?(?:paper|page|label|note|book|card|sign|qr code) (?:i'm holding|with (?:the |my )?(?:camera|webcam)|to the camera)") != nil { return .mac("look", t, 0) }
        if m("(?:what's|what is|read|explain|summari[sz]e|look at|describe)(?: (?:on|what's on))? (?:my |the |this )(?:screen|window|page)(?: say| for me)?|what am i looking at|what does (?:this|my|the) (?:screen|window|page|error) (?:say|mean)") != nil { return .mac("screen", t, 0) }
        if m("(?:how's|how is|check) (?:my |the |this )?(?:mac|pc|computer|laptop)(?:(?:'s|’s)? health)?(?: doing)?|(?:system|computer|mac|pc) (?:status|health)|(?:what's|what is|which apps? (?:is|are)|why is) .*(?:using (?:up )?(?:all )?(?:my |the )?(?:memory|ram|cpu)|(?:computer|mac|pc|laptop) (?:so )?slow)|how much (?:storage|disk space|space|memory|ram) (?:do i have|is|have i got)(?: left| free)?") != nil { return .mac("status", "", 0) }
        if m("(?:clean up|clear|delete|free up) (?:some |my |the |old )?(?:temp(?:orary)? files|disk space|storage|space|junk(?: files)?|cache)") != nil { return .mac("settings", "storage", 0) }
        if m("(?:show |open |change |what are |list )?(?:me )?(?:my |the )?(?:start ?up|login) (?:apps|items|programs)|(?:what|which) (?:apps|programs) (?:start|open|run) (?:by themselves|at startup|when i (?:log|sign) in|on startup)") != nil { return .mac("settings", "startup apps", 0) }
        if m("(?:show |what's )?(?:me )?my (?:screen|app) time(?: today)?|how (?:long|much time) (?:did|have) i (?:use|used|spend|spent)(?: on| in)? (?:my apps|each app|apps|my (?:mac|computer|pc|laptop))(?: today)?|(?:what|which) apps did i use(?: most)?(?: today)?") != nil { return .mac("usage", "", 0) }
        if m("stop (?:counting|tracking) (?:my )?(?:app|screen) time") != nil { return .mac("usage", "off", 0) }
        if m("talk to me|(?:answer|reply|speak)(?: to me)? (?:out loud|aloud)|(?:turn on |start )(?:your voice|talking|speaking)") != nil { return .mac("talk", "on", 0) }
        if m("(?:stop|turn off) (?:talking|speaking|your voice|reading)|be quiet|shut up") != nil { return .mac("talk", "off", 0) }
        if m("read (?:that|it|this)(?: out)?(?: loud| aloud| to me| again)*|say (?:that|it) (?:again|out loud)") != nil { return .mac("again", "", 0) }
        if let x = m("(start|stop) listening(?: (?:for|to) .+)?|turn (on|off) (?:hey sarathi|the wake word)") { return .mac("wake", (x[1] + x[2]).lowercased().hasPrefix("sta") || x[2].lowercased() == "on" ? "on" : "off", 0) }
        return nil
    }

    // MARK: memory

    static func isSecret(_ s: String) -> Bool { s.range(of: "\\b(?:password|passcode|passphrase|pin|otp|cvv|(?:secret|api|private|recovery) (?:key|phrase|code)|(?:card|aadhaar|passport|account|social security) (?:number|no))\\b|(?:\\d[ -]?){12,}", options: [.regularExpression, .caseInsensitive]) != nil }
    private static let small: Set<String> = ["remember", "tell", "again", "name", "keep", "thing", "should", "would", "called", "about", "most", "s"]
    static func keys(_ t: String) -> Set<String> { Set(Web.words(t.replacingOccurrences(of: "’", with: "'")).filter { $0.count > 1 && !small.contains($0) && !["my", "me", "we", "our", "you", "your", "it", "that", "this", "she", "he", "her", "his"].contains($0) }.map { w in for e in ["ing", "ed", "s"] where w.count > e.count + 2 && w.hasSuffix(e) { return String(w.dropLast(e.count)) }; return w }) }
    /// The thing you told me that answers this question, if there is one.
    static func recall(_ q: String, _ all: [String]) -> String? {
        guard q.range(of: "^(?:hey |sarathi,? |do you (?:remember|know) |tell me |can you tell me )*(?:what|what's|whats|where|where's|when|when's|who|who's|which|how|do i|did i|am i|is my|are my)\\b", options: [.regularExpression, .caseInsensitive]) != nil, q.range(of: "\\b(?:i|my|me|mine|we|our)\\b|['’]s \\w+", options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        let k = keys(q); if k.isEmpty { return nil }
        let best = all.map { ($0, Double(k.intersection(keys($0)).count) / Double(k.count)) }.max { $0.1 < $1.1 }
        return best.map { $0.1 >= 0.6 ? $0.0 : nil } ?? nil
    }
    static func matching(_ x: String, _ all: [String]) -> [String] { let k = keys(x); return k.isEmpty ? [] : all.filter { k.isSubset(of: keys($0)) } }

    // MARK: weather, from Open-Meteo. Only the place's name is sent.

    static func sky(_ c: Int) -> String {
        switch c { case 0: "clear"; case 1, 2: "partly cloudy"; case 3: "cloudy"; case 45, 48: "foggy"; case 51...57: "drizzle"; case 61, 80: "light rain"; case 63, 66, 81: "rain"; case 65, 67, 82: "heavy rain"; case 71...77, 85, 86: "snow"; case 95...99: "thunderstorms"; default: "mixed" }
    }
    /// The place you most likely mean: in your own country first, then the biggest.
    static func pick(_ r: [[String: Any]], _ hint: String, _ home: String) -> [String: Any]? {
        let h = hint.lowercased(), near = r.filter { x in !h.isEmpty && ["country", "admin1", "country_code"].contains { k in (x[k] as? String ?? "").lowercased() == h } }
        return (near.isEmpty ? r : near).max { a, b in func s(_ x: [String: Any]) -> Double { ((x["population"] as? Double ?? 0) + 1) * (x["country_code"] as? String == home ? 20 : 1) }; return s(a) < s(b) }
    }
    static func forecast(_ place: String, _ d: [String: Any]) -> String? {
        guard let c = d["current"] as? [String: Any], let now = c["temperature_2m"] as? Double, let y = d["daily"] as? [String: Any], let hi = y["temperature_2m_max"] as? [Double], let lo = y["temperature_2m_min"] as? [Double], let code = y["weather_code"] as? [Int], hi.count > 1, lo.count > 1, code.count > 1 else { return nil }
        let rain = (y["precipitation_probability_max"] as? [Any])?.map { $0 as? Int ?? 0 } ?? [0, 0]
        func day(_ i: Int) -> String { "\(Int(lo[i].rounded()))–\(Int(hi[i].rounded()))°, \(sky(code[i])), \(i < rain.count ? rain[i] : 0)% chance of rain" }
        return "\(place): \(Int(now.rounded()))° and \(sky(c["weather_code"] as? Int ?? -1)) now. Today \(day(0)). Tomorrow \(day(1))."
    }
    static func weather(_ place: String) async throws -> String {
        let p = place.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }, home = Locale.current.region?.identifier ?? ""
        let g = try await Web.json("https://geocoding-api.open-meteo.com/v1/search", ["name": p.first ?? place, "count": "10", "language": "en"])
        guard let x = pick(g["results"] as? [[String: Any]] ?? [], p.count > 1 ? p[1] : "", home), let la = x["latitude"] as? Double, let lo = x["longitude"] as? Double else { return "I couldn't find a place called “\(place)”." }
        let d = try await Web.json("https://api.open-meteo.com/v1/forecast", ["latitude": "\(la)", "longitude": "\(lo)", "current": "temperature_2m,weather_code", "daily": "temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code", "timezone": "auto", "forecast_days": "2"])
        return forecast("\(x["name"] as? String ?? place), \(x["country"] as? String ?? "")", d) ?? "The weather service sent something I couldn't read."
    }

    // MARK: the screen

    /// Reads the words in the window you're using. The picture is deleted at once and never leaves this Mac.
    static func readScreen() async -> (app: String, text: String)? {
        guard let a = NSWorkspace.shared.frontmostApplication, let w = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]])?.first(where: { $0[kCGWindowOwnerPID as String] as? pid_t == a.processIdentifier && $0[kCGWindowLayer as String] as? Int == 0 }), let id = w[kCGWindowNumber as String] as? Int else { return nil }
        let f = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png"); defer { try? FileManager.default.removeItem(at: f) }
        guard Store.sh("/usr/sbin/screencapture", ["-x", "-o", "-l", "\(id)", f.path]).code == 0 else { return nil }
        return (a.localizedName ?? "This app", words(in: f))
    }
    /// A picture of the window you're using, small enough to send. Kept in memory only.
    static func windowPicture() -> (app: String, jpeg: Data)? {
        guard let a = NSWorkspace.shared.frontmostApplication, let w = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]])?.first(where: { $0[kCGWindowOwnerPID as String] as? pid_t == a.processIdentifier && $0[kCGWindowLayer as String] as? Int == 0 }), let id = w[kCGWindowNumber as String] as? Int else { return nil }
        let f = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png"); defer { try? FileManager.default.removeItem(at: f) }
        guard Store.sh("/usr/sbin/screencapture", ["-x", "-o", "-l", "\(id)", f.path]).code == 0, let d = try? Data(contentsOf: f), let j = small(d) else { return nil }; return (a.localizedName ?? "this", j)
    }
    static func small(_ d: Data) -> Data? {
        guard let s = CGImageSourceCreateWithData(d as CFData, nil), let i = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1400] as CFDictionary) else { return nil }
        return NSBitmapImageRep(cgImage: i).representation(using: .jpeg, properties: [.compressionFactor: 0.7])
    }
    static func words(in f: URL) -> String {
        let r = VNRecognizeTextRequest(); r.recognitionLevel = .accurate; r.usesLanguageCorrection = true
        try? VNImageRequestHandler(url: f).perform([r]); return (r.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    // MARK: this Mac

    static func status() -> String {
        var apps: [String: Double] = [:], cpu = 0.0
        for l in Store.sh("/bin/ps", ["-axo", "rss=,%cpu=,comm="]).out.split(separator: "\n") {
            let p = l.split(separator: " ", maxSplits: 2); guard p.count == 3, let m = Double(p[0]) else { continue }; cpu += Double(p[1]) ?? 0
            let path = String(p[2]).trimmingCharacters(in: .whitespaces), n = path.firstMatch(of: #/\/([^\/]+)\.app\//#).map { String($0.1) }; if let n { apps[n, default: 0] += m / 1048576 }
        }
        let vm = Store.sh("/usr/bin/vm_stat", []).out; func pages(_ k: String) -> Double { vm.split(separator: "\n").first { $0.hasPrefix(k) }.flatMap { Double($0.filter { c in c.isNumber }) } ?? 0 }
        let size = Double(vm.firstMatch(of: #/page size of (\d+)/#).flatMap { Double($0.1) } ?? 16384), total = Double(ProcessInfo.processInfo.physicalMemory), used = (pages("Pages active") + pages("Pages wired") + pages("Pages occupied")) * size
        let disk = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]), free = Double(disk?.volumeAvailableCapacityForImportantUsage ?? 0) / 1e9
        let top = apps.sorted { $0.value > $1.value }.prefix(4).map { "\($0.key) \(String(format: "%.1f", $0.value)) GB" }.joined(separator: ", ")
        return "Memory \(Int(min(100, used / total * 100)))% used, processor \(Int(min(100, cpu / Double(ProcessInfo.processInfo.activeProcessorCount))))% busy, \(Int(free)) GB of disk space free\(free < 15 ? ", which is getting low" : "").\nUsing the most memory: \(top)."
    }
    static func showTime(_ d: [String: Int]) -> String {
        let l = d.filter { $0.value >= 60 }.sorted { $0.value > $1.value }; if l.isEmpty { return "" }
        func t(_ s: Int) -> String { s >= 3600 ? "\(s / 3600) h \(s % 3600 / 60) min" : "\(s / 60) min" }
        return "Today: \(t(l.reduce(0) { $0 + $1.value })) in all.\n" + l.prefix(6).map { "• \($0.key): \(t($0.value))" }.joined(separator: "\n")
    }
}

/// Minutes in each app today. Off until you ask for it, kept only on this Mac, and only for a week.
enum AppTime {
    static var on: Bool { get { UserDefaults.standard.bool(forKey: "appTime") } set { UserDefaults.standard.set(newValue, forKey: "appTime"); if !newValue { days = [:]; UserDefaults.standard.removeObject(forKey: "appTimeDays") } } }
    private static var days = UserDefaults.standard.dictionary(forKey: "appTimeDays") as? [String: [String: Int]] ?? [:], ticks = 0
    private static var day: String { Date().formatted(.iso8601.year().month().day()) }
    static var today: [String: Int] { days[day] ?? [:] }
    static func tick() {
        guard !testing, on, CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) < 120, let n = NSWorkspace.shared.frontmostApplication?.localizedName, n != "loginwindow" else { return }
        days[day, default: [:]][n, default: 0] += 1; ticks += 1
        if ticks % 60 == 0 { for k in days.keys.sorted().dropLast(7) { days[k] = nil }; UserDefaults.standard.set(days, forKey: "appTimeDays") }
    }
}

/// Listens for "Sarathi" or "Hey Sarathi". Off until you turn it on. The Mac turns speech into words by itself, so no sound is kept or sent.
final class Ear {
    static let shared = Ear()
    static var on: Bool { UserDefaults.standard.bool(forKey: "listens") }
    var heard: (String) -> Void = { _ in }, woke: () -> Void = {}, problem: (String) -> Void = { _ in }, words: (String?) -> Void = { _ in }, refused: () -> Void = {}   // refused: it was someone else
    private let engine = AVAudioEngine(), work = DispatchQueue(label: "sarathi.ear", qos: .userInitiated)
    private var line: Line?, wake: Wake?, timer: Timer?, last = "", changed = Date(), since = Date(), awake = false, called = false, once = false, maybe = false, round = 0
    private var open = false, before: [AVAudioPCMBuffer] = [], now: Line?   // only touched on `work`
    private var sound: [Float] = [], learning = false   // only touched on `work`: the last few seconds, for telling whose voice it is
    private var owed = false   // called, but not sure yet that it's you
    private var spare: Line?, making = false, wanted = false, count = 0, current = 0

    /// The Mac spells the name many ways. After "hey" a loose match is safe. On its own it has to be a word nobody says by accident, at the start of a sentence.
    private static let name = "sar+a+th?[iey]+|sar+a+f[iey]+|ser+a+(?:ph|f|th)[iey]+|saarath?[iy]+|sarath,? he"
    private static let loose = name + "|sarth?[iy]|sara ?th?[iey]+|sar(?:a|ah),? (?:tea|tee|the|thee|t|v|vee)|surat[hi]+|sorority"
    private static let hey = try! NSRegularExpression(pattern: "\\b(?:hey|hi|okay|ok|hello)[, ]+(?:\(loose))\\b[,.!? ]*", options: .caseInsensitive)
    private static let bare = try! NSRegularExpression(pattern: "(?:^|[.!?] )\\s*(?:\(name))\\b(?!'s|’s| (?:is|was|has|said|says|and|will|told|came|went|did|does|had)\\b)[,.!? ]*", options: .caseInsensitive)
    /// What was said after the name, or nil if I wasn't called.
    static func command(_ t: String) -> String? {
        let n = t as NSString, all = NSRange(location: 0, length: n.length)
        guard let m = hey.matches(in: t, range: all).last ?? bare.matches(in: t, range: all).last else { return nil }
        return n.substring(from: m.range.upperBound).trimmingCharacters(in: .whitespaces)
    }
    private static let starts: Set<String> = ["search", "show", "set", "start", "stop", "send", "save", "say", "spell", "sing", "shut", "scroll", "skip", "sort", "summarize", "summarise", "switch", "sleep", "see", "snooze", "share", "spotify", "sum", "should", "some", "screenshot", "slack", "safari"]
    /// The same when the wake model has already heard the name, so any odd spelling of it is dropped too: "hey Zara tea, open notes".
    static func after(_ t: String) -> String {
        if let c = command(t) { return c }
        var w = t.split(separator: " ").map(String.init); func bare(_ s: String) -> String { s.lowercased().filter(\.isLetter) }
        let greeted = w.first.map { ["hey", "hi", "hello", "ok", "okay", "hay", "a", "he", "they"].contains(bare($0)) } ?? false; if greeted { w.removeFirst() } else if let f = w.first, bare(f).count > 7, far(bare(f), "heysarathi") <= 4 { return w.dropFirst().joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,.!")) }
        let best = (1...3).filter { $0 <= w.count }.map { n in (n, far(w[0..<n].map(bare).joined(), "sarathi")) }.min { $0.1 < $1.1 }
        if let b = best, b.1 <= 4, greeted || "sczth".contains(bare(w[0]).first ?? "-") { w.removeFirst(b.0) } else if greeted, let f = w.first.map(bare), w.count == 1 || "sz".contains(f.first ?? "-") && !starts.contains(f) { w.removeFirst() }
        return w.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?"))  + (t.hasSuffix("?") && !w.isEmpty ? "?" : "")
    }
    /// A second look, once there are words: "hey Sarah" and "on Saturday" sound close to my name but aren't it. Nil means there isn't enough to tell yet.
    static func meant(_ t: String) -> Bool? {
        if command(t) != nil { return true }
        var w = t.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init); if let f = w.first, ["hey", "hi", "hello", "ok", "okay", "hay", "he", "a"].contains(f) { w.removeFirst() }
        if w.isEmpty { return nil }; let not: Set<String> = ["sarah", "sara", "siri", "sorry", "there", "saturday", "sir", "sahara", "strategy", "everybody", "everyone", "sam", "zara", "so", "sat", "alexa", "google", "guys", "man", "ceremony", "certainly", "marathi", "parvathi"]
        if not.contains(w[0]) { return w.count == 1 ? nil : ["t", "tea", "tee", "thee", "ti", "v"].contains(w[1]) }
        if (1...3).filter({ $0 <= w.count }).contains(where: { let x = w[0..<$0].joined(); return far(x, "sarathi") <= ($0 == 1 && x.count > 4 ? 4 : 3) }) { return true }
        return w.count == 1 ? nil : false   // one word may still be half said
    }
    /// How many letters have to change to turn one word into the other.
    static func far(_ a: String, _ b: String) -> Int {
        let b = Array(b); var d = Array(0...b.count)
        for (i, x) in a.enumerated() { var p = d[0]; d[0] = i + 1; for j in 0..<b.count { let q = d[j + 1]; d[j + 1] = min(q + 1, d[j] + 1, p + (x == b[j] ? 0 : 1)); p = q } }
        return d[b.count]
    }
    /// How long to wait in the quiet before acting. Someone who stops at "and" or "to" is still thinking.
    static func pause(_ c: String) -> Double {
        let w = c.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" }).map(String.init)
        guard let l = w.last else { return 8 }
        if c.trimmingCharacters(in: CharacterSet(charactersIn: " .,!?")).range(of: "^(?i:(?:please )?(?:(?:un)?mute|(?:next|previous|skip)(?: (?:the |this )?(?:song|track))?|(?:pause|resume)(?: (?:the |this )?(?:music|song|video))?|volume (?:up|down)|louder|quieter|turn (?:it|the volume) (?:up|down)|(?:turn|switch) (?:on|off) (?:the )?(?:dark mode|wi-?fi|bluetooth|torch)|lock (?:my |the )?(?:screen|mac|pc|laptop|computer)|take a screenshot|show (?:the |my )?desktop|(?:what's my |how's my )?battery|what time is it|what's the time|scroll (?:up|down)|go back))$", options: .regularExpression) != nil { return 0.35 }   // nothing can come after these
        if ["and", "or", "but", "to", "the", "a", "an", "of", "for", "with", "in", "on", "at", "my", "your", "is", "are", "that", "because", "if", "from", "about", "so", "um", "uh", "er", "like", "please"].contains(l) && w.count < 40 { return l == "please" ? 0.8 : 2.2 }
        return w.count == 1 && !["stop", "help", "thanks", "cancel", "nothing", "pause", "yes", "no"].contains(l) ? 1.3 : 0.6
    }
    static func enough(_ c: String) -> Bool { c.lowercased().range(of: "^(?:please )?(?:stop|stop (?:it|talking)|never ?mind|cancel|that's (?:all|it)|nothing|thanks|thank you(?: so much| very much)?|no thanks|no thank you|be quiet|quiet|shut up|okay thanks|ok thanks|bye|goodbye)[.! ]*$", options: .regularExpression) != nil }

    func set(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: "listens"); if testing { return }; if !on { stop(); return }
        allow { if Ear.on { self.start() } }
    }
    private func allow(_ go: @escaping () -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { mic in DispatchQueue.main.async { if mic { go() } else { self.fail("I need permission to listen. Allow SARATHI under Microphone in System Settings, Privacy & Security.") } } }
    }
    /// Starts over, for example when the voice has just been downloaded.
    func again() { if Ear.on, !testing { start() } }
    /// Nobody should be able to talk to a locked Mac, so it stops listening until it's unlocked.
    func rest(_ on: Bool) { resting = on; if on { stop() } else { again() } }
    private var resting = false
    /// The microphone button: listens now, without the name.
    func tap() {
        if testing { return }; Voice.stop(); if awake { close(); return }
        if engine.isRunning, line != nil { begin(false) } else { once = true; allow { self.start() } }
    }
    /// After an answer you can carry on without the name for a few seconds.
    func carryOn() { if engine.isRunning, line != nil, wake != nil, !awake { begin(false, [], true, !Owner.shared.known) } }
    private func fail(_ why: String) { stop(); UserDefaults.standard.set(false, forKey: "listens"); problem(why) }
    private func start() {
        if resting { return }; let now = once; stop(); once = now; round += 1; let mine = round
        Task { @MainActor in
            do {
                let l = try await reader()
                guard mine == self.round, Ear.on || once else { l.end(); return }
                let mic = engine.inputNode, f = mic.outputFormat(forBus: 0); guard f.sampleRate > 0, f.channelCount > 0 else { l.end(); fail("I can't find a microphone."); return }
                use(l); wake = Wake(); let w = wake; work.sync { open = w == nil; before = [] }
                mic.installTap(onBus: 0, bufferSize: 2048, format: f) { [weak self] b, _ in self?.work.async { self?.take(b, w, mine) } }
                engine.prepare(); try engine.start(); last = ""; awake = false; changed = Date()
                timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.check() }
                if once { begin(false) }
            } catch { if mine == self.round { fail((error as? Line.Trouble)?.why ?? "I couldn't start the microphone.") } }
        }
    }
    /// Every request gets a reader of its own, so nothing from the last one can come back. A spare is made while you talk, so the next is ready at once.
    @MainActor private func reader() async throws -> Line { count += 1; let id = count; let l = try await Line { t in DispatchQueue.main.async { if id == self.current { self.hear(t) } } }; l.id = id; return l }
    private func use(_ l: Line) { line = l; current = l.id; work.async { self.now = l } }
    private func prepare() {
        if making || spare != nil || wake == nil { return }; making = true; let mine = round
        Task { @MainActor in
            let l = try? await reader(); making = false
            guard mine == round, let l else { l?.end(); return }
            if wanted { wanted = false; let old = line; use(l); old?.end() } else { spare = l }
        }
    }
    private func fresh() { if let l = spare { spare = nil; let old = line; use(l); old?.end() } else { current = -1; wanted = true; prepare() } }
    /// Sound from the microphone. Until the name is heard it only goes to the small wake model, and the last two seconds are kept in memory.
    private func take(_ b: AVAudioPCMBuffer, _ w: Wake?, _ mine: Int) {
        guard let l = now, let s = l.turned(b) else { return }
        if open { l.add(s) } else { before.append(s); while before.reduce(0, { $0 + Int($1.frameLength) }) > Int(l.rate * 2) { before.removeFirst() } }
        let x = l.floats(s); sound += x; if open, !x.isEmpty { Fx.loud = min(1, Double((x.reduce(0) { $0 + $1 * $1 } / Float(x.count)).squareRoot()) * 9) }; let most = open ? 160000 : 32000; if sound.count > most { sound.removeFirst(sound.count - most) }
        if let w, w.add(x) {
            let name = Array(sound.suffix(20800)); if learning { heardLesson(name); return }
            let like = Owner.shared.score(name) ?? 1; if like < Owner.never { return }; let me = like >= Owner.shared.sure, near = like >= Owner.near
            let old = open ? [] : before; before = []
            DispatchQueue.main.async { guard mine == self.round, !(Voice.talking && Voice.saying.lowercased().contains("sarathi")) else { return }; if w.sure && me { Voice.stop() }; self.begin(true, old, w.sure && near, me, near) }
        }
    }
    private func begin(_ byName: Bool, _ old: [AVAudioPCMBuffer] = [], _ sure: Bool = true, _ me: Bool = true, _ close: Bool = true) {
        guard let l = line else { return }; if wake == nil { if !awake { l.forget() } } else if awake, last != "" { fresh() } else if current < 0 { current = l.id }
        work.async { if let l = self.now { for x in old { l.add(x) } }; self.before = []; self.open = true }; prepare()
        owed = !me; near = close; last = ""; awake = true; called = byName; since = Date(); changed = Date(); maybe = byName && !sure; if maybe { return }; words(""); if byName { woke() }; Voice.warm(); AppleAI.warmUp()
    }
    private func close() { awake = false; ending = false; last = ""; words(nil); if wake != nil { work.async { self.open = false }; fresh() } else { line?.forget() }; if once { once = false; if !Ear.on { stop() } } }
    private func said(_ t: String) -> String { called ? Ear.after(t) : Ear.command(t) ?? t }
    private func hear(_ t: String) {
        guard t != last, maybe || !Voice.talking else { return }
        if wake == nil, !awake { if Ear.command(t) != nil { last = t; changed = Date(); since = Date(); awake = true; called = true; words(""); woke() }; return }
        guard awake else { return }; if t.lowercased().filter({ $0.isLetter || $0.isNumber }) != last.lowercased().filter({ $0.isLetter || $0.isNumber }) { changed = Date() }; last = t
        if maybe { guard let yes = Ear.meant(t) else { return }; if !yes { if Date().timeIntervalSince(since) > 0.8 { close() }; return }; maybe = false; if !owed { Voice.stop() }; if !owed || near { words(""); woke(); Voice.warm() } }
        if !owed || !called || near { words(said(t)) }
    }
    private func check() {
        guard awake else { return }; let c = said(last), still = Date().timeIntervalSince(changed)
        if maybe { if Date().timeIntervalSince(since) > 2.5 { close() }; return }
        if c.filter(\.isLetter).count < 2 { if still > (called ? 7 : 8) { close() }; return }
        // My own last words, still ringing in the room.
        if !called, !Voice.saying.isEmpty, Date().timeIntervalSince(since) < 2, Voice.saying.lowercased().contains(c.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .,!?"))) { return }
        let need = Ear.pause(c); if still > need && (line?.still ?? 9) > min(need, 0.6) || still > need + 0.8 { 
            // The reader may still be holding the last word, so it finishes before I act.
            guard wake != nil, let l = line, !ending else { if !ending { act(c) }; return }; ending = true; let id = current
            let go = { [weak self] in guard let self, self.ending, id == self.current else { return }; self.ending = false; self.act(self.said(self.last)) }
            Task { await l.finish(); DispatchQueue.main.async(execute: go) }; DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: go)
        }
    }
    private var ending = false, near = true
    private func act(_ c: String) {
        if !owed { done(c); return }; let id = current   // now there's a whole sentence to judge by
        work.async { let x = Owner.talk(self.sound), like = Owner.shared.score(self.sound) ?? 0; DispatchQueue.main.async { guard self.awake, id == self.current else { return }; if like >= (x.count < 16000 ? 0.3 : Owner.shared.sure) { self.owed = false; if self.called { Voice.stop(); if !self.near { self.woke() } }; self.done(c) } else { self.close(); self.refused() } } }
    }
    /// Learns your voice from five "Hey Sarathi"s.
    func learn() { let o = Owner.shared; o.forget(); o.note = "Say “Hey Sarathi” 5 times, in your normal voice."; work.async { self.learning = true } }
    func stopLearning() { work.async { self.learning = false; Owner.shared.restart() }; Owner.shared.note = "" }
    private func heardLesson(_ x: [Float]) {
        let o = Owner.shared, n = o.learn(x); if n == Owner.needed { learning = false }
        DispatchQueue.main.async { NSSound(named: "Pop")?.play(); o.note = n == nil ? "That one sounded different. Say “Hey Sarathi” again." : n == Owner.needed ? "" : "Got \(n!) of \(Owner.needed). Say “Hey Sarathi” again." }
    }
    private func done(_ c: String) { let quit = Ear.enough(c); close(); if !quit, c.filter(\.isLetter).count > 1 { heard(c) } }
    private func stop() { timer?.invalidate(); timer = nil; round += 1; if awake { words(nil) }; awake = false; once = false; if engine.isRunning { engine.inputNode.removeTap(onBus: 0); engine.stop() }; line?.end(); line = nil; spare?.end(); spare = nil; wanted = false; making = false; work.async { self.now = nil }; wake = nil }

    /// Sound in, words out. While the room is quiet nothing is passed on, so the speech reader rests.
    final class Line {
        struct Trouble: Error { let why: String }
        private let analyzer: SpeechAnalyzer, format: AVAudioFormat, feed: AsyncStream<AnalyzerInput>.Continuation, lock = NSLock()
        private var turn: AVAudioConverter?, floor: Float = 0.004, before: [AVAudioPCMBuffer] = [], said = "", from = CMTime.zero, at = CMTime.zero, reader: Task<Void, Never>?
        var id = 0; private(set) var passed = 0, held = 0; static let trace = ProcessInfo.processInfo.environment["TRACE"] != nil

        init(_ out: @escaping (String) -> Void) async throws {
            let no = Trouble(why: "This Mac can't turn English speech into words by itself yet. Turn on Dictation in System Settings, Keyboard, then try again.")
            let here = Locale.current.language.languageCode?.identifier == "en" ? Locale.current : Locale(identifier: "en-US")
            var l = await SpeechTranscriber.supportedLocale(equivalentTo: here); if l == nil { l = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US")) }; guard let l else { throw no }
            let t = SpeechTranscriber(locale: l, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [.audioTimeRange])
            _ = try? await AssetInventory.reserve(locale: l)
            guard await AssetInventory.status(forModules: [t]) == .installed, let f = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t]) else { throw no }
            analyzer = SpeechAnalyzer(modules: [t]); format = f; let (s, c) = AsyncStream<AnalyzerInput>.makeStream(); feed = c
            let hints = AnalysisContext(); hints.contextualStrings = [.general: ["Sarathi", "Hey Sarathi"]]; try? await analyzer.setContext(hints)
            reader = Task { [weak self] in
                do { for try await r in t.results { guard let self else { return }; if let x = self.take(r.text, r.range, r.isFinal) { out(x) } } } catch { }
            }
            try await analyzer.start(inputSequence: s)
        }
        /// Finished words plus the ones still being worked out. Anything from before the last request is dropped.
        private func take(_ s: AttributedString, _ r: CMTimeRange, _ done: Bool) -> String? {
            lock.lock(); defer { lock.unlock() }; if r.end <= from { return nil }
            // Each word has its own time. One result can start in the quiet before the request, so the whole result can't be judged by its start.
            var t = r.start >= from ? String(s.characters) : s.runs.filter { ($0.audioTimeRange?.end ?? r.start) > from }.map { String(s[$0.range].characters) }.joined()
            let whole = String(s.characters); defer { lastText = whole; lastEnd = r.end.seconds }
            if r.start.seconds < oldEnd - 0.2 {   // the last request again, tidied up. Only what comes after it is new, so nothing is done twice.
                if done { oldEnd = r.end.seconds }; t = Line.rest(whole, after: old); if t.isEmpty { return nil }
            }
            if Line.trace { print("     ", String(format: "%.1f-%.1f from %.1f", r.start.seconds, r.end.seconds, from.seconds), done ? "final" : "", String(s.characters), "=>", t) }; if t.isEmpty { return nil }
            let all = said + t; if done { said = String(all.suffix(400)) }; return all.trimmingCharacters(in: .whitespaces)
        }
        private var lastText = "", lastEnd = 0.0, old = "", oldEnd = 0.0
        /// What follows `old` in `t`, going by letters and numbers only.
        static func rest(_ t: String, after old: String) -> String {
            var o = Substring(old.lowercased().filter { $0.isLetter || $0.isNumber }), i = t.startIndex
            while !o.isEmpty, i < t.endIndex { let c = t[i]; if c.isLetter || c.isNumber { guard Character(c.lowercased()) == o.first else { return "" }; o.removeFirst() }; i = t.index(after: i) }
            return o.isEmpty ? t[i...].trimmingCharacters(in: CharacterSet(charactersIn: " .,!?")) : ""
        }
        func forget() { lock.lock(); said = ""; old = lastText; oldEnd = lastEnd; from = at; lock.unlock() }
        var rate: Double { format.sampleRate }
        /// How long the room has been quiet.
        var still: Double { quiet }
        /// The microphone's sound in the format the speech reader wants.
        func turned(_ b: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
            if turn == nil || turn!.inputFormat != b.format { turn = AVAudioConverter(from: b.format, to: format) }
            guard let turn, let o = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(b.frameLength) * format.sampleRate / b.format.sampleRate) + 32) else { return nil }
            var given = false; turn.convert(to: o, error: nil) { _, s in if given { s.pointee = .noDataNow; return nil }; given = true; s.pointee = .haveData; return b }; return o.frameLength > 0 ? o : nil
        }
        /// 16 kHz numbers for the wake model.
        func floats(_ b: AVAudioPCMBuffer) -> [Float] {
            let n = Int(b.frameLength); var x: [Float] = []
            if let p = b.floatChannelData?[0] { x = (0..<n).map { p[$0] } } else if let p = b.int16ChannelData?[0] { x = (0..<n).map { Float(p[$0]) / 32768 } }
            let k = Int(format.sampleRate / 16000); return k > 1 ? stride(from: 0, to: x.count, by: k).map { x[$0] } : x
        }
        func add(_ o: AVAudioPCMBuffer) {
            var sum: Float = 0; let n = Int(o.frameLength)
            if let p = o.floatChannelData?[0] { for i in 0..<n { sum += p[i] * p[i] } } else if let p = o.int16ChannelData?[0] { for i in 0..<n { let x = Float(p[i]) / 32768; sum += x * x } }
            let level = (sum / Float(n)).squareRoot(); floor = level < floor ? max(0.0005, level) : min(0.02, floor * 1.002)
            if level > max(0.003, floor * 2.5) { quiet = 0 } else { quiet += Double(n) / format.sampleRate }
            if quiet < 1.6 { for x in before { send(x) }; before = []; send(o) } else { held += 1; before.append(o); if before.count > 10 { before.removeFirst() } }
        }
        private var quiet = 99.0
        private func send(_ b: AVAudioPCMBuffer) { passed += 1; lock.lock(); at = at + CMTime(value: CMTimeValue(b.frameLength), timescale: CMTimeScale(format.sampleRate)); lock.unlock(); feed.yield(AnalyzerInput(buffer: b)) }
        func end() { feed.finish(); reader?.cancel(); let a = analyzer; Task { await a.cancelAndFinishNow() } }
        /// For the tests: waits for the last words.
        func finish() async { feed.finish(); try? await analyzer.finalizeAndFinishThroughEndOfInput(); await reader?.value }
    }
    /// A + in a file's name means it's a reply, without the name. An @ means it's for learning the voice.
    /// `SARATHI --talk a.wav b.wav`: plays sound files in real time through everything the microphone goes through, and prints what it would have done.
    @MainActor static func talkTest(_ files: [String]) async {
        let e = Ear(); var got = "-", n = 0; e.woke = { n += 1 }; e.heard = { got = $0 }
        guard let l = try? await e.reader(), let w = Wake() else { print("The voice isn't downloaded, or this Mac can't read speech."); return }
        e.use(l); e.wake = w; e.timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in e.check() }
        for f in files {
            guard let a = try? AVAudioFile(forReading: URL(fileURLWithPath: f)) else { print("can't open", f); continue }
            got = "-"; n = 0; if f.contains("+") { e.begin(false, [], true, !Owner.shared.known) }; if f.contains("@"), !Owner.shared.known { e.work.async { e.learning = true } }; let r = a.processingFormat.sampleRate, step = AVAudioFrameCount(r / 20), total = Int(a.length) + Int(r * 4); var i = -Int(r); let start = Date()
            while i < total {
                guard let b = AVAudioPCMBuffer(pcmFormat: a.processingFormat, frameCapacity: step) else { break }
                if i >= 0, a.framePosition < a.length { try? a.read(into: b, frameCount: step) }; let had = Int(b.frameLength); b.frameLength = step
                for k in 0..<Int(step) { if k >= had { b.floatChannelData![0][k] = 0 }; b.floatChannelData![0][k] += Float.random(in: -0.0002...0.0002) }
                e.work.async { e.take(b, w, 0) }; i += Int(step)
                let ahead = Double(i + Int(r)) / r - Date().timeIntervalSince(start); if ahead > 0 { try? await Task.sleep(for: .seconds(ahead)) }
            }
            print((f as NSString).lastPathComponent, "|", n > 0 ? "WOKE" : "-", "|", got); if e.awake { e.close() }
        }
    }
    /// `SARATHI --hear a.aiff b.aiff`: plays sound files through the same path as the microphone, with quiet around them.
    static func test(_ files: [String]) async {
        for f in files {
            guard let a = try? AVAudioFile(forReading: URL(fileURLWithPath: f)) else { print("can't open", f); continue }
            var words = ""; do {
                let l = try await Line { words = $0 }; let t = Date()
                func quiet(_ s: Double) { for _ in 0..<Int(s * 10) { let b = AVAudioPCMBuffer(pcmFormat: a.processingFormat, frameCapacity: AVAudioFrameCount(a.processingFormat.sampleRate / 10))!; b.frameLength = b.frameCapacity; if let x = l.turned(b) { l.add(x) } } }
                quiet(3); while let b = AVAudioPCMBuffer(pcmFormat: a.processingFormat, frameCapacity: 2048), (try? a.read(into: b)) != nil, b.frameLength > 0 { if let x = l.turned(b) { l.add(x) } }; quiet(3)
                await l.finish(); print((f as NSString).lastPathComponent, "|", words, "|", command(words).map { "WOKE: \($0)" } ?? "-", String(format: "| %.2fs, held %d%%", Date().timeIntervalSince(t), l.held * 100 / max(1, l.held + l.passed)))
            } catch { print("error", (error as? Line.Trouble)?.why ?? "\(error)") }
        }
    }
}
