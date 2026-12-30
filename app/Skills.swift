import Foundation

/// Everything Sarathi can do. Requests are turned into these, and only these, before anything runs.
enum Act: Equatable {
    case focus(Int, String), stopFocus, rest(Int), extend(Int), timeLeft
    case todo(String), done(String), list
    case remind(String, Date), open(String), search(String, String)
    case phone(String), laptop, chat(String), trick(String), wear(String), limits, help, clear, no(String)
    case mac(String, String, Int)   // things done to this Mac: skill, detail, number

    /// Short form used by the tests: "skill|details".
    var key: String {
        switch self {
        case .focus(let m, let t): return "focus|\(m) \(t)"
        case .stopFocus: return "stop|"
        case .rest(let m): return "break|\(m)"
        case .extend(let m): return "extend|\(m)"
        case .timeLeft: return "left|"
        case .todo(let t): return "todo|\(t)"
        case .done(let t): return "done|\(t)"
        case .list: return "list|"
        case .remind(let t, let d): return "remind|\(t) @\(Int((d.timeIntervalSince(Rules.clock ?? Date()) / 60).rounded())) \(String(format: "%02d:%02d", Calendar.current.component(.hour, from: d), Calendar.current.component(.minute, from: d)))"
        case .open(let x): return "open|\(x)"
        case .search(let q, let s): return "search|\(q) \(s)"
        case .phone(let v): return "phone|\(v)"
        case .laptop: return "laptop|"
        case .chat(let n): return "chat|\(n)"
        case .trick(let n): return "trick|\(n)"
        case .wear(let n): return "wear|\(n)"
        case .limits: return "limits|"
        case .help: return "help|"
        case .clear: return "clear|"
        case .no(let w): return "no|\(w)"
        case .mac(let s, let x, let n): return "\(s)|\(n == 0 ? "" : "\(n) ")\(x)"
        }
    }
}

/// The exact rules. Instant, and tried before the AI.
enum Rules {
    static let verbs = "open|launch|start|set|put|add|remind|play|search|google|look up|focus|take|stop|show|find|mirror|dance|juggle|chase|wear|todo|tick|mark|go to|begin|then|tell|turn|close|lock|mute|write|note|pause|email|make|skip|kill|volume \\d+|brightness \\d+|mute|unmute|read|record|scroll|press|type|copy|paste|undo|refresh|reload|maximi[sz]e|minimi[sz]e|screenshot|capture|switch"

