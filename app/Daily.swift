import Foundation

/// Jobs that run by themselves: "every morning at 8 give me my brief". The Windows version is windows/src/Daily.cs.
struct Daily: Codable, Equatable {
    var time: Int, days: [Int], job: String, last: String?   // minutes after midnight; 1 is Sunday; the last day it ran

    private static func m(_ t: String, _ p: String) -> [String]? {
        guard let r = try? NSRegularExpression(pattern: "^(?:" + p + ")$", options: .caseInsensitive), let x = r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
        return (0..<x.numberOfRanges).map { Range(x.range(at: $0), in: t).map { String(t[$0]) } ?? "" }
    }
    private static let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    private static let when = "(?:every|each) (day|morning|afternoon|evening|night|weekday|weekend|sunday|monday|tuesday|wednesday|thursday|friday|saturday)s?", at = "(?: ?,? ?(?:at|around) (noon|midnight|\\d{1,2}(?:[:.]\\d{2})?(?: ?[ap]\\.?m\\.?)?))"

    /// The job in a request, or nil when it isn't one or the job isn't something Sarathi does.
    static func said(_ raw: String, known: (String) -> Bool) -> Daily? {
        let t = raw.trimmingCharacters(in: CharacterSet(charactersIn: " .!?")); var day = "", hour = "", job = ""
        if let x = m(t, when + at + "?,? (.+)") { (day, hour, job) = (x[1], x[2], x[3]) }
        else if let x = m(t, at.replacingOccurrences(of: "(?: ?,? ?", with: "(?:") + " " + when + ",? (.+)") { (hour, day, job) = (x[1], x[2], x[3]) }
        else if let x = m(t, "(.+?)" + at + " " + when) { (job, hour, day) = (x[1], x[2], x[3]) }
        else if let x = m(t, "(.+?) " + when + at + "?") { (job, day, hour) = (x[1], x[2], x[3]) } else { return nil }
        job = m(job, "(?:please |then |can you |could you )*(.+)")?[1] ?? job; day = day.lowercased()
        guard let time = minutes(hour, day), known(job) || m(job, "remind me (?:to |about )?.+") != nil else { return nil }
        let days = day == "weekday" ? Array(2...6) : day == "weekend" ? [1, 7] : names.firstIndex(of: day).map { [$0 + 1] } ?? Array(1...7)
        return Daily(time: time, days: days, job: job, last: nil)
    }
    private static func minutes(_ h: String, _ day: String) -> Int? {
        let h = h.lowercased(); if h == "noon" { return 720 }; if h == "midnight" { return 0 }
        let late = ["afternoon", "evening", "night"].contains(day)
        if h.isEmpty { return ["afternoon": 14 * 60, "evening": 18 * 60, "night": 21 * 60][day] ?? 8 * 60 }
        guard let x = m(h, "(\\d{1,2})(?:[:.](\\d{2}))? ?([ap])?\\.?m?\\.?"), var n = Int(x[1]) else { return nil }; let q = Int(x[2]) ?? 0
        if n > 23 || q > 59 || !x[3].isEmpty && (n < 1 || n > 12) { return nil }
        if x[3] == "p" || x[3].isEmpty && late && n < 12 { if n < 12 { n += 12 } } else if x[3] == "a", n == 12 { n = 0 }
        return n * 60 + q
    }
    var clock: String { String(format: "%d:%02d %@", (time / 60 + 11) % 12 + 1, time % 60, time < 720 ? "am" : "pm") }
    var text: String {
        let d = days.count == 7 ? "Every day" : days == Array(2...6) ? "Every weekday" : days == [1, 7] ? "Every weekend day" : "Every " + days.map { Daily.names[$0 - 1].capitalized }.joined(separator: " and ")
        return d + " at " + clock + ": " + job
    }
    static func stamp(_ d: Date) -> String { let c = Calendar.current.dateComponents([.year, .month, .day], from: d); return "\(c.year!)-\(c.month!)-\(c.day!)" }
    private func now(_ d: Date) -> (Int, Int) { let c = Calendar.current.dateComponents([.hour, .minute, .weekday], from: d); return (c.hour! * 60 + c.minute!, c.weekday!) }
    /// Is it time? If the computer was asleep, it still counts for three hours.
    func due(_ d: Date) -> Bool { let (n, w) = now(d); return days.contains(w) && n >= time && n < time + 180 && last != Daily.stamp(d) }
    /// A job made after its time today starts tomorrow.
    func made(_ d: Date) -> Daily { var x = self; if now(d).0 >= time { x.last = Daily.stamp(d) }; return x }
    /// "What do you do every day" and "stop the 8 am brief". Nil for anything else.
    static func manage(_ raw: String, _ all: [Daily]) -> (say: String, left: [Daily])? {
        let t = raw.trimmingCharacters(in: CharacterSet(charactersIn: " .!?"))
        if m(t, "(?:what do you do|what happens|what's planned) every day|(?:what are |show |list )?(?:me )?my (?:daily|repeating|scheduled) (?:jobs|tasks|routines)") != nil { return (all.isEmpty ? "None yet. Try: every morning at 8 give me my brief" : all.map { "• " + $0.text }.joined(separator: "\n"), all) }
        if m(t, "(?:stop|cancel|delete|remove) (?:all )?my (?:daily|repeating|scheduled) (?:jobs|tasks|routines)") != nil { return ("Done. Nothing runs by itself any more.", []) }
        guard let x = m(t, "(?:stop|cancel|delete|remove)(?: doing| the| my| giving me)* (.+?)(?: every (?:day|morning|evening|night|week|weekday))|(?:stop|cancel|delete|remove) (?:the |my )?(?:daily|repeating|scheduled|every ?day) (.+)") else { return nil }
        let k = (x[1] + x[2]).lowercased().split(separator: " ").filter { $0.count > 2 && !["the", "job", "task"].contains($0) }, gone = all.filter { a in !k.isEmpty && k.allSatisfy { a.text.lowercased().contains($0) } }
        return gone.isEmpty ? ("I don't have a daily job like that. Say “my daily jobs” to see them.", all) : ("Stopped: " + gone.map(\.text).joined(separator: "; ") + ".", all.filter { !gone.contains($0) })
    }
    /// `SARATHI --daily tests/daily.txt`
    static func check(_ f: String) {
        var ok = 0, all = 0; func t(_ n: String, _ got: String, _ want: String) { all += 1; if got == want { ok += 1 } else { print("MISS \(n)\n     want \(want)\n     got  \(got)") } }
        for l in ((try? String(contentsOfFile: f, encoding: .utf8)) ?? "").components(separatedBy: "\n") where l.contains(" => ") && !l.hasPrefix("#") { let p = l.components(separatedBy: " => "); t(p[0], said(p[0]) { Rules.parse($0) != nil }?.text ?? "none", p[1]) }
        var c = DateComponents(); (c.year, c.month, c.day, c.hour, c.minute) = (2026, 3, 2, 8, 0); let d = Calendar.current.date(from: c)!, j = Daily(time: 480, days: Array(2...6), job: "battery", last: nil)   // a Monday
        t("runs on time", "\(j.due(d))", "true"); t("not before", "\(j.due(d.addingTimeInterval(-60)))", "false"); t("late after a sleep", "\(j.due(d.addingTimeInterval(7200)))", "true"); t("too late", "\(j.due(d.addingTimeInterval(4 * 3600)))", "false"); t("not on Sunday", "\(j.due(d.addingTimeInterval(-86400)))", "false")
        t("once a day", "\(j.made(d).due(d.addingTimeInterval(60)))", "false"); t("again the next day", "\(j.made(d).due(d.addingTimeInterval(86400)))", "true"); t("lists", manage("my daily jobs", [j])?.say ?? "", "• Every weekday at 8:00 am: battery"); t("stops one", "\(manage("stop the daily battery", [j])?.left.count ?? 9)", "0"); t("keeps others", "\(manage("stop the daily brief", [j])?.left.count ?? 9)", "1"); t("leaves other words alone", "\(manage("stop the music", [j]) == nil)", "true")
        print("\(ok)/\(all) right")
    }
}
