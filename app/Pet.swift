import SwiftUI
import AppKit

/// The character that walks along the bottom of the screen. Click opens the panel,
/// dragging picks it up, and dropping files on it sends them to the phone.
final class Pet: ObservableObject {
    static let size = CGSize(width: 240, height: 150)
    static var scale: Double { Style.shared.scale }
    @Published var frame = 0.0      // sprite clock, moves in 1/8 s steps
    @Published var mood: Mood = .stand
    @Published var dir = 1.0
    @Published var bubble: String?

    private let store: Store, life: Life
    private(set) var bubbleAction: (() -> Void)?
    private var chaseUntil = Date.distantPast, calmUntil = Date.distantPast
    private let panel: NSPanel
    private var pos = CGPoint.zero, vel = CGVector.zero
    private var target = 0.0
    private var modeEnds = Date(), bubbleEnds = Date(), moodEnds: Date?
    private var lastBusy = Date(), last = Date(), generation = 0
    private var held = false
    private(set) var visible = false

    init(store: Store, life: Life, onClick: @escaping (NSView) -> Void, menu: @escaping () -> NSMenu) {
        self.store = store; self.life = life
        panel = NSPanel(contentRect: CGRect(origin: .zero, size: Pet.size), styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: true)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false
        panel.level = .floating; panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]  // not over full-screen apps
        let v = PetView(frame: CGRect(origin: .zero, size: Pet.size))
        let host = NSHostingView(rootView: PetFace(pet: self, store: store, life: life))
        host.frame = v.bounds; host.autoresizingMask = [.width, .height]
        v.addSubview(host)
        v.pet = self; v.onClick = onClick; v.menuProvider = menu
        v.registerForDraggedTypes([.fileURL])
        panel.contentView = v
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in self?.clampToScreen() }
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in self?.generation += 1 }
        let all = DistributedNotificationCenter.default()   // nobody can see the genie on a locked Mac, so it rests
        all.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in self?.locked = true; self?.generation += 1; Ear.shared.rest(true) }
        all.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in self?.locked = false; Ear.shared.rest(false); DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self?.resume() } }
        ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in self?.resume() }
    }

    private var area: CGRect { (panel.screen ?? NSScreen.main ?? NSScreen.screens[0]).visibleFrame }
    /// It hovers just above the bottom of the screen.
    private var floor: Double { area.minY - 0.3 * Pet.scale }

    func show(_ on: Bool) {
        visible = on
        if on {
            if pos == .zero { pos = CGPoint(x: area.midX, y: area.minY + 260) }  // drops in the first time
            place(); panel.orderFrontRegardless(); resume()
        } else { generation += 1; panel.orderOut(nil) }
    }
    private var locked = false
    private func resume() { guard visible, !locked else { return }; generation += 1; last = Date(); tick(generation) }
    private func clampToScreen() { pos.x = min(max(pos.x, area.minX), area.maxX - Pet.size.width); pos.y = max(pos.y, floor); place() }
    private func place() { panel.setFrameOrigin(pos) }

    func say(_ text: String, _ m: Mood, _ action: (() -> Void)? = nil) {
        guard visible else { return }
        bubbleAction = action
        withAnimation(.spring(duration: 0.3)) { bubble = text }
        bubbleEnds = Date().addingTimeInterval(m == .alert ? 15 : m == .dance ? 10 : 7)
        if !held { act(m, for: m == .alert || m == .dance ? 6 : 2.5) }
    }

    /// A quiet note about what it's doing, without changing its mood.
    func tell(_ t: String) { guard visible else { return }; bubbleAction = nil; bubble = t; bubbleEnds = Date().addingTimeInterval(20) }

    /// Pressed: stop at once and stay put for a minute. It also stays while its panel is open.
    func stay() {
        calmUntil = Date().addingTimeInterval(60); chaseUntil = .distantPast
        if !held, mood == .walk { set(.stand, for: 3) }
    }
    var panelOpen: () -> Bool = { false }
    private var calm: Bool { Date() < calmUntil || panelOpen() || !UserDefaults.standard.bool(forKey: "petWalks") }
    private func act(_ m: Mood, for s: Double) { mood = m; moodEnds = Date().addingTimeInterval(s) }
    func trick(_ name: String) {
        if held { return }
        switch name {
        case "juggle": act(.juggle, for: 7)
        case "chase": moodEnds = nil; chaseUntil = Date().addingTimeInterval(20); resume()
        case "trip": act(.trip, for: 2.4)
        default: act(.dance, for: 6)
        }
    }
    /// Runs after the pointer, and hops when it is just overhead.
    private func chase(_ dt: Double) {
        let m = NSEvent.mouseLocation, gap = m.x - (pos.x + Pet.size.width / 2)
        if abs(gap) > 26 { dir = gap > 0 ? 1 : -1; if mood != .walk { mood = .walk }; pos.x += dir * min(190, abs(gap) * 3 + 40) * dt }
        else if m.y > area.minY + 60, m.y < area.minY + 260 { mood = .happy; vel = CGVector(dx: 0, dy: 520) }
        else if mood != .happy { mood = .happy }
        clampToScreen()
    }

    /// Pilot mode: hover just above a button, in the screen's own top-down coordinates. Nil lets it float home.
    private var flight: CGPoint?
    func fly(over r: CGRect?) {
        panel.ignoresMouseEvents = r != nil   // while it works, clicks go straight through the genie to the button it hovers over
        guard visible, let r else { if flight != nil { flight = nil; vel = .zero; moodEnds = nil; set(.stand, for: 2) }; return }
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        let p = CGPoint(x: r.midX - Pet.size.width / 2, y: top - r.minY - 4)
        let s = (NSScreen.screens.first { $0.frame.contains(CGPoint(x: r.midX, y: top - r.midY)) } ?? NSScreen.main ?? NSScreen.screens[0]).frame
        flight = CGPoint(x: p.x, y: min(p.y, s.maxY - 16 * Pet.scale - 8)); if !held { mood = .happy }; resume()
    }

    /// Off to your other device: up and out past the top corner. It drops back in with the answer.
    private var gone = false
    @MainActor func leave() {
        guard visible, !held, flight == nil, !gone, !Fx.calm else { return }; gone = true; mood = .happy; let s = (panel.screen ?? NSScreen.main ?? NSScreen.screens[0]).frame, to = CGPoint(x: s.maxX + 40, y: s.maxY + 40)
        Fx.sparks(CGPoint(x: pos.x + Pet.size.width / 2, y: pos.y + 8 * Pet.scale), CGPoint(x: s.maxX - 20, y: s.maxY - 20)); flight = to; resume()
    }
    @MainActor func arrive() {
        guard visible, !held, !Fx.calm, gone || flight == nil else { return }; gone = false; flight = nil; let a = area; pos = CGPoint(x: a.maxX - Pet.size.width - 60, y: a.maxY - 40); vel = CGVector(dx: -300, dy: 0); moodEnds = nil; mood = .happy; place()
        Fx.sparks(CGPoint(x: a.maxX - 20, y: a.maxY - 20), CGPoint(x: pos.x, y: a.midY)); resume()
    }

    /// A little jump in a burst of sparkles, when you call it or when something is finished.
    @MainActor func burst() {
        guard visible, !held, !Fx.calm else { return }; let c = CGPoint(x: pos.x + Pet.size.width / 2, y: pos.y + 8 * Pet.scale); Fx.sparks(c, CGPoint(x: c.x, y: c.y + 24)); if flight == nil, pos.y <= floor + 1 { vel = CGVector(dx: 0, dy: 430) }; act(.happy, for: 1.6); resume()
    }

    private func tick(_ g: Int) {
        guard g == generation else { return }
        let now = Date(), dt = min(now.timeIntervalSince(last), 0.1)
        last = now
        let f = (now.timeIntervalSinceReferenceDate * 8).rounded(.down) / 8
        if f != frame { frame = f }
        if bubble != nil, now > bubbleEnds { withAnimation { bubble = nil }; bubbleAction = nil }
        if store.busyCount > 0 { lastBusy = now }
        var moving = false
        if held { moving = true }
        else if let f = flight {
            moving = true; let k = 1 - pow(0.0002, dt); if abs(f.x - pos.x) > 3 { dir = f.x > pos.x ? 1 : -1 }
            pos.x += (f.x - pos.x) * k; pos.y += (f.y - pos.y) * k; place()
        }
        else if pos.y > floor + 0.5 || vel.dy > 0 {
            moving = true
            vel.dy -= 1500 * dt
            pos.x += vel.dx * dt; pos.y += vel.dy * dt
            if pos.x < area.minX || pos.x > area.maxX - Pet.size.width { vel.dx = -vel.dx * 0.6 }
            if pos.y <= floor {
                pos.y = floor
                vel = vel.dy < -260 ? CGVector(dx: vel.dx * 0.5, dy: -vel.dy * 0.35) : .zero
                if vel == .zero { set(.stand, for: 1) }
            }
            clampToScreen()
        } else {
            pos.y = floor
            if let e = moodEnds { if now > e { moodEnds = nil; set(.stand, for: 0.5) } }
            else if now < chaseUntil { moving = true; chase(dt); if vel.dy <= 0 { pos.y = floor } }
            else if mood == .walk, calm { set(.stand, for: 3) }
            else if mood == .walk {
                moving = true
                pos.x += dir * 46 * dt
                if Double.random(in: 0...1) < 0.0006 { act(.trip, for: 2.4) }  // every minute or so of walking
                else if (target - pos.x) * dir <= 0 || now > modeEnds { next() }
            } else if now > modeEnds || (mood == .sleep && store.busyCount > 0) { next() }
            place()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + (moving ? 1.0 / 30 : 1.0 / 8)) { [weak self] in self?.tick(g) }
    }

    private func set(_ m: Mood, for s: Double) { if mood != m { mood = m }; modeEnds = Date().addingTimeInterval(s) }

    private func next() {
        let still = calm || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if life.focusing { set(.work, for: 30); return }  // sits still so it doesn't distract
        if store.busyCount > 0 {
            if mood == .work && !still { walk() } else { set(.work, for: .random(in: 9...20)) }
        } else if Date().timeIntervalSince(lastBusy) > 240, mood != .sleep, Bool.random() {
            set(.sleep, for: .random(in: 40...90))
        } else if !still, Int.random(in: 0..<9) == 0 { act(.juggle, for: 6)
        } else if mood == .walk || still { set(.stand, for: .random(in: 2...6)) }
        else { walk() }
    }
    func walkNow() { moodEnds = nil; walk() }   // for the tests
    func endCalm() { calmUntil = .distantPast }
    private func walk() {
        target = .random(in: area.minX...max(area.minX + 1, area.maxX - Pet.size.width))
        dir = target > pos.x ? 1 : -1
        set(.walk, for: 14)
    }

    // from PetView
    func grab() { held = true; moodEnds = nil; mood = .held; vel = .zero; resume() }
    func move(to p: CGPoint) { pos = p; place() }
    func drop(_ v: CGVector) { held = false; vel = CGVector(dx: max(-900, min(900, v.dx)), dy: max(-900, min(900, v.dy))); if vel.dy <= 0 && pos.y <= floor { vel = .zero; pos.y = floor; set(.stand, for: 1) } }
    func stroke() { if !held, moodEnds == nil, mood != .sleep { mood = .happy; moodEnds = Date().addingTimeInterval(1.6) } }
    var origin: CGPoint { pos }
    var view: NSView? { panel.contentView }
    func send(_ files: [URL]) { store.sendToPhone(files) }
}

