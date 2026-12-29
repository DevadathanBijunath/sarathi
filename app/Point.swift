import AppKit

/// "Show me where to click": the genie circles the real button in light, and never presses it for you. It can walk you through a job one click at a time, number everything you can press, and leave a note on the screen.
enum Point: Equatable {
    case at(String), how(String, here: Bool), numbers, write(String), clear

    static func wants(_ raw: String) -> Point? {
        let t = Rules.tidy(raw).replacingOccurrences(of: "[?.!]+$", with: "", options: .regularExpression)
        func m(_ p: String) -> String? {
            guard let r = try? NSRegularExpression(pattern: "^(?:please |can you |could you |will you )*(?:" + p + ")$", options: .caseInsensitive), let x = r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }
            for i in 1..<max(2, x.numberOfRanges) where x.numberOfRanges > i { if let g = Range(x.range(at: i), in: t) { return String(t[g]).trimmingCharacters(in: .whitespaces) } }; return ""
        }
        if m("(?:clear|clean|wipe|remove|hide|erase|get rid of)(?: up)?(?: the| my| all| your| those| these)*(?: screen| drawings?| circles?| marks?| numbers?| labels?| notes? on (?:the|my) screen| pointers?)(?: (?:off|from) (?:the|my) screen)?") != nil { return .clear }
        if m("(?:show|put|give me|display)(?: me)?(?: the| some)? (?:numbers|labels)(?: on (?:everything|the buttons|the screen|my screen|it all|all the buttons))?|number (?:everything|the buttons|all the buttons|the screen)|what can i (?:click|press|tap)(?: on)?(?: here| on (?:this|the|my) (?:screen|page|window))?") != nil { return .numbers }
        if let x = m("(?:write|put|show|display)(?: a note(?: saying| that says)?)? (.+?) (?:on|across|over) (?:my|the) screen") ?? m("(?:put|write|leave|show) a note on (?:my|the) screen(?: saying| that says|:)? (.+)"), !x.isEmpty, x.count < 200, x.range(of: "(?i)^(?:it|that|this|a note|the .+|my .+)$", options: .regularExpression) == nil { return .write(x) }
        let mark = "\\s*(?:\\bhere|\\b(?:on|in) (?:this|the|my) (?:screen|app|window|page|program)|\\bin here)\\s*", here = t.range(of: mark, options: [.regularExpression, .caseInsensitive]) != nil
        let bare = t.replacingOccurrences(of: mark, with: " ", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
        func b(_ p: String) -> String? {
            guard let r = try? NSRegularExpression(pattern: "^(?:please |can you |could you |will you )*(?:" + p + ")$", options: .caseInsensitive), let x = r.firstMatch(in: bare, range: NSRange(bare.startIndex..., in: bare)) else { return nil }
            for i in 1..<max(2, x.numberOfRanges) where x.numberOfRanges > i { if let g = Range(x.range(at: i), in: bare) { return String(bare[g]).trimmingCharacters(in: .whitespaces) } }; return nil
        }
        let part = "button|menu|icon|tab|link|setting|settings|option|switch|checkbox|search box|text box|box|field|slider"
        if let x = b("(?:circle|highlight|point (?:to|at|out)|point me to|show me where) (?:the |a )?(.+?)(?: is| are)?"), !["it", "that", "this"].contains(x.lowercased()) {
            if let r = x.range(of: "(?i)^(?:i |to |do i )(?:can |should |need to |have to )?(?:click|press|tap|go)?(?: on)? ?(?:to )?", options: .regularExpression), x.lowercased().hasPrefix("i ") || x.lowercased().hasPrefix("to ") { let g = String(x[r.upperBound...]); if !g.isEmpty { return .how(g, here: true) } }
            return .at(x)
        }
        if let x = b("(?:where(?:'s| is| are)|find me|show me) (?:the )?(.+? (?:\(part)))") { return .at(x) }
        if here, let x = b("where(?:'s| is| are) (?:the )?(.+)") { return .at(x) }
        if let x = b("where (?:do|can|should|would) i (?:click|press|tap|go)(?: on)? (?:to )?(.+)") { return .how(x, here: true) }
        if let x = b("(?:show|teach|walk|guide|talk) me (?:how to |how i can |how do i |through how to |through )(.+)") ?? (here ? b("how (?:do|can|would) i (.+)") : nil) { return .how(x, here: here) }
        return nil
    }
    /// "7", "click 7" or "number seven", while the numbers are up.
    static func number(_ raw: String) -> Int? {
        let t = Rules.tidy(raw).lowercased().replacingOccurrences(of: "^(?:please |click |press |tap |open |choose |pick |on |number |the )*|[.!]+$", with: "", options: .regularExpression)
        if let n = Int(t) { return n }
        let f = NumberFormatter(); f.locale = Locale(identifier: "en"); f.numberStyle = .spellOut; return f.number(from: t.replacingOccurrences(of: " ", with: "-"))?.intValue ?? f.number(from: t)?.intValue
    }
}