    static func tidy(_ s: String) -> String {
        var t = s.trimmingCharacters(in: CharacterSet(charactersIn: " .!?,\n"))
        if let m = t.prefixMatch(of: #/(?i)(?:(?:hey|hi|ok|okay)[, ]+)?sarathi[,.!]? +(?=\w)/#) { t.removeSubrange(m.range) }
        let filler = #/(?i)^(?:hey |hi |ok |okay )?(?:sarathi[, ]+)?(?:(?:can|could|would|will) (?:you|u) |please |pls |plz |just |i want you to |i want to |i wanna |let's |lets |help me (?:to )?|then |and |now |also )/#
        while let m = t.prefixMatch(of: filler), m.0.count > 0, m.0.count < t.count { t.removeSubrange(m.range) }
        if let m = t.firstMatch(of: #/(?i),? (?:please|pls|plz|for me|now|thanks|thank you)$/#) { t.removeSubrange(m.range) }
        if let m = t.prefixMatch(of: #/(?i)(open|play|search|close|call|start|show|turn|set|go|google)(?:,| and)? (?=\1\b)/#) { t.removeSubrange(m.range) }   // "open and open Chrome"
        return t.trimmingCharacters(in: CharacterSet(charactersIn: " .!?,"))
    }

    /// "add milk to my list and open Spotify" -> two parts. Splits only where a new instruction begins.
    /// "open youtube, gmail and notes" is three things to open.
    static func several(_ s: String) -> [String]? {
        guard let m = tidy(s).wholeMatch(of: #/(?i)(?:please |can you |could you )*(?:open|launch|open up|go to) (.+)/#) else { return nil }
        let l = String(m.1).split(separator: #/(?i),? and |, /#).map { String($0).trimmingCharacters(in: .whitespaces) }
        guard (2...6).contains(l.count), l.allSatisfy({ $0.split(separator: " ").count <= 3 && parse($0) == nil && $0.firstMatch(of: try! Regex("(?i)^(?:\(verbs)|\\w+ing|then|also|google|click|type|scroll|press|tap)\\b")) == nil }) else { return nil }
        return l.map { "open " + $0 }
    }
    static func parts(_ s: String) -> [String] {
        if Control.whole(s) { return [tidy(s)] }
        if case .todo? = parse(s), s.firstMatch(of: #/(?i)(?:add|put)(?: it| that| this| them)? (?:to|on|in) (?:my |the )?(?:to-?do )?(?:list|todos?|tasks)[.!]?$/#) != nil { return [tidy(s)] }
        if case .search? = parse(s), s.firstMatch(of: #/(?i)(?:search|google|look) (?:it|that|this)(?: up| online)?[.!]?$/#) != nil { return [tidy(s)] }
        if case .mac(let k, _, _)? = parse(s), ["email", "message", "note", "calc", "routine", "remember"].contains(k) { return [tidy(s)] }
        if let l = several(s) { return l }
        if let m = s.firstMatch(of: #/(?i)^(.*\bweather\b.*?),? and (?=(?:when|what|do|am|how)(?:'s|’s| )(?!.*\bweather\b))(.+)$/#) { return [tidy(String(m.1)), tidy(String(m.2))] }   // two questions in one
        let joint = try! Regex("(?i)(?:,? and then |,? and also |,? then |,? and |, |; |\\. )(?=(?:please |also )?(?:\(verbs))\\b)").matchingSemantics(.unicodeScalar)
        if s.firstMatch(of: #/(?i)\b(?:open|go to|go on) (?:google maps|maps|google images|images|google news|youtube|google|wikipedia|amazon|github|spotify|reddit|netflix|flipkart|ebay|pinterest|stack ?overflow|play ?store) and (?:search|look|play|watch|find|put on)/#) != nil, let a = parse(s), case .search = a { return [tidy(s)] }
        return s.split(separator: joint).map { tidy(String($0)) }.filter { !$0.isEmpty }
    }

    /// The detail in a request, once we know what kind it is: "we ran out of sugar" -> "sugar".
    static func core(_ s: String, _ kind: String) -> String {
        var t = tidy(s).replacingOccurrences(of: "’", with: "'")
        func cut(_ p: String) { t = tidy(t.replacingOccurrences(of: "(?i)" + p, with: " ", options: .regularExpression).replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression)) }
        switch kind {
        case "focus":
            cut("(?:for )?\\b(?:\\d{1,3}|an?|half an|one|two|ten|fifteen|twenty|thirty) ?-?(?:m|mins?|minutes?|h|hrs?|hours?)\\b(?: of)?")
            cut("^(?:i'm (?:going|about) to |i am going to |time to |let me |start |begin |do |time me (?:while i |for )?|help me |stay |keep |put me in )+")
            cut("^(?:focus(?:ed)?|study(?:ing)?|concentrat(?:e|ing)|revis(?:e|ing)|work(?:ing)?|session|timer|time me|count down|pomodoro)\\b(?: (?:on|for|mode|session))?"); cut("^(?:of|on|for|while|a|the) ")
        case "todo":
            cut("^(?:i(?:'ve| have)? ?(?:should|must|need(?:s)?|have|gotta|got|'ve got|still need|want)(?: to)?|gotta|need to|have to|must|we(?:'re| are| have)? ?(?:ran out of|run out of|out of|need|have no|have to|should|must)(?: to)?|remember to|don't (?:let me )?forget(?: to)?:?|(?:note|jot|write)(?: down)?(?: that)?|new task:?|make a note(?: to| that)?|add|put)\\b"); cut("^(?:i )?(?:need(?:s)? |have |get |buy )?(?:to )?(?=get my|buy|renew)"); cut("^more "); cut(" left$"); cut(",? ?(?:down )?(?:as a task|(?:add|put)(?: it)? (?:to|on|in) (?:my |the )?(?:to-?do )?(?:list|tasks|todos))$")
        case "done": cut("^(?:i(?:'ve| have)? )?(?:already |just )*(?:finished|completed|done|did|bought|got|returned|called|cleaned|sorted out|check(?:ed)? off|cross(?:ed)? off|remove|tick off)\\b"); cut("(?: (?:is|are|has been|have been|was))?(?: (?:all|now))* (?:done|finished|complete|completed|bought|watered|over)$"); cut(" (?:from|off) my list$"); cut("^(?:the|my|with) ")
        case "remind": cut("\\b(?:remind me|(?:don't|do not) let me forget|wake me(?: up)?|ping me|alert me|nudge me|tell me|let me know|set an alarm|warn me|reminder|alarm)\\b"); cut("^(?:about|to|that|for|when it's|of) "); if t.isEmpty { t = s.localizedCaseInsensitiveContains("wake") ? "Wake up" : "Time's up" }
        case "close": cut("^(?:close|quit|exit|shut|kill|end|stop)(?: down)? "); cut("^(?:the|my) "); cut("(?: app| window| program)$")
        case "file": cut("^(?:where(?:'s| is| are| did i (?:save|put))|find|look for|search(?: for)?|locate|show me|i can't find|i lost) "); cut("^(?:the|my|a) "); cut("^(?:files? (?:called|named|about) |file )"); cut("(?: files?| document| on (?:my|this) (?:computer|mac|laptop))$")
        case "email": cut("^(?:write|send|draft|compose|make)?(?: an?| the)? ?(?:email|e-mail|mail|reply)\\b"); cut("^to ")
        case "message": cut("^(?:write|send|draft)?(?: an?| the)? ?(?:whatsapp message|whatsapp|text message|text|message|msg|tell)\\b"); cut("^to ")
        case "design": cut("^(?:make|design|create|draw|generate|build)(?: me)?(?: an?| the| some)? ?")
        case "shop": cut("^(?:buy|order|get|purchase|shop for)(?: me)?(?: an?| the| some)? ?"); cut(" (?:on|from) (?:amazon|flipkart|online)$")
        case "note": cut("^(?:write|make|take|save|jot|new|add|open)?(?: down)?(?: an?| the)? ?(?:quick )?note(?:pad)?\\b(?: down)?"); cut("^(?:that says|saying|that|to|:) ?")
        case "open": cut("^(?:i (?:want|need)(?: to use)? |can i |get |open |load |start |launch |bring |pull |take me to |go to |go on |show me |up )+"); cut("^(?:the|my|to) "); cut("\\b(?: up| open| running| app| website| for me)+$")
        default: cut("^(?:i (?:want|feel like|would like)(?: to)? |to |hear(?:ing)? |listen(?:ing)?(?: to)? |watch(?:ing)? |let me |put on |play |search(?: the web)?(?: for)? |find(?: out)?(?: about)? |look(?: up| for)? |show me |some |a |an |me |videos? (?:of|about) |songs? (?:by|of) )+"); cut(" (?:online|on the web|on youtube|on google|on the internet)$")
        }
        return t.isEmpty ? tidy(s) : t
    }

    static func number(_ s: Substring) -> Int? {
        let w = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "five": 5, "ten": 10, "fifteen": 15, "twenty": 20, "thirty": 30, "forty five": 45, "sixty": 60]
        return Int(s) ?? w[s.lowercased()]
    }

    /// "an hour", "45 minutes" -> minutes
    static func length(in s: String) -> Int? {
        if s.firstMatch(of: #/(?i)\bhalf an hour\b/#) != nil { return 30 }
        guard let m = s.firstMatch(of: #/(?i)\b(\d{1,3}|an?|one|two|three|five|ten|fifteen|twenty|thirty|sixty)[ -]?(m|mins?|minutes?|h|hrs?|hours?)\b/#) else { return nil }
        return number(m.1).map { $0 * (m.2.lowercased().first == "h" ? 60 : 1) }
    }

    /// Finds a time in the text. Returns it with the text around it.
    static var clock: Date?   // the tests pretend it is 10 in the morning, so "tonight" means the same whenever they run
    static func time(in s: String, now: Date = Rules.clock ?? Date()) -> (Date, String)? {
        let cal = Calendar.current
        func rest(_ r: Range<String.Index>) -> String {
            tidy((s[..<r.lowerBound] + " " + s[r.upperBound...]).replacingOccurrences(of: "  ", with: " "))
        }
        if let m = s.firstMatch(of: #/(?i)\b(?:in|after) (?:(half an hour)|(\d+|an?|one|two|three|five|ten|fifteen|twenty|thirty) ?(s|secs?|seconds?|m|mins?|minutes?|h|hrs?|hours?|days?))\b/#) {
            if m.1 != nil { return (now + 1800, rest(m.range)) }
            guard let n = number(m.2!), let u = m.3?.lowercased().first else { return nil }
            return (now + Double(n) * (u == "d" ? 86400 : u == "h" ? 3600 : u == "s" ? 1 : 60), rest(m.range))
        }
        let days = "monday|tuesday|wednesday|thursday|friday|saturday|sunday"
        let day = try! Regex("(?i)\\b(?:on |this |next )?(today|tonight|tomorrow|\(days))(?: (morning|afternoon|evening|night))?\\b", as: (Substring, Substring, Substring?).self)
        let clock = #/(?i)\b(?:at|by|for|@) ?(?:(\d{1,2})(?:[:.](\d\d))? ?(am|pm|a\.m|p\.m)?|(noon|midnight))(?: o'?clock)?(?![\w:])|\b(\d{1,2})(?:[:.](\d\d))? ?(am|pm)\b/#
        let d = s.firstMatch(of: day), c = s.firstMatch(of: clock)
        guard d != nil || c != nil else { return nil }
        var left = s
        for r in [d?.range, c?.range].compactMap({ $0 }).sorted(by: { $0.lowerBound > $1.lowerBound }) { left.replaceSubrange(r, with: " ") }
        left = tidy(left.replacingOccurrences(of: #" {2,}"#, with: " ", options: .regularExpression))
        let word = d?.output.1.lowercased(), part = d?.output.2?.lowercased() ?? (word == "tonight" ? "night" : nil)
        var h: Int?, m = 0, half: String?
        if let c {
            if let w = c.output.4 { h = w.lowercased() == "noon" ? 12 : 0; half = "24" }
            else { h = Int(c.output.1 ?? c.output.5 ?? ""); m = Int(c.output.2 ?? c.output.6 ?? "0") ?? 0; half = (c.output.3 ?? c.output.7)?.lowercased().replacingOccurrences(of: ".", with: "") }
            guard let x = h, x < 24, m < 60 else { return nil }
        }
        guard let word else {
            if half == "24" { return cal.nextDate(after: now, matching: DateComponents(hour: h, minute: 0), matchingPolicy: .nextTime).map { ($0, left) } }
            return Brain.next(h!, m, half, from: now).map { ($0, left) }
        }
        var base = cal.startOfDay(for: now)
        if word == "tomorrow" { base = cal.date(byAdding: .day, value: 1, to: base)! }
        else if let i = days.split(separator: "|").firstIndex(of: Substring(word)) {
            let n = cal.component(.weekday, from: now), w = (i + 1) % 7 + 1   // Sunday is 1
            base = cal.date(byAdding: .day, value: (w - n + 7) % 7 == 0 ? 7 : (w - n + 7) % 7, to: base)!
        }
        var hour = h ?? ["morning": 9, "afternoon": 15, "evening": 18, "night": 20][part ?? ""] ?? 9
        if h != nil, half != "24" {
            if half == "pm" { hour = hour % 12 + 12 } else if half == "am" { hour %= 12 }
            else if hour < 12, s.firstMatch(of: #/(?i)\bwake\b/#) == nil, part == "evening" || part == "night" || part == "afternoon" || (hour < 7 && part == nil) { hour += 12 }
        }
        guard var out = cal.date(bySettingHour: hour, minute: m, second: 0, of: base) else { return nil }
        if out <= now { out = word == "today" || word == "tonight" ? now + 3600 : out + 86400 }
        return (out, left)
    }

    static func parse(_ raw: String) -> Act? {
        let t = tidy(raw), l = t.lowercased()
        if let a = Control.parse(t) { return a }
        if let a = Extras.parse(t.replacingOccurrences(of: "’", with: "'")) ?? Post.parse(t) { return a }
        switch l {
        case "help", "commands", "what can you do", "what can u do": return .help
        case "stop focus", "end focus", "stop", "unfocus", "stop timer", "stop the timer", "cancel timer", "cancel the timer", "stop focusing": return .stopFocus
        case "mirror", "mirror phone", "mirror my phone", "open phone", "open my phone", "show phone", "show my phone", "show me my phone", "phone": return .phone("mirror")
        case "stop mirror", "stop mirroring", "close phone", "close my phone", "stop my phone": return .phone("stop")
        case "screenshot", "phone screenshot", "screenshot my phone", "take a screenshot of my phone", "take a phone screenshot": return .phone("screenshot")
        case "open up the dell", "open up my dell", "open up my laptop", "dell", "laptop", "open dell", "open my dell", "open the dell", "open laptop", "open my laptop", "open latitude", "show my dell", "show my laptop", "connect to my dell": return .laptop
        case "dance", "juggle", "trip", "chase": return .trick(l)
        case "chase my cursor", "chase cursor", "chase me", "chase my mouse": return .trick("chase")
        case "clear": return .clear
        case "list", "my list", "show my list", "show list", "todos", "to-dos", "show my todos", "my todos", "what's on my list", "whats on my list", "what do i have to do": return .list
        case _ where l.wholeMatch(of: #/(?:show me |tell me )?what (?:do )?(?:i|i've) (?:still )?(?:have|need|got) (?:left )?to (?:do|finish|get done)(?: today| now)?|what(?:'s| is) left to do(?: today)?/#) != nil: return .list
        case _ where l.wholeMatch(of: #/(?:do |show me )?(?:a |your |some )?(?:little |silly |quick |happy )?(dance|juggle|juggling|dancing)(?: moves?)?(?: for me)?/#) != nil: return .trick(l.contains("juggl") ? "juggle" : "dance")
        case _ where l.wholeMatch(of: #/(?:how (?:long|much time|many minutes) (?:is |are |do i have )?left)(?: on (?:my|the) timer)?/#) != nil: return .timeLeft
        case "time left", "how long left", "how much time left", "how much time is left": return .timeLeft
        case "limits", "my limits", "claude limits": return .limits
        case "focus", "focus mode", "start focus", "start focusing", "start focus mode", "turn on focus mode", "turn on focus": return .focus(25, "")
        default: break
        }
        if let m = t.wholeMatch(of: #/(?i)(.+?),? (?:and )?(?:please )?(?:add|put)(?: it| that| this| them)? (?:to|on|in) (?:my |the )?(?:to-?do )?(?:list|todos?|tasks)/#), !m.1.lowercased().hasPrefix("add "), m.1.firstMatch(of: #/(?i), .*\b(?:open|start|remind)\b/#) == nil { return .todo(core(String(m.1), "todo")) }
        if let m = t.wholeMatch(of: #/(?i)(.+?),? (?:and )?(?:search|google|look)(?: for)? (?:it|that|this)(?: up| online)?/#) { return .search(String(m.1), "google") }
        if let a = Mac.parse(t, l) { return a }
        let unit = "(m|min|mins|minutes?|h|hrs?|hours?)"
        func mins(_ n: Substring, _ u: Substring?) -> Int { (number(n) ?? 25) * (u?.lowercased().first == "h" ? 60 : 1) }
        func re(_ p: String) -> Regex<(Substring, Substring, Substring, Substring?)> { try! Regex(p, as: (Substring, Substring, Substring, Substring?).self) }
        let num = "(\\d{1,3}|an|one|two|ten|fifteen|twenty|thirty|forty five|sixty)"
        for p in ["(?i)(?:set|start|begin|put on|do|run|let me do|time)?(?: me)? ?(?:a |an )?(?:focus )?(?:timer|focus|focus mode|focus session)?(?: of| for)? ?\(num)[ -]?\(unit)(?: (?:focus )?(?:timer|focus|focus session|session))?(?: (?:for|on|to do|to|of) (.+))?",
                  "(?i)(?:study|work|revise|read|practi[sc]e)(?: for)? \(num)[ -]?\(unit)(?: (?:on|of) (.+))?"] {
            if let m = t.wholeMatch(of: re(p)) {
                let what = m.output.3.map(String.init) ?? ""
                return .focus(mins(m.output.1, m.output.2), ["it", "that", "this", "me"].contains(what.lowercased()) ? "" : what)
            }
        }
        if let m = t.wholeMatch(of: #/(?i)focus (\d{1,3}) ?(?:m|mins?|minutes?)?(?: (?:on |for )?(.+))?/#) { return .focus(Int(m.1)!, m.2.map(String.init) ?? "") }
        if let m = t.wholeMatch(of: #/(?i)(?:study|revise|practi[sc]e|work on|read) (.+?) for (?:.+)/#), let n = length(in: t) { return .focus(n, String(m.1)) }
        if let m = t.wholeMatch(of: #/(?i)(?:start|begin) (?:studying|revising|reading|practi[sc]ing|working on|writing)(?: (.+?))?(?: for .+)?/#) { return .focus(length(in: t) ?? 25, m.1.map(String.init) ?? "") }
        if let m = t.wholeMatch(of: #/(?i)focus on (.+?)(?: for (\d{1,3}) ?(m|mins?|minutes?|h|hrs?|hours?))?/#) { return .focus(m.2.map { mins($0, m.3) } ?? 25, String(m.1)) }
        if let m = t.wholeMatch(of: #/(?i)(?:take |start |have )?(?:a |an )?(?:(\d{1,2})[ -]?(?:m|min|mins|minutes?)? )?break(?: (?:for |of )?(\d{1,2}).*)?/#) { return .rest((m.1 ?? m.2).flatMap { Int($0) } ?? 5) }
        if let m = t.wholeMatch(of: #/(?i)(?:give me|do|spend) .+? (?:of|on|doing) (.+?)(?: time)?/#), let n = length(in: t), t.firstMatch(of: #/(?i)more/#) == nil { return .focus(n, String(m.1)) }
        if t.wholeMatch(of: #/(?i)(?:take|have|i need) (?:a |some )?(?:quick |short |little )?(?:breather|rest|break)/#) != nil { return .rest(5) }
        if let m = t.wholeMatch(of: #/(?i)(?:add|give me)(?: another)? (\d{1,3}|one|two|three|five|ten|fifteen|twenty|thirty) ?(?:more )?(?:m|min|mins|minutes)(?: more)?(?: to (?:the|my) timer)?/#) { return .extend(number(m.1) ?? 5) }
        if let m = t.wholeMatch(of: #/(?i)(?:set a reminder|set reminder|reminder|remind me|remind)\b[: ]*(.*)/#) {
            guard let (d, x) = time(in: String(m.1)) else {
                let w = strip(String(m.1)); return w.isEmpty ? nil : .todo(w)
            }
            let w = strip(x); return w.isEmpty ? nil : .remind(w, d)
        }
        if let m = t.wholeMatch(of: #/(?i)(?:add|put|write|stick) (.+?) (?:to|on|in|into|onto) (?:my |the )?(?:to-?do|to do|todo|shopping|grocery|groceries)?s? ?(?:list|to-?dos?|to do)/#) { return .todo(String(m.1)) }
        if let m = t.wholeMatch(of: #/(?i)(?:need to |have to |must |don't let me forget to )?(?:remember|not forget) to (.+)/#), time(in: t) == nil { return .todo(String(m.1)) }
        if let m = t.wholeMatch(of: #/(?i)(?:todo|to-do|to do|add todo|add a todo|add to-do|new todo|add to my list|add to list)[: ]+(.+)/#) { return .todo(strip(String(m.1))) }
        if let m = t.wholeMatch(of: #/(?i)add ([a-z].+)/#), m.1.firstMatch(of: #/\d/#) == nil { return .todo(String(m.1)) }
        if let m = t.wholeMatch(of: #/(?i)(?:tick off|tick|done with|done|finished|mark|i finished|i've finished|i did|i've done|i'm done with|i(?:'ve| have)? already (?:did|done|bought|finished|got)|cross off|cross out)[: ]+(.+?)(?: as done| off my list| from my list| off)?/#) { return .done(String(m.1)) }
        if let m = l.wholeMatch(of: #/(?:wear|put on|outfit)(?: an?| the| your)? ?(\w+)(?: hat| outfit)?/#), let o = Outfit.allCases.first(where: { $0.rawValue == m.1 || $0.label.lowercased() == m.1 }) { return .wear(o.rawValue) }
        if let m = t.wholeMatch(of: #/(?i)(?:search|look|google) (?:on |up on )?(google maps|maps|google images|images|google news|youtube|google|wikipedia|amazon|github|spotify|reddit|netflix|flipkart|ebay|pinterest|stack ?overflow|play ?store) for (.+)/#) { return .search(String(m.2), Places.engine(String(m.1))) }
        if let m = t.wholeMatch(of: #/(?i)(?:open|go to|go on) (google maps|maps|google images|images|google news|youtube|google|wikipedia|amazon|github|spotify|reddit|netflix|flipkart|ebay|pinterest|stack ?overflow|play ?store) and (?:search|look)(?: up)?(?: for)? (.+)/#) { return .search(String(m.2), Places.engine(String(m.1))) }
        if let m = t.wholeMatch(of: #/(?i)(?:open|go to|go on) youtube and (?:play|watch|find|put on) (.+)/#) { return .search(String(m.1), "youtube") }
        if let m = t.wholeMatch(of: #/(?i)(?:open|get|show|give)?(?: me)? ?(?:the )?(?:directions|route|navigate|navigation) to (.+)/#) { return .search(String(m.1), "directions") }
        if let m = t.wholeMatch(of: #/(?i)(?:find|show|get)(?: me)? (?:some |a few )?(?:images|pictures|photos|pics) of (?!my |me\b|our )(.+)/#) { return .search(String(m.1), "images") }
        if let m = t.wholeMatch(of: #/(?i)play (.+?) (?:on|in) spotify/#) { return .search(String(m.1), "spotify") }
        if let m = t.wholeMatch(of: #/(?i)(?:find|show|get)(?: me)? (?:a |some |any )?(?:good )?(?:videos?|songs?|music)(?: about| on| of| by| from)? (.+)/#) { return .search(String(m.1), "youtube") }
        if let m = t.wholeMatch(of: #/(?i)(?:search for|search up|search|google|look up|find(?: me)?)(?: for)? (.+?)(?: (?:on|in) (google maps|maps|google images|images|google news|youtube|google|wikipedia|amazon|github|spotify|reddit|netflix|flipkart|ebay|pinterest|stack ?overflow|play ?store))?/#) { return .search(String(m.1), m.2.map { Places.engine(String($0)) } ?? "google") }
        if let m = t.wholeMatch(of: #/(?i)(?:play|watch) (.+?)(?: on youtube)?/#), m.1.firstMatch(of: #/(?i) on spotify$/#) == nil { return .search(String(m.1), "youtube") }
        if let m = t.wholeMatch(of: #/(?i)(?:go to|switch to|jump to) (?:the |my )?(.+?)(?: chat)?/#) { return .chat(String(m.1)) }
        if let m = t.wholeMatch(of: #/(?i)(?:open|launch|start|visit|pull up|bring up|fire up) (?:up )?(?:the |my )?([^,]{1,60}?)(?: app| website)?/#), m.1.split(separator: " ").count <= 4 { return .open(String(m.1)) }
        return nil
    }
    private static func strip(_ s: String) -> String {
        var t = tidy(s)
        if let m = t.prefixMatch(of: #/(?i)(?:to|about|that|of|for) (?:i (?:have|need) to )?/#) { t.removeSubrange(m.range) }
        return tidy(t)
    }
}