private struct PetFace: View {
    @ObservedObject var pet: Pet
    @ObservedObject var store: Store
    @ObservedObject var life: Life
    @ObservedObject var style = Style.shared
    var body: some View {
        ZStack(alignment: .bottom) {
            Canvas { ctx, size in
                let s = Pet.scale, o = CGPoint(x: (size.width - 16 * s) / 2, y: size.height - 16 * s)
                let px = Sprite.pixels(pet.mood, t: pet.frame, dir: pet.dir, color: style.tint, worried: store.worried,
                                       outfit: style.outfit.worn, headphones: life.focusing)
                Sprite.draw(&ctx, px, at: o, scale: s)
                if pet.bubble == nil { Sprite.floaters(&ctx, pet.mood, t: pet.frame, at: o, scale: s) }
            }
            if let b = pet.bubble {
                Text(b).font(.system(size: 12, weight: .medium)).lineLimit(3).multilineTextAlignment(.center)
                    .padding(.horizontal, 11).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .windowBackgroundColor))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.12))))
                    .frame(maxWidth: 236).padding(.bottom, 16 * Pet.scale + 4)
                    .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
            }
        }
        .frame(width: Pet.size.width, height: Pet.size.height)
        .accessibilityLabel("Sarathi, your helper. Click to open the panel.")
    }
}

