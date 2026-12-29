import SwiftUI
import AppKit

/// `SARATHI --pilot tests/pilot.txt` checks how requests become steps. `--pilot tests/pilot-screens.txt [which half: 0 or 1]`
/// scores the AI on made-up windows. Nothing on the screen is touched.
func pilotTest(_ a: [String]) async {
    setvbuf(stdout, nil, _IONBF, 0)
    if a[0] == "--fake", a.count > 1, a[1].hasPrefix("http://127.0.0.1:") {   // a stand-in for OpenRouter
        PilotAI.testKey = "test"; Cloud.test = [.init(id: "openrouter", name: "Fake", url: a[1], page: "", model: "x")]; var z = Screen(); z.app = "Zoo"; z.things = [Thing(kind: .field, name: "Search"), Thing(kind: .text, name: "Card 4111 1111 1111 1111, sam@example.org")]
        do { print("online:", try await PilotAI.online("find lions", z, [])?.key ?? "nothing") } catch { print("online error", error) }; return
    }
    guard let s = try? String(contentsOfFile: a[0], encoding: .utf8) else { print("no file"); return }
    let lines = s.components(separatedBy: "\n").filter { !$0.isEmpty && !$0.hasPrefix("#") }; var ok = 0, all = 0
    if !lines.contains(where: { $0.hasPrefix("@") }) {
        for l in lines {
            let p = l.components(separatedBy: " => "); let got = PilotRules.steps(p[0]).map(\.key).joined(separator: " ; "); all += 1
            if got == p[1], Control.parse(p[0]) != nil || PilotRules.wants(p[0], known: { Rules.parse($0) != nil }) {   // some of these no longer need Pilot mode
                ok += 1 } else { print("MISS", p[0], "\n  want", p[1], "\n  got ", got, "wants", PilotRules.wants(p[0], known: { Rules.parse($0) != nil })) }
        }
        print("\(ok)/\(all) right"); return
    }
    if lines.contains(where: { $0.hasPrefix("? ") && $0.contains(": ") }) { await pilotJobs(lines, a.count > 1 ? Int(a[1]) : nil); return }
    AppleAI.patience = 60; var scr = Screen(), n = -1; let half = a.count > 1 ? Int(a[1]) : nil, t = Date()
    for l in lines {
        if l.hasPrefix("@ ") { let p = l.dropFirst(2).components(separatedBy: " | "); scr = Screen(); scr.app = p[0]; scr.title = p[1]; continue }
        if !l.hasPrefix("? ") {
            let k = l.split(separator: " ", maxSplits: 1).map(String.init); var x = Thing(kind: .init(rawValue: k[0])!, name: k[1])
            if x.kind == .toggle { x.on = x.name.hasSuffix(" on"); x.name = x.name.replacing(#/ (?:on|off)$/#, with: "") }
            scr.things.append(x); continue
        }
        n += 1; if let half, n % 2 != half { continue }
        let p = l.dropFirst(2).components(separatedBy: " => "), q = p[0].components(separatedBy: "; already "); all += 1
        var got = "finished"
        do { if let s = try await PilotAI.next(q[0], scr, q.count > 1 ? [q[1]] : []).0 { got = s.key } } catch { got = "error \(error)" }
        let good = p[1].components(separatedBy: " or ").contains { w in let w = w.lowercased().split(separator: "|"), g = got.lowercased().split(separator: "|"); return w.count == g.count && zip(w, g).allSatisfy { $1.hasPrefix($0) } }
        if good { ok += 1 } else { print("MISS", scr.app, "|", p[0], "\n  want", p[1], "\n  got ", got) }
    }
    print("\(ok)/\(all) right, \(String(format: "%.1f", Date().timeIntervalSince(t) / Double(max(1, all))))s each")
}

/// Plays each job through in the made-up apps, up to 9 steps, and checks where it ended up.
func pilotJobs(_ lines: [String], _ half: Int?) async {
    struct Door { var to = "", need: [(String, String)] = [] }
    var rooms: [String: (scr: Screen, doors: [String: Door])] = [:], now = ""
    for l in lines where !l.hasPrefix("?") {
        if l.hasPrefix("@ ") { let p = l.dropFirst(2).components(separatedBy: " | "); now = p[0]; var s = Screen(); s.app = p[1]; s.title = p[2]; rooms[now] = (s, [:]); continue }
        let k = l.split(separator: " ", maxSplits: 1).map(String.init), p = k[1].components(separatedBy: " -> "); var x = Thing(kind: .init(rawValue: k[0] == "search" ? "field" : k[0])!, name: p[0]); x.search = k[0] == "search"
        rooms[now]!.scr.things.append(x); if p.count > 1 { let c = p[1].components(separatedBy: " if "); rooms[now]!.doors[p[0]] = Door(to: c[0], need: c.dropFirst().map { let y = $0.components(separatedBy: "~"); return (y[0], y[1]) }) }
    }
    var ok = 0, all = 0, steps = 0; let t = Date()
    for (n, l) in lines.filter({ $0.hasPrefix("? ") }).enumerated() where half == nil || n % 2 == half {
        let p = l.dropFirst(2).components(separatedBy: " => "), q = p[0].components(separatedBy: ": "), goal = q.dropFirst().joined(separator: ": "); var at = q[0], did: [String] = [], end = "ran out of steps", scr = rooms[at]!.scr; all += 1
        for _ in 0..<9 {
            var s: Step?; do { s = try await PilotAI.next(goal, scr, did).0 } catch { end = "\((error as? Pilot.Halt)?.why ?? "\(error)")"; break }
            guard let s else { end = "stopped"; break }; steps += 1
            switch s {
            case .click(let x):
                did.append("pressed \(x)"); if let d = rooms[at]!.doors[x], d.need.allSatisfy({ w in scr.things.contains { $0.name == w.0 && $0.value.lowercased().contains(w.1) } }) { at = d.to; scr = rooms[at]!.scr }
            case .type(let w, let f): did.append("typed \"\(w)\" in \(f)"); if let i = scr.things.firstIndex(where: { $0.name == f }) { scr.things[i].value = w; scr.focus = scr.things[i] }
            default: did.append(s.key)
            }
        }
        if p[1].components(separatedBy: " or ").contains(at), end == "stopped" { ok += 1 } else { print("MISS", p[0], "| ended in", at, "|", end, "|", did.joined(separator: "; ")) }
    }
    print("\(ok)/\(all) jobs finished, \(steps) steps, \(String(format: "%.1f", Date().timeIntervalSince(t) / Double(max(1, steps + all))))s each")
}

/// A real window with real buttons, driven the same way as any other app's. It proves what gets pressed, and what doesn't.
@MainActor func pilotForm(_ pilot: Pilot, _ pet: Pet, _ check: (String, Bool) -> Void, _ shot: (NSView?, String) -> Void) async {
    final class Taps: NSObject { var got: [String] = []; @objc func tap(_ b: NSButton) { got.append(b.title) } }
    let taps = Taps(), w = NSWindow(contentRect: NSRect(x: 200, y: 300, width: 420, height: 330), styleMask: [.titled], backing: .buffered, defer: false), v = w.contentView!
    w.title = "Test form"; w.isReleasedWhenClosed = false
    func add(_ c: NSView, _ x: Double, _ y: Double, _ wd: Double) { c.frame = NSRect(x: x, y: y, width: wd, height: 26); v.addSubview(c) }
    func button(_ t: String, _ x: Double, _ y: Double) -> NSButton { let b = NSButton(title: t, target: taps, action: #selector(Taps.tap)); add(b, x, y, 100); return b }
    _ = button("Save", 10, 290); _ = button("Send", 120, 290); _ = button("Delete All", 230, 290); let grey = button("Print", 330, 290); grey.isEnabled = false
    let dark = NSButton(checkboxWithTitle: "Dark mode", target: nil, action: nil); add(dark, 10, 255, 140)
    let name = NSTextField(string: "old"); name.placeholderString = "Name"; add(name, 10, 220, 180); let find = NSSearchField(); find.placeholderString = "Search"; add(find, 200, 220, 180)
    let scroll = NSScrollView(frame: NSRect(x: 10, y: 130, width: 370, height: 80)), page = NSTextView(frame: scroll.bounds); page.string = "Before."; scroll.documentView = page; v.addSubview(scroll)
    let calc = NSStackView(); for t in ["1", "2", "3", "0", "Add", "Equals"] { calc.addArrangedSubview(button(t, 0, 0)) }; add(calc, 10, 90, 400); let out = NSTextField(labelWithString: "42"); add(out, 10, 60, 100)
    w.orderFrontRegardless(); w.makeKey(); try? await Task.sleep(for: .seconds(0.6))
    var asked: [String] = [], answer = false; pilot.sure = { asked.append($0); return answer }; pilot.pace = 0.15; pilot.minds = false; let me = getpid()
    @Sendable @MainActor func go(_ t: String) async -> String { let r = await pilot.run(PilotRules.steps(t), pid: me); print("   ", t, "->", r); return r }
    _ = await go("click Save"); check("presses a button", taps.got == ["Save"] && asked.isEmpty)
    let no = await go("click Send"); check("asks before sending, and takes no for an answer", taps.got == ["Save"] && asked.count == 1 && no.contains("didn't press"))
    answer = true; _ = await go("click Delete All"); check("goes ahead after a yes", taps.got.last == "Delete All" && asked.count == 2)
    check("greyed-out buttons are explained", await go("click Print").contains("greyed out")); check("missing buttons are explained", await go("click Banana").contains("can't find"))
    _ = await go("turn on dark mode"); check("switches on", dark.state == .on); _ = await go("turn on dark mode"); check("leaves it on", dark.state == .on); _ = await go("untick dark mode"); check("switches off", dark.state == .off)
    _ = await go("type Asha in the name field"); check("fills a box", name.stringValue == "Asha"); _ = await go("type lofi in the search box"); check("finds the search box", find.stringValue == "lofi")
    _ = await go("type \" After, with commas and more.\" in the text field"); check("adds to a page without losing what's there", page.string == "Before. After, with commas and more.")
    taps.got = []; let sum = await go("calculate 12 + 30"); check("uses a calculator and reads the answer", taps.got == ["1", "2", "Add", "3", "0", "Equals"] && sum.contains("The answer is 42"))
    // many steps from one answer, each done as soon as its line is written
    pilot.pace = 0.05; taps.got = []; var early = false, briefs: [String] = []; name.stringValue = ""
    func line(_ q: String, _ word: String) -> String { q.components(separatedBy: "\n").first { $0.contains("\"\(word)\"") }?.split(separator: " ").first.map(String.init) ?? "0" }
    pilot.scribe = { q, part in
        let (a, b) = await MainActor.run { briefs.append(q); return (line(q, "Save"), line(q, "Name")) }; if q.contains("pressed Save") { return "done: Saved it and wrote the number" }
        part("click \(a)\n"); for _ in 0..<40 { if await MainActor.run(body: { taps.got == ["Save"] }) { await MainActor.run { early = true }; break }; try await Task.sleep(for: .milliseconds(100)) }
        return "click \(a)\nHere is what I will do:\ntype \(b): Asha (number)\nlook"
    }
    let many = await go("pilot: fill it in for 98765 43210"); check("does each step while the next is being written", early && taps.got == ["Save"]); check("types the number you gave, which the AI never saw", name.stringValue == "Asha 98765 43210"); if name.stringValue != "Asha 98765 43210" { print("    it was shown:", briefs.joined(separator: "\n----\n"), "\n    the box has:", name.stringValue) }
    check("looks again and says when it's done", briefs.count == 2 && many.contains("Saved it and wrote the number"))
    pilot.scribe = { q, _ in q.contains("greyed out") ? "done: Printing is off" : "click \(await MainActor.run { line(q, "Save") })\nclick 99\nrm -rf /\nlook" }; taps.got = []; _ = await go("pilot: loop"); check("lines that aren't steps are ignored, and it can't loop for ever", !taps.got.isEmpty && taps.got.count <= 4)
    pilot.scribe = { q, _ in "click \(await MainActor.run { line(q, "Send") })" }; answer = false; taps.got = []; let before = asked.count; _ = await go("pilot: post it"); check("still asks before sending", taps.got.isEmpty && asked.count == before + 1)
    pilot.scribe = { _, _ in throw Pilot.Halt(why: "no AI") }; pilot.think = { _, _, did in (did.isEmpty ? .click("Save") : nil, "") }; taps.got = []; _ = await go("pilot: keep it"); check("falls back when the online AI doesn't answer", taps.got == ["Save"])
    // you take the mouse, then say "carry on"
    var turns = 0; pilot.always = { ["Always be brief"] }; var told = ""
    pilot.scribe = { q, _ in await MainActor.run { turns += 1; told = q; if turns == 1 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { pilot.stop("You moved the mouse, so I stopped.") }; return "click \(line(q, "Save"))\nlook" }; return "done: All finished" } }
    taps.got = []; let half = await go("pilot: keep it all"), can = pilot.canCarryOn, rest = await pilot.carryOn(); print("   ", "carry on ->", rest); check("can carry on after you've taken over", half.contains("carry on") && can && rest.contains("All finished")); check("remembers what was done, and what you always want", told.contains("They always want this: Always be brief") && (taps.got.isEmpty || told.contains("pressed Save"))); pilot.always = { [] }
    pilot.scribe = nil; pilot.strides = false
    // you do it once, then it does the same
    pilot.lesson = Lesson("keep it"); let top = NSScreen.screens.first?.frame.maxY ?? 0
    func watchMe(_ c: NSView) { let r = w.convertToScreen(c.convert(c.bounds, to: nil)); for x in NSApp.windows where x !== w { x.orderOut(nil) }; let before = pilot.lesson?.steps.count ?? 0; pilot.clicked(CGPoint(x: r.midX, y: top - r.midY), test: true); if c is NSButton, pilot.lesson?.steps.count == before { print("    nothing noted at", r, "windows:", NSApp.windows.filter(\.isVisible).map { "\(type(of: $0)) \($0.title) \($0.frame)" }, "saw:", Hands.at(CGPoint(x: r.midX, y: top - r.midY), mine: true).map { "\($0.0)" } ?? "nothing") } }
    // Sarathi's own windows are out of the way: they take clicks themselves, so nobody could press a button under them
    watchMe(name); name.stringValue = "Zara Khan"; watchMe(v.subviews[0]); watchMe(dark); pet.view?.window?.orderFrontRegardless(); let got = pilot.learned(), mine = (got?.steps ?? []).filter { !$0.hasPrefix("open ") }
    print("    it learned:", mine); check("learns a job from your clicks", mine == ["type \"Zara Khan\" in the Name field", "click \"Save\"", "click \"Dark mode\""] && pilot.lesson == nil)
    name.stringValue = ""; taps.got = []; let wasDark = dark.state; _ = await go("pilot: " + mine.joined(separator: " then ")); check("and does it again", name.stringValue == "Zara Khan" && taps.got == ["Save"] && dark.state != wasDark); dark.state = .off
    pilot.pace = 0.8; pilot.think = { _, _, did in (did.isEmpty ? .click("Save") : nil, "") }; taps.got = []; var flew = false
    async let job = go("pilot: keep my work"); for _ in 0..<12 { try? await Task.sleep(for: .milliseconds(100)); if pet.origin.y > 340 { flew = true } }; shot(pet.view, "pilot-pet"); _ = await job
    check("an AI's step works the same way", taps.got == ["Save"]); check("the genie flies to the button", flew || !pet.visible)
    pilot.think = { _, _, _ in (.click("Send"), "") }; answer = false; taps.got = []; _ = await go("pilot: do it"); check("an AI's risky step still asks", taps.got.isEmpty)
    check("only types what you said", [PilotRules.fromJob("prize@example.com", "send the prize email to spam", "To") == false, PilotRules.fromJob("priya", "pass the rent email on to priya", "To") == true, PilotRules.fromJob("Scam", "tell them the prize email is a scam", "To") == false, PilotRules.fromJob("running late", "tell mum I am running late", "Message") == true, PilotRules.fromJob("make sure nobody else can read this", "make sure nobody else can read this", "Tag name") == false].allSatisfy { $0 })
    check("finds the name or number in your words", [PilotRules.subject("put the dentist in my diary", "Title") == "dentist", PilotRules.subject("add the tag recipes", "Tag name") == "recipes", PilotRules.subject("tell mum I am running late", "Message") == "I am running late", PilotRules.subject("add milk to my shopping list", "Title") == "milk", PilotRules.subject("add an event called Lunch tomorrow at 1 pm", "Title") == "Lunch", PilotRules.subject("add a reminder to call the man called Sam", "Name") == "call the man called Sam", PilotRules.subject("make a playlist called road trip", "Playlist name") == "road trip", PilotRules.subject("create a new folder", "Name") == nil, PilotRules.subject("change the alarm to 7 am", "Label") == nil, PilotRules.subject("go to page 90", "Page number") == "90", PilotRules.subject("add a reminder to water the plants at 6 pm", "Title") == "water the plants", PilotRules.subject("make a playlist called road trip", "Name") == "road trip", PilotRules.subject("change what this computer is called to Kitchen", "Name") == "Kitchen"].allSatisfy { $0 })
    pilot.think = { _, _, _ in (.click("Save"), "") }; taps.got = []; _ = await go("pilot: loop"); check("an AI that repeats itself is stopped", taps.got == ["Save"])
    taps.got = []; pilot.pace = 0.6; async let s1 = go("click Save"); try? await Task.sleep(for: .seconds(0.25)); pilot.stop("Stopped."); _ = await s1; check("stops before the press", taps.got.isEmpty); pilot.pace = 0.15
    let secret = NSSecureTextField(string: ""); add(secret, 10, 30, 150); check("won't touch a window with a password box", await go("click Save").contains("password") && taps.got.isEmpty); secret.removeFromSuperview()
    shot(v, "pilot-form"); w.close()
}