/// The light itself. It's drawn over everything and never takes a click.
@MainActor enum Spot {
    static var marks: [Thing] = [], pid: pid_t = 0
    private static var panels: [NSPanel] = [], turn = 0
    static var busy: Bool { !panels.isEmpty }
    private static let violet = NSColor(red: 0.62, green: 0.47, blue: 1, alpha: 1), gold = NSColor(red: 1, green: 0.8, blue: 0.27, alpha: 1)
    /// For the tests: what's drawn, on a plain background.
    static func picture() -> Data? {
        guard let v = panels.last?.contentView, let l = v.layer, let c = CGContext(data: nil, width: Int(v.bounds.width), height: Int(v.bounds.height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.setFillColor(CGColor(gray: 0.9, alpha: 1)); c.fill(v.bounds); l.render(in: c); return c.makeImage().flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
    }
    static func clear() {
        turn += 1; marks = []; let old = panels; panels = []
        for p in old { NSAnimationContext.runAnimationGroup({ $0.duration = 0.2; p.animator().alphaValue = 0 }) { p.orderOut(nil) } }
    }
    private static func later(_ s: Double) { let mine = turn; DispatchQueue.main.asyncAfter(deadline: .now() + s) { MainActor.assumeIsolated { if mine == turn { clear() } } } }
    /// From the way apps give places (down from the top of the main screen) to a place on this screen.
    private static func place(_ f: CGRect, _ s: NSScreen) -> CGRect { let top = NSScreen.screens.first?.frame.maxY ?? 0; return CGRect(x: f.minX - s.frame.minX, y: top - f.maxY - s.frame.minY, width: f.width, height: f.height) }
    private static func screen(_ f: CGRect) -> NSScreen { let top = NSScreen.screens.first?.frame.maxY ?? 0; return NSScreen.screens.first { $0.frame.contains(CGPoint(x: f.midX, y: top - f.midY)) } ?? NSScreen.main ?? NSScreen.screens[0] }
    private static func sheet(_ s: NSScreen) -> (NSPanel, CALayer) { let p = Fx.cover(s); p.level = .screenSaver; p.orderFrontRegardless(); panels.append(p); return (p, p.contentView!.layer!) }   // above open menus too
    private static func chip(_ text: String, size: Double, on root: CALayer, scale: Double, fill: NSColor, ink: NSColor, wide: Double = 420) -> CALayer {
        let font = NSFont.systemFont(ofSize: size, weight: .bold), a = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: ink])
        let r = a.boundingRect(with: CGSize(width: wide, height: 900), options: [.usesLineFragmentOrigin, .usesFontLeading]), pad = size * 0.6, box = CALayer(), t = CATextLayer()
        box.frame = CGRect(x: 0, y: 0, width: ceil(r.width) + pad * 2 + 2, height: ceil(r.height) + pad); box.backgroundColor = fill.cgColor; box.cornerRadius = min(box.frame.height / 2, size * 0.9); box.shadowColor = NSColor.black.cgColor; box.shadowOpacity = 0.35; box.shadowRadius = 6; box.shadowOffset = .zero
        t.string = a; t.isWrapped = true; t.contentsScale = scale; t.alignmentMode = .center; t.frame = CGRect(x: pad, y: pad / 2, width: ceil(r.width) + 2, height: ceil(r.height)); box.addSublayer(t); root.addSublayer(box); return box
    }
    /// Circles one or more places by hand, with a few words beside the first.
    static func ring(_ frames: [CGRect], _ words: String, stay: Double) {
        clear(); guard let first = frames.first else { return }; let s = screen(first), (p, root) = sheet(s), all = CGRect(origin: .zero, size: s.frame.size), k = Double(s.backingScaleFactor), calm = Fx.calm
        let shade = CAShapeLayer(), holes = CGMutablePath(); holes.addRect(all); shade.frame = all; shade.fillRule = .evenOdd; shade.fillColor = NSColor(white: 0, alpha: 0.3).cgColor
        for f in frames.prefix(8) where screen(f) == s {
            let q = place(f, s).insetBy(dx: -10, dy: -8), round = q.width < 260 && q.height < 160, path = CGMutablePath()
            holes.addPath(CGPath(roundedRect: q, cornerWidth: min(14, q.height / 2), cornerHeight: min(14, q.height / 2), transform: nil))
            if round {   // a little uneven, like a circle drawn by hand
                let e = q.insetBy(dx: -q.width * 0.14 - 4, dy: -q.height * 0.2 - 4); let n = 72
                for i in 0...n { let a = 2.3 + Double(i) / Double(n) * 2 * .pi * 1.12, w = 1 + 0.035 * sin(a * 1.5) + 0.03 * Double(i) / Double(n), pt = CGPoint(x: e.midX + cos(a) * e.width / 2 * w, y: e.midY - sin(a) * e.height / 2 * w); if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) } }
            } else { path.addRoundedRect(in: q.insetBy(dx: -3, dy: -3), cornerWidth: min(16, q.height / 2), cornerHeight: min(16, q.height / 2)) }
            for (w, c, blur) in [(10.0, violet.withAlphaComponent(0.55), 16.0), (4.5, gold, 5.0)] {
                let l = CAShapeLayer(); l.path = path; l.fillColor = nil; l.strokeColor = c.cgColor; l.lineWidth = w; l.lineCap = .round; l.lineJoin = .round; l.shadowColor = c.cgColor; l.shadowOpacity = 1; l.shadowRadius = blur; l.shadowOffset = .zero; root.addSublayer(l)
                if !calm { let an = CABasicAnimation(keyPath: "strokeEnd"); an.fromValue = 0; an.toValue = 1; an.duration = 0.45; an.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut); l.add(an, forKey: "draw"); let g = CABasicAnimation(keyPath: "opacity"); g.fromValue = 1; g.toValue = 0.55; g.duration = 0.7; g.autoreverses = true; g.repeatCount = .infinity; g.beginTime = CACurrentMediaTime() + 0.6; l.add(g, forKey: "glow") }
            }
        }
        shade.path = holes; root.insertSublayer(shade, at: 0)
        if !words.isEmpty {
            let c = chip(words, size: 17, on: root, scale: k, fill: violet, ink: .white), q = place(first, s), h = c.frame.height, gap = q.height * 0.25 + 30
            let y = q.minY - gap - h > 10 ? q.minY - gap - h : min(all.maxY - h - 10, q.maxY + gap); c.frame.origin = CGPoint(x: min(max(10, q.midX - c.frame.width / 2), all.maxX - c.frame.width - 10), y: y)
        }
        p.alphaValue = 0; NSAnimationContext.runAnimationGroup { $0.duration = 0.15; p.animator().alphaValue = 1 }; later(stay)
    }
    /// A number on everything that can be pressed.
    static func number(_ things: [Thing], _ p: pid_t) -> Int {
        clear(); var seen: [CGRect] = [], out: [Thing] = []
        for t in things where t.kind != .text && t.enabled && t.visible && t.frame.width > 6 && t.frame.height > 6 && out.count < 150 {
            if seen.contains(where: { abs($0.midX - t.frame.midX) < 8 && abs($0.midY - t.frame.midY) < 8 }) { continue }; seen.append(t.frame); out.append(t)
        }
        guard let f = out.first else { return 0 }; let s = screen(f.frame), (_, root) = sheet(s), all = CGRect(origin: .zero, size: s.frame.size)
        for (i, t) in out.enumerated() where screen(t.frame) == s {
            let c = chip("\(i + 1)", size: 11, on: root, scale: Double(s.backingScaleFactor), fill: gold, ink: .black), q = place(t.frame, s)
            c.frame.origin = CGPoint(x: min(max(2, q.minX - 6), all.maxX - c.frame.width - 2), y: min(max(2, q.maxY - c.frame.height + 5), all.maxY - c.frame.height - 2))
        }
        marks = out; pid = p; later(45); return out.count
    }
    static func note(_ text: String) {
        clear(); let s = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main ?? NSScreen.screens[0], (_, root) = sheet(s), size = s.frame.size
        let c = chip(text, size: text.count < 40 ? 54 : 30, on: root, scale: Double(s.backingScaleFactor), fill: violet.withAlphaComponent(0.94), ink: .white, wide: size.width * 0.7)
        c.frame.origin = CGPoint(x: (size.width - c.frame.width) / 2, y: size.height * 0.7 - c.frame.height / 2); later(600)
        if !Fx.calm { let a = CASpringAnimation(keyPath: "transform.scale"); a.fromValue = 0.3; a.toValue = 1; a.damping = 11; a.duration = 0.8; c.add(a, forKey: "pop") }
    }
}