final class PetView: NSView {
    weak var pet: Pet?
    var onClick: ((NSView) -> Void)?
    var menuProvider: (() -> NSMenu)?
    private var start = CGPoint.zero, startOrigin = CGPoint.zero, dragging = false
    private var trail: [(Date, CGPoint)] = []

    private var pending: DispatchWorkItem?
    var body: CGRect { let w = 16 * Pet.scale; return CGRect(x: bounds.midX - w / 2, y: 4, width: w, height: w) }
    private var bubble: CGRect { CGRect(x: 0, y: body.maxY, width: bounds.width, height: bounds.height - body.maxY) }
    override func hitTest(_ p: NSPoint) -> NSView? {
        let q = convert(p, from: superview)
        return body.contains(q) || (pet?.bubbleAction != nil && bubble.contains(q)) ? self : nil
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: body, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { pet?.stroke() }
    override func mouseDown(with e: NSEvent) { pet?.stay(); start = NSEvent.mouseLocation; startOrigin = pet?.origin ?? .zero; dragging = false; trail = [] }
    override func mouseDragged(with e: NSEvent) {
        let m = NSEvent.mouseLocation
        if !dragging { guard hypot(m.x - start.x, m.y - start.y) > 4 else { return }; dragging = true; pet?.grab() }
        trail.append((Date(), m)); trail.removeAll { Date().timeIntervalSince($0.0) > 0.1 }
        pet?.move(to: CGPoint(x: startOrigin.x + m.x - start.x, y: startOrigin.y + m.y - start.y))
    }
    override func mouseUp(with e: NSEvent) {
        guard dragging else {
            if let a = pet?.bubbleAction, bubble.contains(convert(e.locationInWindow, from: nil)) { a(); return }
            pending?.cancel()
            if e.clickCount >= 2 { pet?.trick(["dance", "dance", "juggle"].randomElement()!); return }
            let w = DispatchWorkItem { [weak self] in if let self { self.onClick?(self) } }  // waits to see if it's a double-click
            pending = w; DispatchQueue.main.asyncAfter(deadline: .now() + NSEvent.doubleClickInterval * 0.6, execute: w)
            return
        }
        let m = NSEvent.mouseLocation
        var v = CGVector.zero
        if let a = trail.first { let dt = max(0.02, Date().timeIntervalSince(a.0)); v = CGVector(dx: (m.x - a.1.x) / dt, dy: (m.y - a.1.y) / dt) }
        pet?.drop(v)
    }
    override func menu(for event: NSEvent) -> NSMenu? { pet?.stay(); return menuProvider?() }

    private func files(_ i: NSDraggingInfo) -> [URL] {
        i.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }
    override func draggingEntered(_ i: NSDraggingInfo) -> NSDragOperation { files(i).isEmpty ? [] : .copy }
    override func performDragOperation(_ i: NSDraggingInfo) -> Bool { let f = files(i); if f.isEmpty { return false }; pet?.send(f); return true }
}
