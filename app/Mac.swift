import AppKit

/// What Sarathi can do to this Mac. Nothing here deletes, pays, posts or sends anything.
enum Mac {
    // MARK: understanding

    static func parse(_ t: String, _ l: String) -> Act? {
        func m(_ p: String, _ s: String? = nil) -> [String]? {
            guard let r = try? NSRegularExpression(pattern: "^(?:\(p))$", options: .caseInsensitive) else { return nil }
            let s = s ?? l, n = s as NSString
            guard let x = r.firstMatch(in: s, range: NSRange(location: 0, length: n.length)) else { return nil }
            return (0..<x.numberOfRanges).map { x.range(at: $0).location == NSNotFound ? "" : n.substring(with: x.range(at: $0)) }
        }
        func has(_ s: String, _ p: String) -> Bool { s.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil }
        if let r = Sums.result(l) { return .mac("calc", r, 0) }
        let pc = "(?:my |the |this )?(?:mac|macbook|pc|computer|laptop)"
        if m("(?:un)?mute(?: (?:it|the )?(?:sound|volume|computer|laptop|mac))?|(?:turn|switch) (?:the )?(?:sound|volume) (?:off|on)|(?:turn|switch) (?:off|on) (?:the )?sound|silence") != nil { return .mac("volume", "mute", 0) }
        if let x = m("(?:set |turn |put |make )?(?:the |my )?(volume|sound|brightness|screen brightness)(?: level)? (?:to |at )?(\\d{1,3}) ?(?:%|percent)?") { return .mac(x[1].contains("bright") ? "brightness" : "volume", "set", max(1, min(100, Int(x[2])!))) }
        if let x = m("(?:turn |make |set )?(?:the |my |it )?(?:(volume|sound|music) )?(?:(up|down)|(louder|quieter|softer))(?: (?:the |my )?(volume|sound|music))?(?: a (?:bit|little))?"), !(x[1] + x[3] + x[4]).isEmpty { return .mac("volume", x[2] == "up" || x[3] == "louder" ? "up" : "down", 0) }
        if let x = m("(increase|raise|decrease|lower|reduce) (?:the |my )?(?:screen )?(volume|sound|brightness)(?: a (?:bit|little))?") { return .mac(x[2] == "brightness" ? "brightness" : "volume", ["increase", "raise"].contains(x[1]) ? "up" : "down", 0) }
        if let x = m("(?:turn |make |set )?(?:the |my |it )?(?:screen |brightness )?(?:(brighter|dimmer|darker)|(up|down) (?:the )?brightness)|(?:turn )?(?:the |my )?(?:screen )?brightness (up|down)(?: a (?:bit|little))?") { return .mac("brightness", has(x[0], "brighter|up") ? "up" : "down", 0) }
        if m("(?:pause|resume|play|stop)(?: (?:the |my |this )?(?:music|song|video|media))?") != nil { return .mac("media", "play", 0) }
        if m("(?:play |skip to |go to )?(?:the )?(?:next|previous|last)(?: (?:song|track|video|one))|skip(?: (?:this|the|it)?(?: ?(?:song|track))?)?") != nil { return .mac("media", has(l, "prev|last") ? "previous" : "next", 0) }
        if m("lock(?: (?:\(pc)|(?:my |the )?screen))?") != nil { return .mac("lock", "", 0) }
        if m("put \(pc) to sleep|sleep|go to sleep") != nil { return .mac("power", "sleep", 0) }
        if m("(?:restart|reboot)(?: \(pc))?") != nil { return .mac("power", "restart", 0) }
        if m("(?:shut ?down|power off)(?: \(pc))?|(?:turn|switch) off \(pc)") != nil { return .mac("power", "shutdown", 0) }
        if m("(?:take (?:a |me a )?|capture )(?:screen ?shot|picture of (?:my|the) screen|(?:my |the )?screen)(?: (?:of )?(?:my |the |this )?(?:screen|mac|computer))?") != nil { return .mac("shot", "", 0) }
        if m("(?:how much |what's (?:my |the )?|check (?:my |the )?|show )?battery(?: (?:level|life|percentage|left|is left|status|do i have|do i have left))*|how much charge(?: is left| do i have)?|is it charging") != nil { return .mac("battery", "", 0) }
        if m("show (?:me )?(?:the |my )?desktop|(?:minimi[sz]e|hide) (?:everything|all|(?:all )?(?:my )?windows)") != nil { return .mac("desktop", "", 0) }
        if let x = m("(?:turn (?:on|off) |switch (?:on|off) |open |connect (?:to )?|show )(?:the |my )?(wi-?fi|bluetooth|airplane mode|hotspot|night shift|dark mode|vpn)(?: settings)?(?: (?:on|off))?|turn (?:the |my )?(wi-?fi|bluetooth|airplane mode|hotspot|night shift|dark mode) (?:on|off)|(?:open |go to |show )(?:the |my )?(?!the |my )(\\w+(?: \\w+)?) settings") { if ["the", "my"].contains(x[3]) { return nil }; return .mac("settings", (x[1] + x[2] + x[3]).replacingOccurrences(of: "wi-fi", with: "wifi"), 0) }
        if let x = m("(?:close|quit|exit|kill) (?:the |my )?([^,]{1,40}?)(?: app| window)?", t), !has(l, "timer|session|focus|all |phone") { return .mac("close", x[1], 0) }
        if m("what(?:'s| is) the time(?: now)?|what time is it(?: now)?|(?:the )?time|tell me the time") != nil { return .mac("now", "time", 0) }
        if m("what(?:'s| is) (?:the |today's )?(?:date|day)(?: today| is it)?|what day is it(?: today)?|(?:today's )?date") != nil { return .mac("now", "date", 0) }
        if let x = m("(?:open (?:up )?|show |go to )(?:me )?(?:the |my )?(downloads|documents|pictures|photos|music|movies|videos|desktop)(?: folder)?") { return .mac("folder", x[1], 0) }
        if m("(?:where(?:'s| is| did i (?:save|put))|find|look for|locate) (?:the |my )?(?:.+? (?:file|files|document|pdf|folder)|(?:file|files|document|pdf) .+)") != nil { return .mac("file", Rules.core(t, "file"), 0) }
        if m("(?:make|take|write|save|new) (?:a |down )?(?:quick )?note(?: down)?[: ]+(.+)|note(?: that)?: ?(.+)") != nil, !has(t, "note (?:to|down) (?:self )?(?:buy|call|pay)") { return .mac("note", Rules.core(t, "note"), 0) }
        if m("(?:write |send |draft |compose )?(?:an? |the )?(?:email|e-mail|mail) (?:to )?(.+)") != nil { return .mac("email", Rules.core(t, "email"), 0) }
        if m("(?:send (?:an? )?)?(?:whatsapp|text|message|msg) (?:to )?(.+)") != nil, !has(l, "^text (?:file|editor|edit|size)") { return .mac("message", Rules.core(t, "message"), 0) }
        if let x = m("(?:tell|let) (\\w+)(?: know)? (?:on|by|over|through|via) (?:whatsapp|text|message) (?:that )?(.+)", t) { return .mac("message", x[1] + ", " + x[2], 0) }
        if m("(?:play|go to|go back to) the (?:song|track|video|one) before(?: (?:this|that)(?: one)?)?") != nil { return .mac("media", "previous", 0) }
        if has(l, "\\bweather\\b|will it rain|do i need an umbrella"), !has(l, "search|google") { return .mac("weather", place(t), 0) }
        return nil
    }
    private static func place(_ t: String) -> String { t.firstMatch(of: #/(?i)\b(?:in|at) (?!the\b)(\p{L}[\p{L} ]*?)(?: (?:today|tomorrow|tonight|now|this week))?$/#).map { String($0.1) } ?? "" }

    /// From the tiny brain's guess to a step.
    static func act(_ skill: String, _ t: String, _ context: String) -> Act? {
        func has(_ p: String) -> Bool { t.range(of: p, options: [.regularExpression, .caseInsensitive]) != nil }
        switch skill {
        case "volume": return .mac("volume", has("mute|silence") ? "mute" : has("too loud|down|lower|quiet|soft|reduce") ? "down" : "up", 0)
        case "brightness": return .mac("brightness", has("too bright|\\bdim|down|lower|reduce|hurt|darker") ? "down" : "up", 0)
        case "media": return .mac("media", has("previous|go back|last") ? "previous" : has("next|skip|don't like") ? "next" : "play", 0)
        case "lock", "battery", "desktop": return .mac(skill, "", 0)
        case "power": return !has("restart|reboot|shut|\\boff\\b|sleep|power down") ? nil : .mac("power", has("restart|reboot") ? "restart" : has("sleep") ? "sleep" : "shutdown", 0)
        case "screenshot": return .mac("shot", "", 0)
        case "settings": let x = context.isEmpty ? t : context + ", " + t; return Control.anyPage(x) == nil && x.range(of: "(?i)setting|preference", options: .regularExpression) == nil && Mac.pages.first(where: { x.range(of: "(?i)" + $0.0, options: .regularExpression) != nil }) == nil ? .no(t) : .mac("settings", x, 0)
        case "close_app":
            return .mac("close", closing(Rules.core(t, "close"), context), 0)
        case "find_file": return .mac("file", Rules.core(t, "file"), 0)
        case "open_folder": return .mac("folder", t.firstMatch(of: #/(?i)downloads?|documents?|pictures?|photos|music|movies|videos?|desktop/#).map { $0.0.lowercased() } ?? "documents", 0)
        case "email_draft": return .mac("email", Rules.core(t, "email"), 0)
        case "message_draft": return .mac("message", Rules.core(t, "message"), 0)
        case "design": return .mac("design", Rules.core(t, "design"), 0)
        case "shop": return .mac("shop", Rules.core(t, "shop"), 0)
        case "take_note": return .mac("note", Rules.core(t, "note"), 0)
        case "weather": return .mac("weather", place(t), 0)
        case "time_date": return .mac("now", has("\\btime\\b") ? "time" : "date", 0)
        default: return nil
        }
    }

    /// "I'm finished with Word, close it" -> Word
    static func closing(_ x: String, _ context: String) -> String {
        guard ["it", "that", "this"].contains(x.lowercased()), let c = context.firstMatch(of: #/(?i)\b(?:with|using|need) (?:the |my )?(.+?)(?: any ?more| now)?$/#) else { return x }
        return String(c.1)
    }

    // MARK: doing

    private static func script(_ s: String...) -> (code: Int32, out: String) { Store.sh("/usr/bin/osascript", s.flatMap { ["-e", $0] }) }
    static let pages: [(String, String)] = [("^storage$", "com.apple.settings.Storage"), ("^startup apps$", "com.apple.LoginItems-Settings.extension"), ("wi-?fi|internet", "com.apple.wifi-settings-extension"), ("bluetooth|headphone|pair", "com.apple.BluetoothSettings"), ("vpn|network|airplane|hotspot", "com.apple.Network-Settings.extension"), ("wallpaper|background", "com.apple.Wallpaper-Settings.extension"),
        ("dark mode|light mode|appearance|theme|accent", "com.apple.Appearance-Settings.extension"), ("sound|volume|speaker|mic", "com.apple.Sound-Settings.extension"), ("display|screen|bright|night shift|resolution", "com.apple.Displays-Settings.extension"), ("print", "com.apple.Print-Scan-Settings.extension"), ("update", "com.apple.Software-Update-Settings.extension"),
        ("mouse", "com.apple.Mouse-Settings.extension"), ("trackpad", "com.apple.Trackpad-Settings.extension"), ("keyboard", "com.apple.Keyboard-Settings.extension"), ("text|font|bigger|accessib", "com.apple.Accessibility-Settings.extension"), ("battery|power", "com.apple.Battery-Settings.extension"), ("notification", "com.apple.Notifications-Settings.extension"), ("privacy|permission", "com.apple.settings.PrivacySecurity.extension")]

    /// Files with those words in their name, newest first. "the latest screenshot" works too.
    static func find(_ x: String) -> [String] {
        var words = x.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !["the", "my", "a", "file", "files", "document", "called", "named"].contains($0) }; let last = !words.filter { ["latest", "last", "newest", "recent"].contains($0) }.isEmpty; words.removeAll { ["latest", "last", "newest", "recent", "most"].contains($0) }
        guard !words.isEmpty else { return [] }; let home = FileManager.default.homeDirectoryForCurrentUser
        let q = last && words.count == 1 && ["photo", "picture", "image", "download"].contains(words[0]) ? (words[0] == "download" ? "kMDItemFSName == \"*\" && kMDItemContentTypeTree != \"public.folder\"" : "kMDItemContentTypeTree == \"public.image\"") : words.prefix(6).map { "kMDItemFSName == \"*\($0)*\"cd" }.joined(separator: " && ")
        return Store.sh("/usr/bin/mdfind", ["-onlyin", words == ["download"] ? home.path + "/Downloads" : home.path, q]).out.split(separator: "\n").map(String.init).filter { !$0.contains("/Library/") && !$0.contains("/node_modules/") && !$0.contains("/.") }.prefix(300)
            .sorted { a, b in func d(_ p: String) -> Date { (try? FileManager.default.attributesOfItem(atPath: p)[.modificationDate] as? Date) ?? .distantPast }; return d(a) > d(b) }
    }
    static func perform(_ s: String, _ x: String, _ n: Int, open: (URL) -> Void) -> String {
        func web(_ base: String, _ key: String, _ q: String) { var u = URLComponents(string: base)!; u.queryItems = [URLQueryItem(name: key, value: q)]; if let v = u.url { open(v) } }
        switch s {   // these are safe to run in the tests
        case "calc": return x
        case "now": return x == "time" ? "It's \(Date().formatted(date: .omitted, time: .shortened))." : "It's \(Date().formatted(date: .complete, time: .omitted))."
        case "weather": web("https://www.google.com/search", "q", "weather \(x)".trimmingCharacters(in: .whitespaces)); return "Here's the weather."
        case "design": web("https://www.canva.com/search/templates", "q", x); return "Here are free designs to start from. Pick one and change the words."
        case "shop": web("https://www.amazon.in/s", "k", x); return "Here's what I found. You choose and buy."
        case "message": web("https://wa.me/", "text", x); return "I opened WhatsApp with a draft. Pick the person, fix the words, and press Send yourself."
        case "email":
            var u = URLComponents(); u.scheme = "mailto"; u.path = ""; u.queryItems = [URLQueryItem(name: "body", value: x)]; if let v = u.url { open(v) }
            return "I opened a new email. Check it, add who it's for, and press Send yourself."
        case "settings":
            let p = pages.first { x.range(of: $0.0, options: [.regularExpression, .caseInsensitive]) != nil }?.1
            open(URL(string: "x-apple.systempreferences:" + (p ?? ""))!); return "Here's the right page in System Settings. You flip the switch."
        default: break
        }
        if testing { return "(\(s))" }
        if let r = Control.perform(s, x, n, open: open) { return r }
        let home = FileManager.default.homeDirectoryForCurrentUser
        switch s {
        case "volume":
            if x == "mute" { _ = script("set volume output muted (not (output muted of (get volume settings)))"); return "Sound switched off or back on." }
            let r = script("set v to \(x == "set" ? "\(n)" : "(output volume of (get volume settings)) \(x == "up" ? "+ 12" : "- 12")")", "set volume output volume v", "output volume of (get volume settings)")
            return r.code == 0 ? "Volume is \(r.out.trimmingCharacters(in: .whitespacesAndNewlines))%." : "I couldn't change the volume. These speakers may have their own control."
        case "brightness": open(URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension")!); return "macOS doesn't let apps change brightness. Here's the slider, or use the sun keys."
        case "media":
            for app in ["Spotify", "Music"] where !NSRunningApplication.runningApplications(withBundleIdentifier: app == "Spotify" ? "com.spotify.client" : "com.apple.Music").isEmpty {
                let r = script("tell application \"\(app)\" to \(x == "next" ? "next track" : x == "previous" ? "previous track" : "playpause")")
                return r.code == 0 ? "Done, in \(app)." : "macOS blocked that. Allow Sarathi to control \(app) in System Settings, Privacy & Security, Automation."
            }
            return "I can control Spotify and Music, but neither is open. For videos, use the play key."
        case "lock": _ = Store.sh("/usr/bin/pmset", ["displaysleepnow"]); return "Screen off. It locks by itself if your Mac asks for a password when it wakes."
        case "power":
            if x == "sleep" { _ = Store.sh("/usr/bin/pmset", ["sleepnow"]); return "Good night." }
            // These two make macOS show its own "are you sure" window.
            let r = script("tell application \"loginwindow\" to «event aevt\(x == "restart" ? "rrst" : "rsdn")»")
            return r.code == 0 ? "Your Mac is asking if you're sure." : "macOS blocked that. Use the Apple menu instead."
        case "shot":
            let f = home.appendingPathComponent("Desktop/Sarathi \(Date().formatted(.iso8601.dateSeparator(.dash).timeSeparator(.omitted)).replacingOccurrences(of: "T", with: " ").replacingOccurrences(of: "Z", with: "")).png")
            return Store.sh("/usr/sbin/screencapture", ["-x", f.path]).code == 0 && FileManager.default.fileExists(atPath: f.path) ? "Saved on your Desktop." : "macOS blocked that. Allow Sarathi in System Settings, Privacy & Security, Screen Recording."
        case "battery":
            let o = Store.sh("/usr/bin/pmset", ["-g", "batt"]).out
            guard let p = o.firstMatch(of: #/(\d+)%; ([^;]+);(?: (\d+:\d+))?/#) else { return "This Mac has no battery." }
            return "Battery: \(p.1)%, \(p.2)\(p.3.map { $0 == "0:00" ? "" : ", about \($0) left" } ?? "")."
        case "close":
            let k = x.lowercased()
            let hit = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.bundleIdentifier != "com.apple.finder" && ($0.localizedName ?? "").lowercased().split(separator: " ").joined(separator: " ").range(of: "\\b" + NSRegularExpression.escapedPattern(for: k) + "\\b", options: .regularExpression) != nil }
            guard let a = hit.first else { return "I can't see \(x) open." }
            a.terminate(); return "Closing \(a.localizedName ?? x). If something isn't saved, it will ask you first."
        case "desktop": for a in NSWorkspace.shared.runningApplications where a.activationPolicy == .regular { a.hide() }; return "Everything's hidden. Click an app in the Dock to bring it back."
        case "folder":
            let d = x.hasPrefix("down") ? "Downloads" : x.hasPrefix("doc") ? "Documents" : x.hasPrefix("pic") || x == "photos" ? "Pictures" : x == "music" ? "Music" : x.hasPrefix("mov") || x.hasPrefix("vid") ? "Movies" : "Desktop"
            open(home.appendingPathComponent(d)); return "Opening \(d)."
        case "file":
            let f = find(x); guard let one = f.first else { return "I couldn't find a file with “\(x)” in its name." }
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: one)])
            return "Found \((one as NSString).lastPathComponent)" + (f.count > 1 ? ". Also: " + f.dropFirst().prefix(3).map { ($0 as NSString).lastPathComponent }.joined(separator: ", ") : "") + "."
        case "note":
            let f = home.appendingPathComponent("Documents/Sarathi notes.txt"), line = Data("\(Date().formatted(date: .abbreviated, time: .shortened))  \(x)\n".utf8)
            do {
                if let h = try? FileHandle(forWritingTo: f) { try h.seekToEnd(); try h.write(contentsOf: line); try h.close() }
                else if !FileManager.default.fileExists(atPath: f.path) { try line.write(to: f) } else { throw CocoaError(.fileWriteNoPermission) }
                return "Noted in Documents, “Sarathi notes”."
            } catch { return "macOS blocked that. Allow Sarathi to use Documents in System Settings, Privacy & Security, Files & Folders." }
        default: return "I'm not sure what you mean."
        }
    }
}

/// Sums and unit changes, worked out exactly. Never guessed by an AI.
enum Sums {
    private static let units: [String: (Int, Double)] = ["mm": (1, 0.001), "cm": (1, 0.01), "m": (1, 1), "km": (1, 1000), "in": (1, 0.0254), "ft": (1, 0.3048), "mi": (1, 1609.344), "g": (2, 1), "kg": (2, 1000), "lb": (2, 453.59237), "oz": (2, 28.349523125), "ml": (3, 1), "l": (3, 1000), "kmh": (4, 1), "mph": (4, 1.609344)]
    private static let names = ["inch": "in", "inches": "in", "foot": "ft", "feet": "ft", "mile": "mi", "miles": "mi", "metre": "m", "meter": "m", "metres": "m", "meters": "m", "kilometre": "km", "kilometer": "km", "kilometres": "km", "kilometers": "km", "kms": "km", "centimetres": "cm", "centimeters": "cm", "kilo": "kg", "kilos": "kg", "kgs": "kg", "kilograms": "kg", "gram": "g", "grams": "g", "pound": "lb", "pounds": "lb", "lbs": "lb", "ounce": "oz", "ounces": "oz", "litre": "l", "liter": "l", "litres": "l", "liters": "l", "millilitres": "ml", "milliliters": "ml", "celsius": "c", "fahrenheit": "f", "km/h": "kmh", "kph": "kmh"]
    private static func show(_ d: Double) -> String { d.formatted(.number.precision(.fractionLength(0...6)).locale(Locale(identifier: "en_US"))) }

    static func result(_ raw: String) -> String? {
        var e = raw.replacingOccurrences(of: "^(?:what(?:'s| is|s)|calculate|work out|how much is|compute|convert|solve)\\s+", with: "", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: "?= "))
        if let q = e.wholeMatch(of: #/how many ([a-z]+) (?:are |is )?(?:there )?in (?:an? )?(\d+(?:\.\d+)?)? ?([a-z]+)/#) { e = "\(q.2 ?? "1") \(q.3) in \(q.1)" }
        if let u = e.wholeMatch(of: #/(-?\d+(?:\.\d+)?) ?(?:degrees? )?([a-z\/]+) (?:in|to|into) (?:degrees? )?([a-z\/]+)/#), let v = Double(u.1) {
            let a = names[String(u.2)] ?? String(u.2), b = names[String(u.3)] ?? String(u.3)
            if a == "c", b == "f" { return show(v * 9 / 5 + 32) + " °F" }; if a == "f", b == "c" { return show((v - 32) * 5 / 9) + " °C" }
            if let x = units[a], let y = units[b], x.0 == y.0 { return show(v * x.1 / y.1) + " " + b }
        }
        if e.wholeMatch(of: #/\d{1,2}[-\/]\d{1,2}[-\/]\d{2,4}/#) != nil || e.count > 200 { return nil }
        for (p, r) in [("(\\d),(?=\\d{3}\\b)", "$1"), ("(\\d+(?:\\.\\d+)?) ?(?:%|percent) of ", "($1/100)*"), ("\\bsquare root of (\\d+(?:\\.\\d+)?)", "($1)^0.5"), ("\\b(?:plus|and)\\b", "+"), ("\\bminus\\b", "-"), ("\\b(?:times|multiplied by|into|x)\\b|(?<=\\d)x(?=\\d)|×", "*"), ("\\b(?:divided by|over)\\b|÷", "/"), ("\\bsquared\\b", "^2"), ("\\bcubed\\b", "^3"), ("to the power of", "^"), (" ", "")] { e = e.replacingOccurrences(of: p, with: r, options: .regularExpression) }
        guard e.range(of: "^[\\d.+\\-*/^()]+$", options: .regularExpression) != nil, e.range(of: "\\d.*[+\\-*/^].*\\d", options: .regularExpression) != nil else { return nil }
        var p = Parser(s: Array(e)); guard let v = p.add(), p.i == p.s.count, v.isFinite else { return nil }
        return show(v)
    }
    private struct Parser {
        let s: [Character]; var i = 0
        mutating func add() -> Double? { guard var v = mul() else { return nil }; while i < s.count, "+-".contains(s[i]) { let o = s[i]; i += 1; guard let r = mul() else { return nil }; v = o == "+" ? v + r : v - r }; return v }
        mutating func mul() -> Double? { guard var v = neg() else { return nil }; while i < s.count, "*/".contains(s[i]) { let o = s[i]; i += 1; guard let r = neg() else { return nil }; v = o == "*" ? v * r : v / r }; return v }
        mutating func neg() -> Double? {
            if i < s.count, s[i] == "-" { i += 1; return neg().map { -$0 } }
            guard let v = atom() else { return nil }
            if i < s.count, s[i] == "^" { i += 1; return neg().map { pow(v, $0) } }
            return v
        }
        mutating func atom() -> Double? {
            if i < s.count, s[i] == "(" { i += 1; let v = add(); guard i < s.count, s[i] == ")" else { return nil }; i += 1; return v }
            let a = i; while i < s.count, s[i].isNumber || s[i] == "." { i += 1 }
            return Double(String(s[a..<i]))
        }
    }
}
