import SwiftUI
import AppKit
import Combine

final class App: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let store = Store()
    let life = Life(prefs: testing ? UserDefaults(suiteName: "local.sarathi.test")! : .standard)
    var brain: Brain!
    var pilot: Pilot!
    var box: CommandBox!
    var item: NSStatusItem!
    let popover = NSPopover()
    var pet: Pet!
    var subs: Set<AnyCancellable> = []
    var iconTimer: Timer?
    var closedAt = Date.distantPast

    /// Never seen, as this app has no menu bar of its own, but without it Command-V and its friends do nothing in any text box.
    static func keys() -> NSMenu {
        let top = NSMenu(), edit = NSMenu(title: "Edit"), i = NSMenuItem(); i.submenu = edit; top.addItem(i)
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z"); edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        for (t, a, k) in [("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")] { edit.addItem(withTitle: t, action: a, keyEquivalent: k) }
        return top
    }
    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.mainMenu = App.keys()
        UserDefaults.standard.register(defaults: ["petVisible": true, "phoneAlerts": true, "petWalks": true])
        brain = Brain(store: store, life: life); if !testing { brain.lines = Past.shown().flatMap { $0.a.isEmpty ? [Brain.Line(me: true, text: $0.q)] : [Brain.Line(me: true, text: $0.q), Brain.Line(me: false, text: $0.a)] } }; box = CommandBox(brain)
        if !testing, !box.registerShortcut() { NSLog("SARATHI: the shortcut is taken by another app") }
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self; item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.imagePosition = .imageLeading
        popover.behavior = .transient; popover.delegate = self; popover.animates = false  // opens and closes at once
        pet = Pet(store: store, life: life, onClick: { [weak self] v in self?.toggle(from: v, edge: .maxY) }, menu: { [weak self] in self?.menu() ?? NSMenu() })
        pet.panelOpen = { [weak self] in self?.popover.isShown == true || self?.box.isOpen == true }
        pilot = Pilot(); brain.pilot = pilot; pilot.always = { [weak self] in (self?.life.s.memories ?? []).filter { PilotRules.standing($0) != nil } }; brain.say = { [weak self] t in self?.pet.say(t, .happy) }
        pilot.openApp = { [weak self] n in self?.brain.perform(.open(n)) ?? "" }
        pilot.search = { [weak self] q, s in self?.brain.perform(.search(q, s)) ?? "" }
        pilot.fly = { [weak self] r in self?.pet.fly(over: r) }
        pilot.$status.removeDuplicates().sink { [weak self] t in if !t.isEmpty { self?.pet.tell(t) } }.store(in: &subs)
        store.life = life
        Ear.shared.woke = { [weak self] in guard let self else { return }; NSSound(named: "Pop")?.play(); self.box.pop(); MainActor.assumeIsolated { self.pet.burst() } }; MainActor.assumeIsolated { Light.fly = { [weak self] r in self?.pet.fly(over: r) }; Light.cheer = { [weak self] in self?.pet.burst() } }
        Control.aside = { [weak self] in self?.box.aside() }; Control.say = { [weak self] t in self?.brain.tell(t) }
        Ear.shared.refused = { [weak self] in self?.box.dismiss() }
        Ear.shared.words = { [weak self] t in self?.brain.hearing = t; MainActor.assumeIsolated { Fx.glow(t != nil) } }; brain.flies = { [weak self] out in MainActor.assumeIsolated { if out { self?.pet.leave() } else { self?.pet.arrive() } } }; Voice.finished = { Ear.shared.carryOn() }
        Ear.shared.heard = { [weak self] t in self?.box.pop(); self?.brain.submit(t, spoken: true) }; Ear.shared.problem = { [weak self] t in self?.pet.say(t, .alert) }
        if Ear.on, !testing { Ear.shared.set(true) }
        Link.shared.handle = { [weak self] t, sure in await self?.brain.fromDevice(t, sure) ?? ("", false) }; Link.shared.say = { [weak self] t in self?.brain.tell(t) }
        Link.shared.arrived = { [weak self] f, d, show in self?.brain.tell(show ? "Here's \(d.name)'s screen." : "\(f.lastPathComponent) arrived from \(d.name). It's in Downloads, Sarathi."); if show { NSWorkspace.shared.open(f) } else { NSWorkspace.shared.activateFileViewerSelecting([f]) } }
        if !testing { Link.shared.load(); Link.shared.start() }
        Remote.shared.ask = { [weak self] t in await self?.brain.fromPhone(t) ?? "" }; if !testing { Remote.shared.start() }
        store.onEvent = { [weak self] t, m, a in self?.pet.say(t, m, a) }
        life.say = { [weak self] t, m in self?.pet.say(t, m) }
        life.notify = { [weak self] t, x in self?.store.alertMac(t, x); self?.store.alertPhone(t, x, tag: t) }
        brain.trick = { [weak self] n in self?.doTrick(n) }
        life.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.refreshIcon() }.store(in: &subs)
        Style.shared.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.refreshIcon() }.store(in: &subs)
        life.run = { [weak self] j in guard let self, !self.brain.thinking, !self.pilot.running, !Voice.talking else { return false }; self.box.pop(); self.brain.submit(j); return true }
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
                                                             trick: { [weak self] n in self?.popover.close(); self?.doTrick(n) }, close: { [weak self] in self?.popover.close() }))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        let r = v is PetView ? (v as! PetView).body : v.bounds
        popover.show(relativeTo: r, of: v, preferredEdge: edge)
        NSApp.activate(ignoringOtherApps: true); popover.contentViewController?.view.window?.makeKey()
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
    /// Quitting while a sentence is still being made would crash the voice engine as it's taken apart, so leave at once. Everything is already saved.
    func applicationWillTerminate(_ n: Notification) { Voice.stop(); Big.shared.stop(); UserDefaults.standard.synchronize(); fflush(stdout); _exit(0) }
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
        if CommandLine.arguments.contains("--form"), MainActor.assumeIsolated({ Link.locked }) { print("The screen is locked, so there's nothing to press. Unlock it and try again."); exit(1) }
        if CommandLine.arguments.contains("--form") {
            Task { @MainActor in try? await Task.sleep(for: .seconds(1.5)); await pilotForm(self.pilot, self.pet, check, { shot($0, $1) }); print("failures:", bad); NSApp.terminate(nil) }
            return
        }
        // The settings page: it fits, scrolls, takes a paste and closes. The clipboard isn't touched.
        if CommandLine.arguments.contains("--page") {
            let tab = UserDefaults.standard.string(forKey: "tab"); Cloud.test = [.init(id: "t", name: "Test", url: "http://127.0.0.1:9", page: "", model: "m")]; UserDefaults.standard.set("Setup", forKey: "tab")
            func all<T: NSView>(_ v: NSView?, _ t: T.Type) -> [T] { guard let v else { return [] }; return (v as? T).map { [$0] } ?? [] + v.subviews.flatMap { all($0, t) } }
            at(5) { self.toggle(from: self.pet.view!, edge: .maxY); print("opened", self.popover.isShown, "helper on screen", self.pet.view?.window?.isVisible ?? false, "active", NSApp.isActive) }
            at(7) {
                let v = self.popover.contentViewController?.view, w = v?.window, s = all(v, NSScrollView.self).first; shot(v, "setup-top")
                check("the page is open", self.popover.isShown); check("fits on the screen", w.map { $0.screen!.visibleFrame.insetBy(dx: 0, dy: -2).contains($0.frame) } ?? false); print("window", w?.frame ?? .zero, "screen", w?.screen?.visibleFrame ?? .zero)
                check("scrolls", s.map { $0.documentView!.frame.height > $0.contentView.bounds.height + 20 } ?? false)
                let f = all(v, NSTextField.self).filter { $0.isEditable }; check("has the key boxes", f.count >= 1); if let b = f.first { w?.makeFirstResponder(b) }
                let p = NSApp.mainMenu?.items.first?.submenu?.items.first { $0.keyEquivalent == "v" }; check("has Command-V", p != nil)
                if NSApp.isActive { check("takes the keyboard", w?.isKeyWindow == true); check("Command-V reaches the box", p.map { NSApp.target(forAction: $0.action!) is NSText } ?? false) } else { print("skipped the keyboard checks: you're using another app") }
                if let s { s.contentView.scroll(to: CGPoint(x: 0, y: s.documentView!.frame.height - s.contentView.bounds.height)); s.reflectScrolledClipView(s.contentView) }
            }
            at(8) { shot(self.popover.contentViewController?.view, "setup-end"); let w = self.popover.contentViewController?.view.window
                let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: w?.windowNumber ?? 0, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!; w?.sendEvent(e) }
            at(9) { check("Esc closes it", !self.popover.isShown); UserDefaults.standard.set(tab, forKey: "tab"); print("failures:", bad); NSApp.terminate(nil) }
            return
        }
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
        brain.openURL = { opened.append($0.absoluteString) }; brain.openApp = { opened.append($0); return true }
        brain.openIn = { opened.append("\($1): \($0.absoluteString)"); return true }; brain.findApp = { Places.app($0, loose: $1, ["notes": "Notes", "google chrome": "Google Chrome", "visual studio code": "VS Code", "obsidian": "Obsidian", "obsidianbar": "ObsidianBar", "imovie": "iMovie"]) }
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
        check("unknown things are refused or asked", brain.run("open nonsense")!.contains("didn't open anything") && opened.last != "https://www.google.com/search?q=nonsense" && brain.run("what is a monad") == nil && brain.run("add 2 and 3") == nil)
        // memory, routines and the rest
        _ = brain.run("remember that I parked on level 3"); _ = brain.run("remember my locker number is 214"); _ = brain.run("remember that I parked on level 3"); let mem = life.s.memories ?? []
        check("remembers what you say, once", mem.count == 2); check("answers from memory", Extras.recall("where did I park?", mem) == "I parked on level 3" && Extras.recall("what's my locker number", mem) == "my locker number is 214" && Extras.recall("what's my shoe size", mem) == nil && Extras.recall("what is a number", mem) == nil)
        check("won't keep secrets", brain.run("remember that my password is tiger5")!.contains("don't keep") && brain.run("remember my card is 4111 1111 1111 1111")!.contains("don't keep") && life.s.memories?.count == 2)
        _ = brain.run("forget about the locker"); check("forgets when asked", life.s.memories == ["I parked on level 3"]); _ = brain.run("forget everything"); check("forgets everything", life.s.memories?.isEmpty == true)
        _ = brain.run("when I say movie time, volume 40, mute and open netflix"); check("learns a routine", life.s.routines?["movie time"] == "volume 40, mute and open netflix"); check("splits a routine into steps", Rules.parts(life.s.routines?["movie time"] ?? "").count == 3)
        check("a routine can't hide a command", brain.run("when I say help, open netflix")!.contains("already") && life.s.routines?["help"] == nil); _ = brain.run("forget the movie time routine"); check("drops a routine", life.s.routines?.isEmpty == true)
        _ = brain.run("I live in Kochi"); check("knows your city", life.s.city == "Kochi")
        let places: [[String: Any]] = [["name": "Kochi", "country_code": "JP", "country": "Japan", "population": 332059.0], ["name": "Kochi", "country_code": "IN", "country": "India", "population": 604696.0]]
        check("picks the right place", Extras.pick(places, "", "JP")?["country"] as? String == "Japan" && Extras.pick(places, "", "US")?["country"] as? String == "India" && Extras.pick(places, "japan", "IN")?["country"] as? String == "Japan")
        check("a famous city beats a village at home", Extras.pick([["country_code": "US", "country": "United States", "population": 10060.0], ["country_code": "GB", "country": "United Kingdom", "population": 8961989.0]], "", "US")?["country"] as? String == "United Kingdom")
        check("reads a forecast", Extras.forecast("Kochi", (try? JSONSerialization.jsonObject(with: Data(#"{"current":{"temperature_2m":29.0,"weather_code":0},"daily":{"temperature_2m_max":[33.0,33.2],"temperature_2m_min":[25.8,25.4],"precipitation_probability_max":[53,0],"weather_code":[51,3]}}"#.utf8))) as? [String: Any] ?? [:]) == "Kochi: 29° and clear now. Today 26–33°, drizzle, 53% chance of rain. Tomorrow 25–33°, cloudy, 0% chance of rain.")
        check("Telegram can't press or open things", ["what's on my list", "remind me at 6pm to call sam", "what's on my calendar tomorrow", "weather in kochi"].allSatisfy { Rules.parse($0).map(Remote.allowed) == true } && ["open safari", "lock the screen", "restart my mac", "take a screenshot", "what am i holding", "look at this with the camera", "check my email", "what's on my clipboard", "what's on my screen", "close chrome", "forget everything", "show my phone", "email sam that i'm late"].allSatisfy { Rules.parse($0).map(Remote.allowed) != true })
        let kept = Past.turns; Past.turns = []; Past.add("who wrote Romeo and Juliet?", "William Shakespeare wrote Romeo and Juliet.")
        check("shows maths in plain signs", AppleAI.plain("It is $2\\text{H}_2 + \\text{O}_2 \\rightarrow 2\\text{H}_2\\text{O}$.") == "It is 2H₂ + O₂ → 2H₂O." && AppleAI.plain("$7 \\times 13 = 91$") == "7 × 13 = 91" && AppleAI.plain("It costs $5, not $6.") == "It costs $5, not $6.")
        check("doesn't repeat itself", AppleAI.plain("**Names:**\n* Onyx\n* Coal\n* Coal\n* Coal") == "Names:\n* Onyx\n* Coal" && AppleAI.plain("56") == "56")
        check("knows who he is", Past.swap("where was he born?", Past.turns[0]) == "where was William Shakespeare born?" && Past.swap("what's his best play?", Past.turns[0]) == "what's William Shakespeare's best play?")
        check("knows what about means", Past.swap("what about Japan?", Past.Turn(at: Date(), q: "what is the capital of France?", a: "Paris.")) == "what is the capital of Japan?" && Past.swap("and gold", Past.Turn(at: Date(), q: "what's the symbol for iron", a: "Fe.")) == "what's the symbol for gold?" && Past.swap("what about that", Past.turns[0]) == nil)
        check("looks back at chats", Past.reply("what did we talk about today?")?.contains("Romeo") == true && Past.reply("what did I ask you about volcanoes")?.contains("can't find") == true && Past.reply("what did we talk about yesterday") == "We didn't talk yesterday." && Past.reply("what did Shakespeare say about love") == nil && Past.reply("what's the time") == nil)
        Past.add("my bank password is hunter2", "ok"); check("doesn't keep secrets", Past.turns.count == 1); _ = Past.reply("forget our chats"); check("forgets chats when asked", Past.turns.isEmpty); Past.turns = kept
        check("hears its name", Ear.command("hey Sarathi open notes") == "open notes" && Ear.command("so then hey sarah tea what time is it") == "what time is it" && Ear.command("Hey, Sarathi") == "" && Ear.command("Sarah said hey to me") == nil && Ear.command("hey Sarah how are you") == nil && Ear.command("Sarathi, open notes") == "open notes" && Ear.command("Seraphi, what time is it?") == "what time is it?" && Ear.command("I met Sarathi yesterday") == nil && Ear.command("Sarathi is my cousin") == nil && Ear.command("Sarah, how are you?") == nil)
        check("drops the name however it's spelled", Ear.after("Hey Sarathi, open notes.") == "open notes." && Ear.after("Hey, Zara T, what time is it?") == "what time is it?" && Ear.after("Hey Saudi, open notes.") == "open notes" && Ear.after("Hayserathy, open notes") == "open notes" && Ear.after("Hey Sapy open notes") == "open notes" && Ear.after("Hey, show my list") == "show my list" && Ear.after("Hey Sarathi.") == "" && Ear.after("Sarathi play some music") == "play some music")
        check("tells its name from Sarah", Ear.meant("Hey Sarah, how are you") == false && Ear.meant("Hey Siri set a timer") == false && Ear.meant("Hey Sarathi open") == true && Ear.meant("Hey Saradi, open") == true && Ear.meant("Hey sarah tea what time") == true && Ear.meant("I sat at the table") == false && Ear.meant("Hey") == nil && Ear.meant("on Saturday we") == false)
        check("never repeats the last request", Ear.Line.rest("Hey Sarathi, open notes.", after: "Hey Sarathi, open notes") == "" && Ear.Line.rest("Open notes. What time is it?", after: "open Notes") == "What time is it" && Ear.Line.rest("Open boats", after: "open notes") == "")
        check("knows when you've finished", Ear.pause("remind me to") > 2 && Ear.pause("open notes") < 1 && Ear.pause("") > 5 && Ear.enough("Never mind.") && Ear.enough("stop") && !Ear.enough("stop the timer"))
        check("says things the way they sound", Voice.clean("It's 28°C, up 5–10 km. See https://x.co • ok") == "It's 28 degrees, up 5 to 10 kilometres. See ok" && Voice.pieces("Dr. Smith's here. He has 3.5 GB free, and a very long list of other things to say today.") == ["Dr. Smith's here.", "He has 3.5 gigabytes free, and a very long list of other things to say today."])
        let pic = NSImage(size: NSSize(width: 700, height: 120)); pic.lockFocus(); NSColor.white.setFill(); NSRect(x: 0, y: 0, width: 700, height: 120).fill(); ("The meeting moved to Friday" as NSString).draw(at: NSPoint(x: 20, y: 40), withAttributes: [.font: NSFont.systemFont(ofSize: 40), .foregroundColor: NSColor.black]); pic.unlockFocus()
        let pf = URL(fileURLWithPath: dir + "/words.png"); try? NSBitmapImageRep(data: pic.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: pf); check("reads words in a picture", Extras.words(in: pf).contains("meeting moved to Friday"))
        let st = Extras.status(); check("checks this Mac", st.contains("Memory") && st.contains("GB")); print("    ", st.replacingOccurrences(of: "\n", with: " "))
        check("adds up app time", Extras.showTime(["Safari": 3700, "Notes": 600, "X": 5]) == "Today: 1 h 11 min in all.\n• Safari: 1 h 1 min\n• Notes: 10 min")
        opened = []; for t in ["open vs code", "open chrome", "open code", "open obsidian", "open google", "open github in chrome", "open bbc.co.uk/news", "search for red shoes in safari", "directions to Kochi airport", "search for a & b on google maps", "play lofi on spotify"] { _ = brain.run(t) }
        check("opens apps, sites and searches", opened == ["VS Code", "Google Chrome", "VS Code", "Obsidian", "https://google.com", "Google Chrome: https://github.com", "https://bbc.co.uk/news", "Safari: https://www.google.com/search?q=red%20shoes", "https://www.google.com/maps/dir/?api=1&destination=Kochi%20airport", "https://www.google.com/maps/search/?api=1&query=a%20%26%20b", "https://open.spotify.com/search/lofi"]); if bad > 0 { print(opened) }
        check("knows a site's own tab", Places.isTab("(3) lofi - YouTube", "youtube") && Places.isTab("GitHub", "github") && !Places.isTab("Why I left YouTube today", "youtube") && !Places.isTab("My essay - Google", "google"))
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
        for (i, n) in ["Home", "Focus", "Devices", "Style", "Setup"].enumerated() {
            at(10.5 + Double(i) * 1.3) { UserDefaults.standard.set(n, forKey: "tab"); if !self.popover.isShown { self.clicked() } }
            at(11.6 + Double(i) * 1.3) { shot(self.popover.contentViewController?.view, n); print(n, self.popover.contentSize) }
        }
        at(17.4) { self.popover.close(); check("panel closes", !self.popover.isShown); UserDefaults.standard.set(tab, forKey: "tab"); self.box.toggle()
            self.brain.lines = []; self.brain.submit("I have a biology test tomorrow, put revising on my list and start a 45 minute timer for it") }
        at(20) { self.brain.submit("why is the sky blue") }
        at(48) { shot(self.box.view, "box"); print("SARATHI:", self.brain.lines.map(\.text), "| timer", self.life.s.length, self.life.s.task, "| todos", self.life.s.todos.map(\.text)); self.life.stop(); print("failures:", bad); NSApp.terminate(nil) }
    }
}
testing = CommandLine.arguments.contains("--selftest")
// `SARATHI --more weather Kochi` does one of the slower jobs for real and prints the answer.
if let i = CommandLine.arguments.firstIndex(of: "--more"), CommandLine.arguments.count > i + 1 {
    testing = true; let a = CommandLine.arguments, b = Brain(store: Store(), life: Life(prefs: UserDefaults(suiteName: "local.sarathi.test")!)); b.life.live(in: "Kochi")
    Task { @MainActor in if a[i + 1] == "about" { print((try? await AppleAI.about(a.dropFirst(i + 2).joined(separator: " "), "summarize this")) ?? "nothing"); exit(0) }; print(await b.more(a[i + 1], a.dropFirst(i + 2).joined(separator: " "))); exit(0) }
    RunLoop.main.run()
}
// --look file: what the camera skill would say about a picture you already have
if let i = CommandLine.arguments.firstIndex(of: "--look"), CommandLine.arguments.count > i + 1 {
    for f in CommandLine.arguments[(i + 1)...] { if let g = (try? Data(contentsOf: URL(fileURLWithPath: f))).flatMap({ NSBitmapImageRep(data: $0)?.cgImage }) { print((f as NSString).lastPathComponent, "->", Look.tell(Look.see(g), reading: false).replacingOccurrences(of: "\n", with: " / ")) } }; exit(0)
}
// --sight folder: finds each label in made-up windows, and checks the words around them don't fool it
if let i = CommandLine.arguments.firstIndex(of: "--sight"), CommandLine.arguments.count > i + 1 {
    let d = URL(fileURLWithPath: CommandLine.arguments[i + 1]); var ok = 0, all = 0; let t0 = Date()
    func pic(_ n: String) -> CGImage? { (try? Data(contentsOf: d.appendingPathComponent(n + ".png"))).flatMap { NSBitmapImageRep(data: $0)?.cgImage } }
    func say(_ good: Bool, _ s: String) { all += 1; if good { ok += 1 } else { print("MISS", s) } }
    for l in ((try? String(contentsOf: d.appendingPathComponent("words.txt"), encoding: .utf8)) ?? "").split(separator: "\n") {
        let p = l.components(separatedBy: "|"), b = p[2].split(separator: ",").compactMap { Double($0) }; guard let g = pic(p[0]) else { say(false, "no picture \(p[0])"); continue }
        let h = Sight.find(p[1], in: g); let c = h.first.map { CGPoint(x: $0.box.midX * Double(g.width), y: $0.box.midY * Double(g.height)) }
        say(h.count == 1 && c!.x > b[0] && c!.x < b[2] && c!.y > b[1] && c!.y < b[3], "\(p[0]) \(p[1]) found \(h.count) \(c.map { "\($0)" } ?? "")")
    }
    for (n, w) in [("game", "Delete"), ("editor", "Remember"), ("shop", "Buy now"), ("game", "adventure")] { say(pic(n).map { Sight.find(w, in: $0).isEmpty } ?? false, "should not find \(w) in \(n)") }
    say(pic("login").map(Sight.secret) ?? false, "password window"); say(pic("shop").map { !Sight.secret($0) } ?? false, "ordinary window")
    say(Sight.nearly("passworc") && !Sight.nearly("passport") && !Sight.nearly("keyboard"), "misread passwords")
    print("\(ok)/\(all) right, \(Int(Date().timeIntervalSince(t0) * 1000 / Double(max(1, all)))) ms each"); exit(ok == all ? 0 : 1)
}
// --link folder port (new | join CODE | -) [commands...]: a device for the tests. It repeats what it's asked instead of doing it.
if let i = CommandLine.arguments.firstIndex(of: "--where"), CommandLine.arguments.count > i + 1 {   // --where tests/devices.txt: which device each sentence means
    let ds = [("m", "MacBook", "mac"), ("d", "Dell", "windows"), ("p", "M31", "android")].map { Member(id: $0.0, name: $0.1, kind: $0.2, pub: "", addr: "", port: 0, added: 1) }; var ok = 0, all = 0
    for l in (try? String(contentsOfFile: CommandLine.arguments[i + 1], encoding: .utf8))?.components(separatedBy: "\n") ?? [] {
        let p = l.components(separatedBy: " => "); guard p.count > 1 else { continue }; all += 1; let got: String
        Where.last = ""; var j: Where.Job?; for s in p[0].components(separatedBy: " >> ") { j = Where.said(s, ds, me: "m") }; switch j {
        case nil: got = "none"
        case .here(let s): got = "here " + s
        case .say(let d, let s): got = "say \(d) \(s)"
        case .all(let s): got = "all " + s
        case .shot(let d): got = "shot " + d
        case .ring(let d): got = "ring " + d
        case .send(let w, let a, let b): got = "send \(a ?? "-") \(b) \(w)"
        case .list: got = "list"
        }
        if got.lowercased() == p[1] { ok += 1 } else { print("MISS", p[0], "\n  want", p[1], "\n  got ", got) }
    }
    print("\(ok)/\(all) right"); exit(ok == all ? 0 : 1)
}
if let i = CommandLine.arguments.firstIndex(of: "--link"), CommandLine.arguments.count > i + 3 {
    testing = true; setvbuf(stdout, nil, _IONBF, 0)
    Task { @MainActor in
        let a = Array(CommandLine.arguments[(i + 1)...]), l = Link.shared, dir = URL(fileURLWithPath: a[0]); l.folder = dir; Link.testFolder = dir; l.at = Int(a[1].split(separator: ":").last!)!; l.address = a[1].contains(":") ? String(a[1].split(separator: ":")[0]) : "127.0.0.1"; let life = Life(prefs: UserDefaults(suiteName: "local.sarathi.test")!), b = Brain(store: Store(), life: life)
        l.say = { print("SAID", $0) }; l.arrived = { f, d, show in print("FILE", f.lastPathComponent, (try? Data(contentsOf: f))?.count ?? -1, "from", d.name, show) }; l.handle = { t, sure in t.contains("restart") && !sure ? ("Restart \(l.mine?.name ?? "")?", true) : ("\(l.mine?.name ?? "") did: \(t)", false) }
        l.load(); if a[2] == "new" { l.create("Test", called: "MacBook") } else if a[2] == "join" { let c = a[3].components(separatedBy: ":"); if c.count > 1 { l.joinPort = Int(c[1])! }; print("JOIN", await l.join(c[0], called: "Mac mini") ?? "ok") } else { l.start() }
        while let s = await Task.detached(operation: { readLine() }).value {
            if s == "invite" { l.invite(); print("CODE", l.code) } else if s == "leave" { l.leave(); print("LEFT") } else if s.hasPrefix("remove ") { l.others.filter { $0.name == s.dropFirst(7) }.forEach { l.remove($0) } } else if s.hasPrefix("give ") { let p = s.split(separator: " "); print(await l.give(URL(fileURLWithPath: String(p[1])), l.others.first { $0.name.hasPrefix(p[2]) }!)) }
            else if s.hasPrefix("wait ") { try? await Task.sleep(for: .seconds(Double(s.dropFirst(5)) ?? 1)) }
            else if let j = Where.parse(s, l.devices.filter(\.here), me: l.me) { print(s, "->", await b.far(j)) } else { print(s, "-> not for another device") }
        }; exit(0)
    }
    RunLoop.main.run()
}
if let i = CommandLine.arguments.firstIndex(of: "--do") {   // really does these, one after the other
    setvbuf(stdout, nil, _IONBF, 0); print("may press keys: \(Pilot.allowed), may see the screen: \(CGPreflightScreenCaptureAccess())"); Control.say = { print("said:", $0) }
    for (n, q) in CommandLine.arguments[(i + 1)...].enumerated() { DispatchQueue.main.asyncAfter(deadline: .now() + Double(n) * 4) { if case .mac(let s, let x, let k)? = Rules.parse(q) { print(q, "->", Control.perform(s, x, k) { NSWorkspace.shared.open($0) } ?? "not mine") } else { print(q, "-> not a control") } } }
    DispatchQueue.main.asyncAfter(deadline: .now() + Double(CommandLine.arguments.count - i) * 4 + 3) { exit(0) }
    NSApplication.shared.run()
}
if let i = CommandLine.arguments.firstIndex(of: "--light") {   // draws these on the screen, one after the other
    setvbuf(stdout, nil, _IONBF, 0); Task { @MainActor in for x in CommandLine.arguments[(i + 1)...] { print(x, "->", await Light.draw(x) { print($0) }); try? await Task.sleep(for: .seconds(6)) }; exit(0) }
    NSApplication.shared.setActivationPolicy(.accessory); NSApplication.shared.run()
}
if CommandLine.arguments.contains("--fx") {   // shows the light for a few seconds
    let t0 = Date(); MainActor.assumeIsolated { Fx.glow(true) }; Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in let t = Date().timeIntervalSince(t0); Fx.loud = abs(sin(t * 2.5)); MainActor.assumeIsolated { if t > 5 { Fx.glow(false) } }; if t > 6 { exit(0) } }
    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { let f = NSScreen.main!.frame; Fx.sparks(CGPoint(x: f.midX, y: 80), CGPoint(x: f.maxX - 20, y: f.maxY - 20)) }
    NSApplication.shared.setActivationPolicy(.accessory); NSApplication.shared.run()
}
if let i = CommandLine.arguments.firstIndex(of: "--knack"), CommandLine.arguments.count > i + 1 {   // --knack tests/settings.txt: which page each request leads to. Nothing is opened.
    let f = CommandLine.arguments[i + 1]
    Task {
        var ok = 0, all = 0; let t0 = Date(); for l in (try? String(contentsOfFile: f, encoding: .utf8))?.components(separatedBy: "\n") ?? [] where l.hasPrefix("m ") {
            let p = String(l.dropFirst(2)).components(separatedBy: " => "); guard p.count == 2 else { continue }; all += 1
            var g = Knack.quick(p[0]) ?? "sure"; if g == "sure", Knack.wonders(p[0]) { g = await Knack.find(p[0]) ?? "none" }
            if g == "sure" { g = "sure: " + ((try? await Brain.plan(p[0])) ?? []).map { if case .act(let a) = $0 { a.key } else { "ask" } }.joined(separator: " ; ") }
            if p[1].components(separatedBy: "/").contains(g) { ok += 1 } else { print("MISS", p[0], "->", g, "  want", p[1]) }
        }
        print("\(ok)/\(all) right, \(String(format: "%.1f", Date().timeIntervalSince(t0) / Double(max(1, all))))s each"); Big.shared.stop(); exit(0)
    }
    dispatchMain()
}
if let i = CommandLine.arguments.firstIndex(of: "--eval"), CommandLine.arguments.count > i + 1 {
    let f = CommandLine.arguments[i + 1]; Rules.clock = Calendar.current.date(bySettingHour: 10, minute: 0, second: 0, of: Date())
    Task { await evaluate(f); exit(0) }
    dispatchMain()
}
if let i = CommandLine.arguments.firstIndex(of: "--web") {
    let a = Array(CommandLine.arguments.dropFirst(i + 1))
    Task { await webTest(a); exit(0) }
    dispatchMain()
}
if CommandLine.arguments.contains("--follow") { setvbuf(stdout, nil, _IONBF, 0); Task { @MainActor in await Voice.followTest(); fflush(stdout); _exit(0) }; RunLoop.main.run() }
// Does the window come up by itself while another app is in front, stay there, and close when it's done?
if CommandLine.arguments.contains("--pop") {
    testing = true; setvbuf(stdout, nil, _IONBF, 0); let app = NSApplication.shared; app.setActivationPolicy(.accessory)
    Task { @MainActor in
        let b = Brain(store: Store(), life: Life(prefs: UserDefaults(suiteName: "local.sarathi.test")!)), box = CommandBox(b); try? await Task.sleep(for: .seconds(1))
        func state(_ n: String) { let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []; let i = l.firstIndex { ($0[kCGWindowOwnerPID as String] as? Int32) == getpid() && (($0[kCGWindowBounds as String] as? [String: Any])?["Width"] as? Double ?? 0) > 300 }; if ProcessInfo.processInfo.environment["TRACE"] != nil { print("  ", l.count, "windows, mine:", l.filter { ($0[kCGWindowOwnerPID as String] as? Int32) == getpid() }, "says visible", box.isOpen, "mouse", NSEvent.mouseLocation, box.view?.window?.frame ?? .zero, "active space", box.view?.window?.isOnActiveSpace ?? false, "seen", box.view?.window?.occlusionState.contains(.visible) ?? false, "screens", NSScreen.screens.map(\.frame)) }; let front = NSWorkspace.shared.frontmostApplication; print(n, "| on screen", i != nil, "| above normal windows", i.map { (l[$0][kCGWindowLayer as String] as? Int ?? 0) > 0 } ?? false, "| took the keyboard", box.isKey, "| other app still in front", front?.processIdentifier != getpid()) }
        state("before"); b.hearing = ""; let t = Date(); box.pop(); try? await Task.sleep(for: .milliseconds(150)); state("0.15s after the name"); b.hearing = "what's the capital"; try? await Task.sleep(for: .seconds(6)); state("6s, still listening")
        b.hearing = nil; b.submit("what is 15% of 240"); try? await Task.sleep(for: .seconds(2)); state("2s after the answer"); if let v = box.view, let r = v.bitmapImageRepForCachingDisplay(in: v.bounds) { v.cacheDisplay(in: v.bounds, to: r); try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: NSTemporaryDirectory() + "pop.png")) }
        while box.isOpen, Date().timeIntervalSince(t) < 25 { try? await Task.sleep(for: .milliseconds(100)) }; state("closed itself \(String(format: "%.1f", Date().timeIntervalSince(t) - 6.2))s after the answer"); exit(0)
    }
    app.run()
}
// How long until the first words of an answer are ready to be spoken: --quick "question" ...
if let i = CommandLine.arguments.firstIndex(of: "--quick") {
    testing = true; setvbuf(stdout, nil, _IONBF, 0)
    Task { @MainActor in
        for q in CommandLine.arguments[(i + 1)...] {
            let b = Brain(store: Store(), life: Life(prefs: UserDefaults(suiteName: "local.sarathi.test")!)), t = Date(); func at() -> String { String(format: "%.1fs", Date().timeIntervalSince(t)) }
            var heard = ""; Voice.trace = { heard += $0 + " "; print("  ", at(), "says:", $0) }; print("Q", q); b.submit(q); while b.thinking { try? await Task.sleep(for: .milliseconds(20)) }; try? await Task.sleep(for: .milliseconds(60))
            let whole = Voice.clean(b.lines.filter { !$0.me }.map(\.text).joined(separator: "\n")); print("  ", at(), "finished,", heard.filter(\.isLetter) == String(whole.prefix(900)).filter(\.isLetter) ? "spoken in full, once" : "WRONG spoken: \(heard) written: \(whole)")
        }
        exit(0)
    }
    RunLoop.main.run()
}
if let i = CommandLine.arguments.firstIndex(of: "--hear") {
    setvbuf(stdout, nil, _IONBF, 0); Task { await Ear.test(Array(CommandLine.arguments[(i + 1)...])); exit(0) }; RunLoop.main.run()
}
if let i = CommandLine.arguments.firstIndex(of: "--say"), CommandLine.arguments.count > i + 2 { Voice.test(CommandLine.arguments[i + 1], CommandLine.arguments[(i + 2)...].joined(separator: " ")); exit(0) }
// --get-voice: downloads the natural voice without opening the app
if CommandLine.arguments.contains("--get-voice") { Pack.shared.get { ok in print(ok ? "The voice is ready." : Pack.shared.note); exit(ok ? 0 : 1) }; RunLoop.main.run() }
// --get-ai: downloads the bigger AI. --ask "question" ...: which AI answers, what it says, and how long it takes
if CommandLine.arguments.contains("--get-ai") { Big.shared.get { ok in print(ok ? "The better AI is ready." : Big.shared.note); exit(ok ? 0 : 1) }; RunLoop.main.run() }
if let i = CommandLine.arguments.firstIndex(of: "--cloud"), CommandLine.arguments.count > i + 1 { testing = true; Task { await cloudTest(Array(CommandLine.arguments[(i + 1)...])); exit(0) }; dispatchMain() }
if let i = CommandLine.arguments.firstIndex(of: "--lesson"), CommandLine.arguments.count > i + 1 { Lesson.check(CommandLine.arguments[i + 1]); exit(0) }
if let i = CommandLine.arguments.firstIndex(of: "--daily"), CommandLine.arguments.count > i + 1 { Daily.check(CommandLine.arguments[i + 1]); exit(0) }
if let i = CommandLine.arguments.firstIndex(of: "--point"), CommandLine.arguments.count > i + 1 { testing = true; let app = NSApplication.shared; app.setActivationPolicy(.accessory); let a = Array(CommandLine.arguments[(i + 1)...]); DispatchQueue.main.async { Task { @MainActor in await pointTest(a); exit(0) } }; app.run() }
if let i = CommandLine.arguments.firstIndex(of: "--cloud-ask") { Task { await cloudAsk(Array(CommandLine.arguments[(i + 1)...])); exit(0) }; dispatchMain() }
if let i = CommandLine.arguments.firstIndex(of: "--ask") {
    setvbuf(stdout, nil, _IONBF, 0); Task { print("room", Big.roomGb, "GB, needs", Big.need); AppleAI.warmUp(); let t0 = Date(); let up = await Big.shared.soon(60); print("bigger AI up:", up, "after", -t0.timeIntervalSinceNow)
        for q in CommandLine.arguments[(i + 1)...] { let t = Date(); var first = 0.0, a = ""; do { try await AppleAI.answer(q, before: "") { if first == 0 { first = -t.timeIntervalSinceNow }; a = $0 } } catch { a = "\(error)" }; print(Big.shared.isUp ? "big  " : "apple", String(format: "%.1fs first, %.1fs all |", first, -t.timeIntervalSinceNow), q, "|", a) }
        Big.shared.stop(); try? await Task.sleep(for: .seconds(1)); exit(0) }; RunLoop.main.run()
}
if let i = CommandLine.arguments.firstIndex(of: "--talk") { testing = true; Task { @MainActor in await Ear.talkTest(Array(CommandLine.arguments[(i + 1)...])); exit(0) }; RunLoop.main.run() }
if let i = CommandLine.arguments.firstIndex(of: "--wake") { Ear.wakeTest(Array(CommandLine.arguments[(i + 1)...])); exit(0) }
if let i = CommandLine.arguments.firstIndex(of: "--chat"), CommandLine.arguments.count > i + 1 {
    testing = true; setvbuf(stdout, nil, _IONBF, 0); let f = CommandLine.arguments[i + 1]; Task { await Past.test(f); exit(0) }; RunLoop.main.run()
}
if let i = CommandLine.arguments.firstIndex(of: "--tongue") {
    setvbuf(stdout, nil, _IONBF, 0); Task { for t in CommandLine.arguments[(i + 1)...] { let l = Tongue.of(t); var e = "-"; if let l { e = await Tongue.english(t, l) ?? "not downloaded" }; print(l ?? "en", "|", t, "|", e, "|", Rules.parse(l == nil ? t : e)?.key ?? "?") }; exit(0) }; RunLoop.main.run()
}
if let i = CommandLine.arguments.firstIndex(of: "--post"), CommandLine.arguments.count > i + 2 {
    let a = Array(CommandLine.arguments.dropFirst(i + 1)); Task { await postTest(a); exit(0) }; dispatchMain()
}
if let i = CommandLine.arguments.firstIndex(of: "--telegram"), CommandLine.arguments.count > i + 1, CommandLine.arguments[i + 1].hasPrefix("http://127.0.0.1:") {
    testing = true; let base = CommandLine.arguments[i + 1]
    Task { @MainActor in
        let b = Brain(store: Store(), life: Life(prefs: UserDefaults(suiteName: "local.sarathi.test")!)), r = Remote.shared; r.ask = { await b.fromPhone($0) }; r.base = base + "/bot"; r.testToken = "1"; r.start()
        _ = try? await URLSession.shared.data(from: URL(string: base + "/code/" + r.code)!); r.start0(); try? await Task.sleep(for: .seconds(8)); exit(0)
    }
    RunLoop.main.run()
}
if let i = CommandLine.arguments.firstIndex(of: "--pilot"), CommandLine.arguments.count > i + 1 {
    let a = Array(CommandLine.arguments.dropFirst(i + 1))
    Task { await pilotTest(a); exit(0) }
    dispatchMain()
}
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
if let i = CommandLine.arguments.firstIndex(of: "--selftest"), CommandLine.arguments.count > i + 1 {
    setvbuf(stdout, nil, _IOLBF, 0)
    let dir = CommandLine.arguments[i + 1]
    // On a slow start this could run before the app had set itself up, and crash.
    func ready() { if delegate.brain == nil || delegate.pet == nil { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1, execute: ready) } else { delegate.selftest(dir) } }
    DispatchQueue.main.async(execute: ready)
}
app.run()
