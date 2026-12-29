import AppKit

/// "Watch me start a backup": you do a job once, and it's kept as steps for Pilot mode. The Windows version is windows/src/Lesson.cs.
/// It notes the names of what you click and what you put in a box. It never reads key presses, password boxes or blocked apps.
struct Lesson {
    let name: String; private(set) var steps: [String] = [], app = "", odd = 0
    init(_ n: String) { name = n }

    private static func m(_ t: String, _ p: String) -> String? {
        guard let r = try? NSRegularExpression(pattern: "^(?:" + p + ")[.!]?$", options: .caseInsensitive), let x = r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
        return x.numberOfRanges > 1 ? Range(x.range(at: 1), in: t).map { String(t[$0]) } ?? "" : ""
    }
    /// The job's name in "watch me start a backup", empty for a bare "watch me", nil for anything else.
    static func wants(_ t: String) -> String? { m(t.trimmingCharacters(in: .whitespaces), "(?:please )?(?:watch (?:me|how i)|learn how (?:to|i)|let me (?:teach|show) you(?: how (?:to|i))?|i'll (?:teach|show) you(?: how (?:to|i))?)(?: (?:do this|do it|this))?(?:[:,]? (.+?))?") }
    static func ended(_ t: String) -> Bool { m(t.trimmingCharacters(in: .whitespaces), "(?:ok(?:ay)?,? )?(?:done|i'm done|that's it|that's all|finished|i'm finished|stop watching|save it|got it\\??|the end)") != nil }
    static func dropped(_ t: String) -> Bool { m(t.trimmingCharacters(in: .whitespaces), "(?:cancel|forget it|never ?mind|stop|don't save (?:it|that))") != nil }