extension Pilot {
    /// Points things out in the app you're using. Nil when there's nothing like that there and it may be an ordinary question.
    func point(_ w: Point) async -> String? {
        switch w {
        case .clear: Spot.clear(); return "All clear."
        case .write(let t): Spot.note(t); return "It's on your screen. Say “clear the screen” to take it away."
        default: break
        }
        if running { return "I'm already busy with something. Press Esc twice to stop me." }
        guard Pilot.allowed else { if case .how(_, false) = w { return nil }; Pilot.askPermission(); return Pilot.needs }
        guard let p = appInUse, NSRunningApplication(processIdentifier: p)?.isTerminated == false else { if case .how(_, false) = w { return nil }; return "Click on the app you mean first, then ask me again." }
        let h = Hands(p), s = await h.look()
        switch w {
        case .numbers:
            let n = Spot.number(s.things, p); return n == 0 ? "I can't see any buttons in \(s.app)." : "Here are \(n) things you can press in \(s.app). Say a number, like “7”."
        case .at(let name):
            guard let (f, words) = await find(name, s, h) else { return "I can't see “\(name)” in \(s.app)." }
            Spot.ring(f, words, stay: 12); fly(f[0]); DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in MainActor.assumeIsolated { if self?.running == false { self?.fly(nil) } } }
            return f.count > 1 ? "I can see \(f.count) of those, so I circled them." : words.isEmpty ? "There it is." : words + "."
        case .how(let goal, let here): return await teach(goal, here, p)
        default: return nil
        }
    }
    /// Looks among the buttons, then the menus, then the words in a picture of the window.
    private func find(_ name: String, _ s: Screen, _ h: Hands) async -> ([CGRect], String)? {
        switch PilotRules.find(name, s.things.filter { $0.frame.width > 1 && $0.visible }.map { var t = $0; t.enabled = true; return t }) {
        case .one(let i): let l = s.things.filter { $0.frame.width > 1 && $0.visible }; return ([l[i].frame], "")
        case .many(let names): let l = s.things.filter { names.contains($0.name) && $0.frame.width > 1 && $0.visible && $0.kind != .text }; if !l.isEmpty { return (l.map(\.frame), "") }
        default: break
        }
        let m = await h.menus(); if case .one(let i) = PilotRules.find(name, m.map { var t = $0; t.enabled = true; return t }), let via = m[i].menu, let f = Hands.frame(via as! AXUIElement) { return ([f], "It's in the \(m[i].value) menu: \(m[i].name)") }
        if CGPreflightScreenCaptureAccess(), let w = await Task.detached(operation: { Sight.window(h.pid) }).value {
            let hits = await Task.detached(operation: { Sight.find(name, in: w.picture) }).value
            if !hits.isEmpty { return (hits.prefix(6).map { CGRect(x: w.frame.minX + $0.box.minX * w.frame.width, y: w.frame.minY + $0.box.minY * w.frame.height, width: $0.box.width * w.frame.width, height: $0.box.height * w.frame.height) }, "") }
        }
        return nil
    }
    /// One click at a time. You do the clicking; when you've done it, it shows the next one.
    private func teach(_ goal: String, _ here: Bool, _ start: pid_t) async -> String? {
        var did: [String] = [], n = 0; begin(); defer { end(); Spot.clear() }
        func over(_ last: String) -> String? { n == 0 ? (here ? last : nil) : last }
        while n < 8 {
            let p = appInUse ?? start, h = Hands(p); var s = await h.look(); if let b = PilotRules.blocked(s) { return over(b) }
            let menus = await h.menus(); s.things += menus.filter { m in m.enabled && !s.things.contains { $0.name == m.name } }
            var step: Step?
            if did.isEmpty, case .one(let i) = PilotRules.find(goal, s.things) { step = .click(s.things[i].name) }
            else if let e = PilotRules.obvious(goal, PilotRules.ahead(goal, s, did)) { step = e }
            else if here || !did.isEmpty { step = (try? await think(goal, s, did))?.0 }
            if let halted { return over(halted) }
            guard let step else { return over(n == 0 ? "I couldn't see how to do that in \(s.app). Try naming the button, like: where is the Bold button." : "That should be it. Check it's what you wanted.") }
            let name: String, words: String
            switch step {
            case .click(let x): name = x; words = "Click “\(x.prefix(50))”"
            case .turn(let x, let on): name = x; words = "Turn \(on ? "on" : "off") “\(x.prefix(50))”"
            case .type(let t, let f): name = f; words = "Type “\(t.prefix(60))” here"
            case .press(let k): return over("Now press \(k == "enter" ? "Return" : k), and that should be it.")
            default: return over("That should be it. Check it's what you wanted.")
            }
            if did.last?.hasSuffix(name) == true { return over("I'm not sure what comes next, so I stopped there.") }
            guard case .one(let i) = PilotRules.find(name, s.things) else { return over("I can't see “\(name)” in \(s.app).") }
            let t = s.things[i]; n += 1
            if let via = t.menu, let f = Hands.frame(via as! AXUIElement) {   // a menu first, then what's in it
                guard await shown(f, "\(n). Click the \(t.value) menu") else { return over(halted ?? "I'll leave it there. Ask me again if you get stuck.") }
                try? await Task.sleep(for: .milliseconds(350)); n += 1
                guard let r = t.ref, let g = Hands.frame(r as! AXUIElement), g.width > 1 else { return "It's in the \(t.value) menu: \(t.name)." }
                guard await shown(g, "\(n). Click “\(t.name)”") else { return over(halted ?? "It's in the \(t.value) menu: \(t.name).") }
            } else { guard await shown(t.frame, "\(n). \(words)", typing: { if case .type = step { true } else { false } }()) else { return over(halted ?? "I'll leave it there. Ask me again if you get stuck.") } }
            did.append("pressed \(name)"); try? await Task.sleep(for: .milliseconds(700))
            if did.count == 1, PilotRules.plain(goal) == PilotRules.plain(name) || t.menu != nil { return "That's it, you did it." }
        }
        return "That was a lot of steps, so I'll let you take it from here."
    }
    /// Circles it and waits for your click there. False if you didn't.
    private func shown(_ f: CGRect, _ words: String, typing: Bool = false) async -> Bool {
        Spot.ring([f], words, stay: 45); fly(f); status = words; var hit = false; let top = NSScreen.screens.first?.frame.maxY ?? 0
        let look: (NSEvent) -> Void = { _ in let m = NSEvent.mouseLocation; if f.insetBy(dx: -8, dy: -8).contains(CGPoint(x: m.x, y: top - m.y)) { hit = true } }
        let a = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseUp, handler: look), b = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { look($0); return $0 }; defer { [a, b].compactMap { $0 }.forEach(NSEvent.removeMonitor) }
        let end = Date().addingTimeInterval(45)
        while Date() < end, !hit, halted == nil, Spot.busy { try? await Task.sleep(for: .milliseconds(60)); if Task.isCancelled { return false } }
        if hit, typing { try? await Task.sleep(for: .seconds(6)) }; Spot.clear(); return hit
    }
    /// Presses the thing with that number on it.
    func pressMark(_ n: Int) async -> String {
        guard n > 0, n <= Spot.marks.count else { return "There's no number \(n)." }
        guard Pilot.on else { return "I can press it for you in Pilot mode. To turn it on, type: pilot mode on" }
        let t = Spot.marks[n - 1], p = Spot.pid; Spot.clear(); return await pressOne(t, p)
    }
}

