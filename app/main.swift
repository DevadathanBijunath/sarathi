import SwiftUI
import AppKit
import Combine

final class App: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let store = Store()
    let life = Life(prefs: testing ? UserDefaults(suiteName: "local.sarathi.test")! : .standard)
    var brain: Brain!
    var box: CommandBox!
    var item: NSStatusItem!
    let popover = NSPopover()
    var pet: Pet!
    var subs: Set<AnyCancellable> = []
    var iconTimer: Timer?
    var closedAt = Date.distantPast

    func applicationDidFinishLaunching(_ n: Notification) {
        UserDefaults.standard.register(defaults: ["petVisible": true, "phoneAlerts": true, "petWalks": true])
        brain = Brain(store: store, life: life); box = CommandBox(brain)
        if !testing, !box.registerShortcut() { NSLog("SARATHI: the shortcut is taken by another app") }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self; item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.imagePosition = .imageLeading
        popover.behavior = .transient; popover.delegate = self; popover.animates = false  // opens and closes at once
        pet = Pet(store: store, life: life, onClick: { [weak self] v in self?.toggle(from: v, edge: .maxY) }, menu: { [weak self] in self?.menu() ?? NSMenu() })
        pet.panelOpen = { [weak self] in self?.popover.isShown == true || self?.box.isOpen == true }
        store.life = life
        store.onEvent = { [weak self] t, m, a in self?.pet.say(t, m, a) }
        life.say = { [weak self] t, m in self?.pet.say(t, m) }
        life.notify = { [weak self] t, x in self?.store.alertMac(t, x); self?.store.alertPhone(t, x, tag: t) }
        brain.trick = { [weak self] n in self?.doTrick(n) }
        life.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.refreshIcon() }.store(in: &subs)
        Style.shared.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.refreshIcon() }.store(in: &subs)
        life.start()
        store.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.refreshIcon() }.store(in: &subs)
        UserDefaults.standard.publisher(for: \.petVisible).removeDuplicates().receive(on: RunLoop.main).sink { [weak self] on in self?.pet.show(on) }.store(in: &subs)
        store.start(); refreshIcon()
    }

    /// Menu bar: the character (typing while an agent works) and the two main limits.
    func refreshIcon() {
        let busy = store.busyCount > 0
        if busy, iconTimer == nil {
            iconTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.drawIcon() }
        } else if !busy { iconTimer?.invalidate(); iconTimer = nil }
        let shown = store.limits.filter { $0.id != "seven_day_fable" }
        let top = shown.map(\.pct).max() ?? 0
        let color: NSColor = top >= 90 ? .systemRed : top >= 75 ? .systemOrange : .labelColor
        item.button?.attributedTitle = NSAttributedString(string: life.s.phase != .off ? " " + life.clock : shown.isEmpty ? "" : " " + shown.map { "\(Int($0.pct))%" }.joined(separator: " · "),
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium), .foregroundColor: color])
        item.button?.toolTip = "\(store.busyCount) of \(store.sessions.count) Claude sessions working"
        drawIcon()
    }
    private func drawIcon() {
        let mood: Mood = store.sessions.contains(where: \.needsYou) ? .alert : store.busyCount > 0 ? .work : .stand
        let px = Sprite.pixels(mood, t: mood == .stand ? 1 : Date().timeIntervalSinceReferenceDate, color: Style.shared.tint, outfit: Style.shared.outfit.worn, headphones: life.focusing)
        item.button?.image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            for q in px { NSColor(q.c).setFill(); CGRect(x: 1 + q.x, y: 1.5 + q.y, width: q.w, height: q.h).fill() }
            return true
        }
    }

    func doTrick(_ n: String) { if !pet.visible { UserDefaults.standard.set(true, forKey: "petVisible") }; pet.trick(n) }

    @objc func clicked() {
        guard let b = item.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp { menu().popUp(positioning: nil, at: NSPoint(x: 0, y: b.bounds.maxY + 6), in: b) }
        else { toggle(from: b, edge: .minY) }
    }
    func toggle(from v: NSView, edge: NSRectEdge) {
        if popover.isShown { popover.close(); return }
        // The mouse-down of this same click may just have closed it; don't reopen.
        if Date().timeIntervalSince(closedAt) < 0.35 { return }
        store.pollDevices(); store.readLimits()
        let host = NSHostingController(rootView: Panel(store: store, life: life, ask: { [weak self] in self?.popover.close(); self?.box.toggle() },
                                                             trick: { [weak self] n in self?.popover.close(); self?.doTrick(n) }))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        let r = v is PetView ? (v as! PetView).body : v.bounds
        popover.show(relativeTo: r, of: v, preferredEdge: edge)
        NSApp.activate(ignoringOtherApps: true)
    }
    func popoverDidClose(_ n: Notification) { closedAt = Date(); popover.contentViewController = nil }  // stops the animations

    func menu() -> NSMenu {
        let m = NSMenu()
        let on = UserDefaults.standard.bool(forKey: "petVisible")
        m.addItem(withTitle: "Ask Me…  \(CommandBox.shortcut)", action: #selector(askMe), keyEquivalent: "").target = self
        m.addItem(withTitle: life.focusing ? "Stop Focus" : "Focus for 25 Minutes", action: #selector(flipFocus), keyEquivalent: "").target = self
        m.addItem(.separator())
        for t in ["Dance", "Juggle", "Chase"] { let i = m.addItem(withTitle: t == "Chase" ? "Chase My Cursor" : t, action: #selector(trickItem(_:)), keyEquivalent: ""); i.target = self; i.representedObject = t.lowercased() }
        m.addItem(.separator())
        for (t, a) in [(on ? "Hide Helper" : "Show Helper", #selector(flipPet)), ("Quit SARATHI", #selector(quit))] {
            m.addItem(withTitle: t, action: a, keyEquivalent: "").target = self
        }
        return m
    }
    @objc func askMe() { box.toggle() }
    @objc func flipFocus() { if life.focusing { life.stop() } else { life.focus(25) } }
    @objc func trickItem(_ i: NSMenuItem) { doTrick(i.representedObject as? String ?? "dance") }
    @objc func flipPet() { UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: "petVisible"), forKey: "petVisible") }
    @objc func quit() { NSApp.terminate(nil) }
}
extension UserDefaults { @objc dynamic var petVisible: Bool { bool(forKey: "petVisible") } }

/// `SARATHI --snapshot out.png` draws the panel and every pose to a file, for checking the look.
@MainActor func snapshot(_ path: String) {
    let s = Store()
    // Made-up chats and limits, so the pictures never show anyone's real ones.
    s.sessions = [("Science project", "busy", 7), ("Website", "idle", 12), ("Game ideas", "waiting", 1)].enumerated().map { i, x in
        Session(id: x.0, name: x.0, status: x.1, cwd: "/", host: nil, since: Date().addingTimeInterval(Double(-x.2 * 60)), colorIndex: i) }
    s.limits = [Limit(id: "a", name: "5-hour", pct: 24, resets: Date().addingTimeInterval(9000)), Limit(id: "b", name: "Weekly", pct: 41, resets: Date().addingTimeInterval(200000))]
    let moods: [Mood] = [.stand, .walk, .work, .dance, .juggle, .trip, .happy]
    let fits: [Outfit] = [.santa, .party, .wizard, .crown, .cap, .shades, .scarf]
    let poses = Canvas { c, _ in
        for (i, m) in moods.enumerated() {
            let o = CGPoint(x: 10 + Double(i) * 78, y: 26)
            Sprite.draw(&c, Sprite.pixels(m, t: 10.4, color: Sprite.palette[i % 6], outfit: fits[i], headphones: m == .work), at: o, scale: 4)
            Sprite.floaters(&c, m, t: 10.9, at: o, scale: 4)
        }
    }.frame(width: 560, height: 100)
    for (scheme, bg) in [(ColorScheme.light, Color.white), (.dark, Color(white: 0.16))] {
        let v = VStack { Panel(store: s, life: Life(prefs: UserDefaults(suiteName: "local.sarathi.test")!), animate: false); poses }.background(bg).environment(\.colorScheme, scheme)
        let r = ImageRenderer(content: v); r.scale = 2
        if let i = r.nsImage, let t = i.tiffRepresentation, let p = NSBitmapImageRep(data: t)?.representation(using: .png, properties: [:]) {
            try? p.write(to: URL(fileURLWithPath: path.replacingOccurrences(of: ".png", with: scheme == .dark ? "-dark.png" : ".png")))
        }
    }
}

let app = NSApplication.shared
if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), CommandLine.arguments.count > i + 1 {
    MainActor.assumeIsolated { snapshot(CommandLine.arguments[i + 1]) }
    exit(0)
}
/// `SARATHI --selftest folder` runs the real app for a few seconds and saves pictures of its own windows.
extension App {
    func selftest(_ dir: String) {
        func shot(_ v: NSView?, _ name: String) {
            guard let v, let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { print("no view for", name); return }
            v.appearance = NSAppearance(named: .aqua)
            v.cacheDisplay(in: v.bounds, to: r)
            let out = NSImage(size: v.bounds.size); out.lockFocus(); NSColor(white: 0.93, alpha: 1).setFill(); v.bounds.fill(); r.draw(in: v.bounds); out.unlockFocus()
            if let t = out.tiffRepresentation, let p = NSBitmapImageRep(data: t)?.representation(using: .png, properties: [:]) { try? p.write(to: URL(fileURLWithPath: dir + "/" + name + ".png")) }
        }
        func at(_ s: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: f) }
        var bad = 0
        func check(_ name: String, _ ok: Bool) { if !ok { bad += 1 }; print(ok ? "ok  " : "FAIL", name) }
        if CommandLine.arguments.contains("--press") {
            func press() { let v = pet.view as! PetView; v.mouseDown(with: NSEvent.mouseEvent(with: .leftMouseDown, location: CGPoint(x: v.body.midX, y: v.body.midY), modifierFlags: [], timestamp: 0, windowNumber: v.window!.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!) }
            var x = 0.0
            at(11) { self.pet.walkNow() }
            at(12) { x = self.pet.origin.x }
            at(13) { print("walked", Int(abs(self.pet.origin.x - x)), "pt in 1s"); check("walks by itself", abs(self.pet.origin.x - x) > 5); print("mood before press:", self.pet.mood); press(); print("mood after press:", self.pet.mood); x = self.pet.origin.x }
            at(14) { self.pet.walkNow() }
            at(22) { check("stays put after a press", abs(self.pet.origin.x - x) < 1); self.toggle(from: self.pet.view!, edge: .maxY) }
            at(23) { self.pet.endCalm(); self.pet.walkNow(); check("panel is open", self.popover.isShown) }
            at(27) { check("stays put while the panel is open", abs(self.pet.origin.x - x) < 1); self.popover.close(); self.pet.walkNow() }
            at(29) { check("walks again later", abs(self.pet.origin.x - x) > 5); print("failures:", bad); NSApp.terminate(nil) }
            return
        }
        var opened: [String] = []
        brain.openURL = { opened.append($0.absoluteString) }; brain.openApp = { opened.append($0); return $0 != "nonsense" }
        life.clearDone(); life.s.todos.forEach(life.remove); life.s.reminders.forEach(life.cancel); life.stop()
        // commands
        _ = brain.run("focus 40 maths homework"); check("focus 40 task", life.focusing && life.s.length == 40 && life.s.task == "maths homework")
        _ = brain.run("add 10 min"); check("extend", life.s.length == 50)
        _ = brain.run("stop focus"); check("stop", life.s.phase == .off)
        _ = brain.run("Focus"); check("focus default", life.s.length == 25 && life.s.task == "")
        _ = brain.run("focus for 30 minutes on physics"); check("focus long form", life.s.length == 30 && life.s.task == "physics")
        _ = brain.run("focus mode"); check("focus mode", life.focusing && life.s.task == "")
        let before = life.today; life.holdBack("My chat"); life.tick(Date().addingTimeInterval(25 * 60 + 1))
        check("focus ends in a break and is logged", life.s.phase == .rest && life.today == before + 25 && life.missed.isEmpty)
        life.tick(life.s.ends); check("break ends", life.s.phase == .off)
        _ = brain.run("todo buy milk"); _ = brain.run("done milk"); check("to-do", life.s.todos.count == 1 && life.s.todos[0].done)
        _ = brain.run("remind me in 20 min to stretch"); check("reminder", life.s.reminders.first?.text == "stretch" && abs(life.s.reminders[0].at.timeIntervalSinceNow - 1200) < 2)
        life.tick(Date().addingTimeInterval(1201)); check("reminder fires once", life.s.reminders.isEmpty)
        let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        func hm(_ d: Date?) -> String { let c = Calendar.current.dateComponents([.hour, .minute], from: d ?? .distantPast); return "\(c.hour!):\(c.minute!)" }
        check("times", hm(Brain.next(5, 30, "pm", from: noon)) == "17:30" && hm(Brain.next(5, 30, nil, from: noon)) == "17:30" && hm(Brain.next(12, 0, "am", from: noon)) == "0:0" && Brain.next(25, 0, nil) == nil)
        _ = brain.run("open youtube.com"); _ = brain.run("open Notes"); check("open", opened == ["https://youtube.com", "Notes"])
        check("unknown things are refused or asked", brain.run("open nonsense")!.contains("can't find") && brain.run("what is a monad") == nil && brain.run("add 2 and 3") == nil)
        if let s = store.sessions.first(where: { $0.host != nil }) { check("chat link", store.jump(s)?.absoluteString.hasPrefix("claude://code/continue?session=local_") == true) }
        check("general questions may go online, personal ones never do", ["why is the sky blue", "who wrote hamlet", "tell me about lions", "what's the news"].allSatisfy(Web.wants) && !["what should i cook tonight", "how tall is he", "what is my password", "who are you", "write a poem about rain", "do you like me"].contains(where: Web.wants))
        let day = "'''Science'''\n*[[Moon]]\n**The [[NASA|space agency]] lands a ''probe'' on the Moon. [https://example.org/moon (Reuters)]\n'''Sport'''\n*[[Cricket]]\n**India win the match. [https://example.org/a (AP)] [https://example.org/b (BBC)]\n*No source here", news = Web.stories(day, [])
        check("reads the news page", news.count == 2 && news[0].text == "The space agency lands a probe on the Moon." && news[0].title == "Reuters" && news[1].url == "https://example.org/a" && Web.stories(day, Web.newsTopic("latest news about cricket")!).count == 1)
        check("keeps and removes a search key", Web.save("abc-123") && Web.key == "abc-123" && Web.save("") && Web.key == nil)
        let old = Style.shared.outfit; _ = brain.run("wear the wizard hat"); check("outfit", Style.shared.outfit == .wizard); Style.shared.outfit = old
        opened = []; _ = brain.perform(.open("../../bin/sh")); _ = brain.perform(.search("a&b=c #1", "youtube")); check("odd names and searches are safe", opened == ["https://www.youtube.com/results?search_query=a%26b%3Dc%20%231"])
        for i in 0..<16 where i % 2 == 0 { at(Double(i) + 0.4) { print("t=\(i) pet x=\(Int(self.pet.origin.x)) \(self.pet.mood)") } }
        at(2) { self.pet.trick("dance") }; at(3) { shot(self.pet.view, "dance") }
        at(4) { self.pet.trick("juggle") }; at(5) { shot(self.pet.view, "juggle") }
        at(6) { self.pet.trick("chase") }
        at(9) { self.life.focus(25, "Chemistry") }; at(10) { shot(self.pet.view, "focus") }
        let tab = UserDefaults.standard.string(forKey: "tab")
        for (i, n) in ["Home", "Focus", "Devices", "Style"].enumerated() {
            at(10.5 + Double(i) * 1.6) { UserDefaults.standard.set(n, forKey: "tab"); if !self.popover.isShown { self.clicked() } }
            at(11.9 + Double(i) * 1.6) { shot(self.popover.contentViewController?.view, n); print(n, self.popover.contentSize) }
        }
        at(17.4) { self.popover.close(); check("panel closes", !self.popover.isShown); UserDefaults.standard.set(tab, forKey: "tab"); self.box.toggle()
            self.brain.lines = []; self.brain.submit("I have a biology test tomorrow, put revising on my list and start a 45 minute timer for it") }
        at(20) { self.brain.submit("why is the sky blue") }
        at(48) { shot(self.box.view, "box"); print("SARATHI:", self.brain.lines.map(\.text), "| timer", self.life.s.length, self.life.s.task, "| todos", self.life.s.todos.map(\.text)); self.life.stop(); print("failures:", bad); NSApp.terminate(nil) }
    }
}
testing = CommandLine.arguments.contains("--selftest")
if let i = CommandLine.arguments.firstIndex(of: "--eval"), CommandLine.arguments.count > i + 1 {
    let f = CommandLine.arguments[i + 1]
    Task { await evaluate(f); exit(0) }
    dispatchMain()
}
if let i = CommandLine.arguments.firstIndex(of: "--web") {
    let a = Array(CommandLine.arguments.dropFirst(i + 1))
    Task { await webTest(a); exit(0) }
    dispatchMain()
}
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
if let i = CommandLine.arguments.firstIndex(of: "--selftest"), CommandLine.arguments.count > i + 1 {
    setvbuf(stdout, nil, _IOLBF, 0)
    let dir = CommandLine.arguments[i + 1]
    DispatchQueue.main.async { delegate.selftest(dir) }
}
app.run()