    private static func clean(_ s: String, _ most: Int = 80) -> String { String(s.replacingOccurrences(of: "[\"“”\\s]+", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces).prefix(most)) }
    var full: Bool { steps.count >= 20 }
    private mutating func go(to a: String) { if a != app, !a.isEmpty { app = a; steps.append("open \(Lesson.clean(a))") } }
    mutating func click(_ what: String, in a: String) { let w = Lesson.clean(what); if full { return }; if w.isEmpty { odd += 1; return }; go(to: a); steps.append("click \"\(w)\"") }
    /// What you put in a box. The click on the box itself isn't needed any more.
    mutating func typed(_ text: String, _ box: String, search: Bool, in a: String) {
        let x = Lesson.clean(text, 300), b = Lesson.clean(box, 40); if x.isEmpty || full { return }
        if Extras.isSecret(x) || Extras.isSecret(b) || PilotRules.hide(x) != x { odd += 1; return }
        go(to: a); steps.append("type \"\(x)\"" + (search ? " in the search box" : b.isEmpty || ["text", "text box"].contains(b) || b.range(of: "[^\\w ]", options: .regularExpression) != nil ? "" : " in the \(b) field")); if search { steps.append("press enter") }
    }
    /// The job in words that Pilot mode reads.
    var text: String { "pilot: " + steps.joined(separator: " then ") }
    var list: String { steps.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n") }

    /// Lines of tests/lesson.txt: `w:` is a request, `l:` is what someone did.
    static func check(_ f: String) {
        var ok = 0, all = 0
        for l in ((try? String(contentsOfFile: f, encoding: .utf8)) ?? "").components(separatedBy: "\n") where l.contains(" => ") && !l.hasPrefix("#") {
            let p = l.components(separatedBy: " => "), x = String(p[0].dropFirst(3)); var got = ""
            if p[0].hasPrefix("w: ") { got = wants(x).map { $0.isEmpty ? "unnamed" : $0 } ?? (ended(x) ? "ended" : dropped(x) ? "dropped" : "none") }
            else { var o = Lesson("x"); for s in x.components(separatedBy: " ; ") { let b = s.components(separatedBy: "|"); if b[1] == "click" { o.click(b[2], in: b[0]) } else { o.typed(b[3], b[2], search: b[2] == "search", in: b[0]) } }; got = PilotRules.steps(o.text).map(\.key).joined(separator: " ; ") + (o.odd > 0 ? " ; left out \(o.odd)" : "") }
            all += 1; if got == p[1] { ok += 1 } else { print("MISS \(p[0])\n     want \(p[1])\n     got  \(got)") }
        }
        print("\(ok)/\(all) right")
    }
}

extension Pilot {
    /// Starts watching. Clicks in Sarathi's own windows don't count.
    func learn(_ name: String) -> String {
        guard Pilot.allowed else { return "First let me see the buttons: turn on SARATHI under System Settings, Privacy & Security, Accessibility." }
        forget(); lesson = Lesson(name); status = "Watching you…"
        let see: (NSEvent) -> Void = { [weak self] _ in let m = NSEvent.mouseLocation, top = NSScreen.screens.first?.frame.maxY ?? 0; self?.clicked(CGPoint(x: m.x, y: top - m.y)) }
        if let a = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown, handler: see) { eyes = [a] }
        return "I'm watching. Do it once, slowly, then tell me: done. I'll remember what you click and what you type in boxes, but never passwords."
    }
    func clicked(_ p: CGPoint, test: Bool = false) {
        filled(); guard var l = lesson else { return }
        guard let (t, pid) = Hands.at(p, mine: test) ?? { usleep(80_000); return Hands.at(p, mine: test) }(), let a = NSRunningApplication(processIdentifier: pid)?.localizedName else {
            // A click it can't name is counted, never lost in silence. Clicks on Sarathi itself don't matter.
            if NSApp.window(withWindowNumber: NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0)) == nil { l.click("", in: ""); lesson = l }; return
        }
        var s = Screen(); s.app = a; if PilotRules.blocked(s) != nil { l = Lesson(l.name); lesson = nil; forget(); status = ""; return }
        if t.kind == .field { box = (t, a) } else if t.value != "menu" { l.click(t.name, in: a) }; lesson = l; status = "Watching you… \(l.steps.count) steps"
    }
    /// Reads the box you were in, now that you've moved on.
    private func filled() {
        guard let (t, a) = box, var l = lesson else { return }; box = nil
        guard let r = t.ref, var x = Hands.words(r as! AXUIElement), x != t.value else { return }
        if t.long, !t.value.isEmpty, x.hasPrefix(t.value) { x = String(x.dropFirst(t.value.count)) }
        l.typed(x, t.name, search: t.search, in: a); lesson = l
    }
    /// What it learned, or nil when there's nothing.
    func learned() -> Lesson? { filled(); let l = lesson; forget(); return l.flatMap { $0.steps.isEmpty ? nil : $0 } }
    func forget() { eyes.forEach(NSEvent.removeMonitor); eyes = []; lesson = nil; box = nil; status = "" }
}
extension Hands {
    static func words(_ e: AXUIElement) -> String? { get(e, "AXSubrole") as? String == "AXSecureTextField" ? nil : get(e, "AXValue") as? String }
    /// What's under the mouse: the nearest thing that can be pressed, and the app it's in.
    static func at(_ p: CGPoint, mine: Bool = false) -> (Thing, pid_t)? {
        var hit: AXUIElement?; let all = mine ? AXUIElementCreateApplication(getpid()) : AXUIElementCreateSystemWide(); AXUIElementSetMessagingTimeout(all, 0.6); guard AXUIElementCopyElementAtPosition(all, Float(p.x), Float(p.y), &hit) == .success, var e = hit else { return nil }
        var pid: pid_t = 0; AXUIElementGetPid(e, &pid); if pid == getpid(), !mine { return nil }; var words = ""
        func t(_ k: String...) -> String { for a in k { if let s = get(e, a) as? String, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return s } }; return "" }
        for _ in 0..<7 {
            let role = get(e, "AXRole") as? String ?? ""
            switch role {
            case "AXMenuBarItem": return (Thing(kind: .button, name: t("AXTitle"), value: "menu"), pid)
            case "AXMenuItem": return (Thing(kind: .button, name: t("AXTitle").replacingOccurrences(of: "…", with: "")), pid)
            case "AXButton", "AXMenuButton", "AXPopUpButton", "AXCheckBox", "AXRadioButton", "AXSwitch", "AXLink", "AXDisclosureTriangle": let n = t("AXTitle", "AXDescription", "AXHelp"); return (Thing(kind: .button, name: n.isEmpty ? words : n), pid)
            case "AXTextField", "AXTextArea", "AXComboBox", "AXSearchField":
                let sub = get(e, "AXSubrole") as? String ?? ""; if sub == "AXSecureTextField" { return nil }
                return (Thing(kind: .field, name: t("AXDescription", "AXTitle", "AXPlaceholderValue", "AXHelp"), value: get(e, "AXValue") as? String ?? "", search: sub == "AXSearchField" || role == "AXSearchField", long: role == "AXTextArea", ref: e), pid)
            case "AXRow", "AXCell": let n = t("AXTitle", "AXDescription"); return (Thing(kind: .item, name: n.isEmpty ? words : n), pid)
            case "AXWindow", "AXApplication", "AXWebArea": return words.isEmpty ? nil : (Thing(kind: .text, name: words), pid)
            default: if words.isEmpty { words = String(t("AXValue", "AXTitle", "AXDescription").prefix(80)) }
            }
            guard let up = get(e, "AXParent") else { break }; e = up as! AXUIElement
        }
        return words.isEmpty ? nil : (Thing(kind: .text, name: words), pid)
    }
}