/// `SARATHI --point tests/point.txt [folder]` checks which requests are about pointing, what an AI's lines mean and, with a folder, draws on a real window of its own and saves pictures.
@MainActor func pointTest(_ a: [String]) async {
    setvbuf(stdout, nil, _IONBF, 0); var ok = 0, all = 0; func check(_ n: String, _ got: String, _ want: String) { all += 1; if got == want { ok += 1 } else { print("MISS \(n)\n     want \(want)\n     got  \(got)") } }
    let list = [Thing(kind: .button, name: "Save"), Thing(kind: .field, name: "To"), Thing(kind: .field, name: "Message"), Thing(kind: .button, name: "Send")]
    for l in ((try? String(contentsOfFile: a[0], encoding: .utf8)) ?? "").components(separatedBy: "\n") where l.contains(" => ") && !l.hasPrefix("#") {
        let p = l.components(separatedBy: " => "); var got = "none"
        if p[0].hasPrefix("n: ") { got = Point.number(String(p[0].dropFirst(3))).map(String.init) ?? "none" }
        else if p[0].hasPrefix("s: ") { got = PilotRules.standing(String(p[0].dropFirst(3))) ?? "none" } else if p[0].hasPrefix("c: ") { got = PilotRules.more(String(p[0].dropFirst(3))) ? "carries on" : "none" }
        else if p[0].hasPrefix("q: ") { got = "\(Ear.pause(String(p[0].dropFirst(3))))" }
        else if p[0].hasPrefix("p: ") { got = Cloud.looks(String(p[0].dropFirst(3))) ? "a picture" : "none" }
        else if p[0].hasPrefix("m: ") { switch PilotRules.move(String(p[0].dropFirst(3)), list, "tell Priya I'm late") { case .step(let s): got = s.key; case .look: got = "look"; case .done(let x): got = "done|" + x; case nil: break } }
        else { switch Point.wants(p[0]) { case .at(let x): got = "at|" + x; case .how(let x, let h): got = "how\(h ? " here" : "")|" + x; case .numbers: got = "numbers"; case .write(let x): got = "write|" + x; case .clear: got = "clear"; case nil: break }; if got != "none", Rules.parse(p[0]) != nil { print("note: also a rule:", p[0]) } }
        check(p[0], got, p[1])
    }
    print("\(ok)/\(all) right"); guard a.count > 1 else { return }; if Link.locked { print("The screen is locked, so I can't test on real windows."); return }
    let w = NSWindow(contentRect: NSRect(x: 260, y: 320, width: 460, height: 260), styleMask: [.titled], backing: .buffered, defer: false), v = w.contentView!; w.title = "Test"
    for (i, n) in ["Bold", "Insert chart", "Share"].enumerated() { let b = NSButton(title: n, target: nil, action: nil); b.frame = NSRect(x: 30 + i * 140, y: 110, width: 120, height: 32); v.addSubview(b) }
    w.orderFrontRegardless(); try? await Task.sleep(for: .seconds(1)); let s = await Hands(getpid()).look(); print("sees", s.things.map(\.name))
    func shot(_ n: String) async { try? await Task.sleep(for: .seconds(1.2)); guard let r = Spot.picture() else { print("no picture", n); return }; try? r.write(to: URL(fileURLWithPath: a[1] + "/" + n + ".png")) }
    if case .one(let i) = PilotRules.find("insert chart button", s.things) { Spot.ring([s.things[i].frame], "1. Click “Insert chart”", stay: 9); await shot("ring") } else { print("MISS can't find the button") }
    print("numbers", Spot.number(s.things, getpid())); await shot("numbers"); Spot.note("Back in 5 minutes"); await shot("note"); Spot.clear(); try? await Task.sleep(for: .milliseconds(400)); print("cleared", !Spot.busy)
}
