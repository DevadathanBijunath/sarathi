import SwiftUI
import AppKit

struct Panel: View {
    @ObservedObject var store: Store
    @ObservedObject var life: Life
    var animate = true
    var ask: () -> Void = {}
    var trick: (String) -> Void = { _ in }
    var close: (() -> Void)?
    @AppStorage("tab") var tab = "Home"
    @State private var tall = 300.0
    /// What's left of the screen for a page, after the helper it hangs from and the parts that stay put.
    private var room: Double { max(220, (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main ?? NSScreen.screens[0]).visibleFrame.height - 390) }
    var body: some View {
        VStack(spacing: 10) {
            if let close {
                HStack {
                    Text("Sarathi").font(.system(size: 13, weight: .semibold)); Spacer()
                    Button(action: close) { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary).frame(width: 24, height: 24).background(Circle().fill(Color.primary.opacity(0.1))).contentShape(Circle()) }
                        .buttonStyle(.plain).keyboardShortcut(.cancelAction).help("Close (Esc)").accessibilityLabel("Close")
                }.padding(.horizontal, 4)
            }
            Stage(store: store, animate: animate)
            HStack(spacing: 4) {
                ForEach([("Home", "house"), ("Focus", "timer"), ("Devices", "iphone"), ("Style", "tshirt"), ("Setup", "slider.horizontal.3")], id: \.0) { name, icon in
                    Button { withAnimation(.spring(duration: 0.3)) { tab = name } } label: {
                        Label(name, systemImage: icon).font(.system(size: 11, weight: .medium)).frame(maxWidth: .infinity).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(tab == name ? 0.14 : 0.001)))
                    }.buttonStyle(.plain).accessibilityAddTraits(tab == name ? .isSelected : [])
                }
            }.padding(3).background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
            if animate {   // a page that's taller than the screen scrolls
                ScrollView { VStack(spacing: 10) { page }.onGeometryChange(for: Double.self) { $0.size.height } action: { tall = $0 } }
                    .frame(height: min(tall, room)).scrollBounceBehavior(.basedOnSize).scrollIndicators(tall > room ? .visible : .hidden).id(tab)
            } else { page }
            foot
        }
        .padding(12).frame(width: 372)
    }
    @ViewBuilder private var page: some View {
            switch tab {
            case "Focus": FocusTab(life: life)
            case "Devices":
                AccountCard()
                if store.hasPhone { PhoneCard(store: store) }
                if store.hasLaptop { LaptopCard(store: store) }
                Others(store: store)
                if !store.hasPhone || !store.hasLaptop {
                    Card { Text("Add your \(store.hasPhone ? "laptop" : store.hasLaptop ? "phone" : "phone or laptop") in the settings file (gear button below) to control it from here. The README shows how.").font(.system(size: 11)).foregroundStyle(.secondary) }
                }
            case "Style": StyleTab(trick: trick)
            case "Setup":
                CloudCard()
                Card { BigPart() }
                WebCard()
                PostCard()
                RemoteCard()
            default:
                AskBar(action: ask)
                Limits(store: store, animate: animate)
                HStack(spacing: 7) {
                    if life.s.phase == .off { Tile(icon: "timer", label: "Focus 25") { life.focus(25) } }
                    else { Tile(icon: "stop.fill", label: life.clock, on: true, tint: Sprite.palette[0]) { life.stop() } }
                    Tile(icon: "plus.bubble", label: "New chat") { if let u = URL(string: "claude://code/new?source=desktop_action") { NSWorkspace.shared.open(u) } }
                    if store.hasPhone { Tile(icon: "iphone", label: "Phone", busy: store.isRunning("phone", "mirror")) { store.phoneDo("mirror") } }
                    if store.hasLaptop { Tile(icon: "laptopcomputer", label: "Laptop", busy: store.isRunning("laptop", "screen")) { store.laptopDo("screen") } }
                }
                TalkCard()
                PilotCard()
            }
    }
    private var foot: some View {
            HStack(spacing: 14) {
                Text(life.today > 0 ? "\(life.today) min focused today" : "Double-click the helper for a dance").font(.system(size: 10)).foregroundStyle(.secondary)
                Spacer()
                Mini("arrow.clockwise", "Refresh") { store.refreshAll() }
                Mini("gearshape", "Settings file") { NSWorkspace.shared.open([URL(fileURLWithPath: Store.config)], withApplicationAt: URL(fileURLWithPath: "/System/Applications/TextEdit.app"), configuration: .init()) }
                Mini("power", "Quit") { NSApp.terminate(nil) }
            }.padding(.horizontal, 4)
    }
}

// MARK: building blocks

struct Card<C: View>: View {
    @ViewBuilder var content: C
    var body: some View {
        VStack(alignment: .leading, spacing: 9) { content }
            .padding(11).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.055)))
    }
}

struct Mini: View {
    let icon: String, help: String, action: () -> Void
    @State private var hover = false
    init(_ icon: String, _ help: String, _ action: @escaping () -> Void) { self.icon = icon; self.help = help; self.action = action }
    var body: some View {
        Button(action: action) { Image(systemName: icon).font(.system(size: 12)).foregroundStyle(hover ? .primary : .secondary) }
            .buttonStyle(.plain).onHover { hover = $0 }.help(help).accessibilityLabel(help)
    }
}

/// Icon-over-label tile that lifts on hover, squashes on press and spins while its action runs.
struct Tile: View {
    let icon: String, label: String
    var on = false, busy = false, tint: Color = .accentColor
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    if busy { ProgressView().controlSize(.small) }
                    else { Image(systemName: icon).font(.system(size: 15, weight: .medium)).symbolEffect(.bounce, value: hover) }
                }.frame(height: 18)
                Text(label).font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? Color.white : Color.primary)
            .frame(maxWidth: .infinity).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9).fill(on ? tint : Color.primary.opacity(hover ? 0.13 : 0.07)))
            .offset(y: hover ? -1.5 : 0)
        }
        .buttonStyle(Squash()).onHover { h in withAnimation(.spring(duration: 0.25)) { hover = h } }.disabled(busy)
    }
}
struct Squash: ButtonStyle {
    func makeBody(configuration c: Configuration) -> some View {
        c.label.scaleEffect(c.isPressed ? 0.92 : 1).animation(.spring(duration: 0.2, bounce: 0.5), value: c.isPressed)
    }
}

struct Pulse: View {
    let on: Bool
    var body: some View {
        Circle().fill(on ? Color.green : Color.secondary.opacity(0.5)).frame(width: 7, height: 7)
            .background { if on { Circle().fill(Color.green.opacity(0.5)).phaseAnimator([1.0, 2.4]) { v, s in v.scaleEffect(s).opacity(s > 1.5 ? 0 : 0.7) } animation: { s in s > 1.5 ? .easeOut(duration: 1.6) : .linear(duration: 0.01) } } }
    }
}

struct CardTitle: View {
    let icon: String, name: String, detail: String, on: Bool
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 14)).frame(width: 18)
            Text(name).font(.system(size: 13, weight: .semibold))
            Pulse(on: on)
            Spacer()
            Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
        }
    }
}

// MARK: Claude

/// One little agent per open Claude session: typing while it works, wandering while idle.
struct Stage: View {
    @ObservedObject var store: Store
    var animate: Bool
    @State private var hover: String?
    @Environment(\.accessibilityReduceMotion) private var still
    private var shown: [Session] { Array(store.sessions.sorted { ($0.busy ? 0 : 1) < ($1.busy ? 0 : 1) }.prefix(5)) }

    var body: some View {
        let list = shown
        VStack(spacing: 0) {
            HStack {
                Text(headline).font(.system(size: 13, weight: .semibold)).contentTransition(.numericText())
                Spacer()
                if store.sessions.count > 5 { Text("+\(store.sessions.count - 5) more").font(.system(size: 11)).foregroundStyle(.secondary) }
            }.padding(.horizontal, 11).padding(.top, 9)
            TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !animate)) { tl in
                Canvas { ctx, size in paint(&ctx, size, tl.date.timeIntervalSinceReferenceDate, list) }
            }.frame(height: 78).contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { p in
                let l = shown; if !l.isEmpty { store.jump(l[min(l.count - 1, max(0, Int(p.x / (348 / Double(l.count)))))]) }
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(list) { s in
                    Button { store.jump(s) } label: {
                        VStack(spacing: 1) {
                            Text(s.name).font(.system(size: 10, weight: .semibold)).lineLimit(1).truncationMode(.tail)
                            Text(state(s)).font(.system(size: 9)).foregroundStyle(s.needsYou ? .orange : s.busy ? .green : .secondary)
                        }.padding(.horizontal, 3).frame(maxWidth: .infinity)
                    }.buttonStyle(.plain).onHover { hover = $0 ? s.id : nil }.help("\(s.name)\nClick to open this chat")
                }
            }.padding(.vertical, 7).background(Color.primary.opacity(0.06))
        }
        .background(LinearGradient(colors: [Sprite.palette[0].opacity(0.20), Sprite.palette[1].opacity(0.12)], startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var headline: String {
        if store.sessions.isEmpty { return "No Claude sessions open" }
        if let w = store.sessions.first(where: \.needsYou) { return "\(w.name) needs you" }
        let b = store.busyCount
        return b == 0 ? "All agents are resting" : b == 1 ? "1 agent working" : "\(b) agents working"
    }
    private func state(_ s: Session) -> String {
        let m = Int(Date().timeIntervalSince(s.since) / 60)
        let d = m < 1 ? "" : m < 60 ? " \(m)m" : m < 1440 ? " \(m / 60)h" : " \(m / 1440)d"
        return (s.needsYou ? "Needs you" : s.busy ? "Working" : s.status.capitalized) + d
    }

    private func paint(_ ctx: inout GraphicsContext, _ size: CGSize, _ t: Double, _ list: [Session]) {
        for i in 0..<14 {  // drifting sparks
            let k = Double(i), f = (t * (0.02 + k.truncatingRemainder(dividingBy: 4) * 0.008) + k * 0.137).truncatingRemainder(dividingBy: 1)
            let r = 1.2 + k.truncatingRemainder(dividingBy: 3) * 0.6
            ctx.fill(Path(ellipseIn: CGRect(x: size.width * (k * 0.0731 + 0.03).truncatingRemainder(dividingBy: 1) + sin(t * 0.7 + k) * 6, y: size.height * (1 - f), width: r, height: r)),
                     with: .color(.primary.opacity(0.22 * sin(f * .pi))))
        }
        let s = 3.0, ground = size.height - 4
        let actors: [(Session?, Mood)] = list.isEmpty ? [(nil, .sleep)] : list.map { x in
            (x, x.needsYou ? .alert : x.busy ? .work : hover == x.id ? .happy : Date().timeIntervalSince(x.since) > 3600 ? .sleep : .stand) }
        let lane = size.width / Double(actors.count)
        for (i, (sess, base)) in actors.enumerated() {
            var mood = base, dx = 0.0, dir = 1.0
            let room = max(0, lane / 2 - 26)
            if mood == .stand && !still {  // stroll across its lane, pausing at each end
                let p = (t * 0.11 + Double(i) * 0.37).truncatingRemainder(dividingBy: 1) * 4
                switch p { case ..<1: dx = p * 2 - 1; mood = .walk
                case ..<2: dx = 1; case ..<3: dx = 1 - (p - 2) * 2; dir = -1; mood = .walk
                default: dx = -1 }
            }
            let o = CGPoint(x: lane * (Double(i) + 0.5) + dx * room - 8 * s, y: ground - 14.2 * s)
            ctx.fill(Path(ellipseIn: CGRect(x: o.x + 3 * s, y: ground - 2, width: 10 * s, height: 4)), with: .color(.black.opacity(0.16)))
            Sprite.draw(&ctx, Sprite.pixels(mood, t: t + Double(i) * 0.9, dir: dir, color: sess?.color ?? Sprite.palette[0], outfit: Outfit.seasonal()), at: o, scale: s)
            Sprite.floaters(&ctx, mood, t: t + Double(i) * 0.7, at: o, scale: s)
        }
    }
}

struct Limits: View {
    @ObservedObject var store: Store
    var animate: Bool
    var body: some View {
        Card {
            if store.limits.isEmpty { Text("Reading your Claude limits…").font(.system(size: 12)).foregroundStyle(.secondary) }
            else {
                HStack { ForEach(store.limits) { Ring(limit: $0, animate: animate) } }
                if let r = store.limitsRead, Date().timeIntervalSince(r) > 1200 {
                    Text("Last updated \(r.formatted(.relative(presentation: .named)))").font(.system(size: 10)).foregroundStyle(.orange)
                }
            }
        }
    }
}
struct Ring: View {
    let limit: Limit
    var animate: Bool
    @State private var shown = 0.0
    private var value: Double { animate ? shown : limit.pct }
    private var tint: Color { limit.pct >= 90 ? .red : limit.pct >= 75 ? .orange : Sprite.palette[0] }
    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                Circle().stroke(Color.primary.opacity(0.09), lineWidth: 6)
                Circle().trim(from: 0, to: max(0, min(1, value / 100))).stroke(tint, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                Text("\(Int(limit.pct))%").font(.system(size: 13, weight: .bold, design: .rounded)).monospacedDigit()
            }.frame(width: 54, height: 54)
            Text(limit.name).font(.system(size: 11, weight: .medium))
            Text(resets).font(.system(size: 9)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .onAppear { shown = 0; withAnimation(.spring(duration: 1.1, bounce: 0.25).delay(0.15)) { shown = limit.pct } }
        .onChange(of: limit.pct) { _, n in withAnimation(.spring(duration: 0.8)) { shown = n } }
        .accessibilityElement(children: .combine)
    }
    private var resets: String {
        guard let r = limit.resets else { return " " }
        let m = Int(r.timeIntervalSinceNow / 60)
        if m <= 0 { return "just reset" }
        return m >= 1440 ? "resets in \(m / 1440)d \(m % 1440 / 60)h" : m >= 60 ? "resets in \(m / 60)h \(m % 60)m" : "resets in \(m)m"
    }
}

// MARK: devices

struct PhoneCard: View {
    @ObservedObject var store: Store
    @State private var over = false
    private func flag(_ k: String) -> Bool { store.phone[k] == "1" }
    private var detail: String {
        guard store.phoneConnected else { return "Not connected" }
        let link = ["usb": "USB", "wifi": "Wi-Fi", "tailscale": "Tailscale"][store.phone["link"] ?? ""] ?? ""
        guard let b = store.phone["battery"] else { return link }
        return "\(link) · \(b)%\(flag("charging") ? " ⚡︎" : "")"
    }
    var body: some View {
        let macSound = store.phone["sound"] != "phone", dark = flag("screen_off")
        Card {
            CardTitle(icon: "iphone", name: store.phoneName, detail: detail, on: store.phoneConnected)
            HStack(spacing: 7) {
                Tile(icon: flag("mirror") ? "stop.fill" : "rectangle.on.rectangle", label: flag("mirror") ? "Stop" : "Mirror", on: flag("mirror"),
                     busy: store.isRunning("phone", "mirror") || store.isRunning("phone", "stop")) { store.phoneDo(flag("mirror") ? "stop" : "mirror") }
                Tile(icon: macSound ? "laptopcomputer" : "iphone.radiowaves.left.and.right", label: macSound ? "Sound: Mac" : "Sound: Phone",
                     busy: store.isRunning("phone", "set")) { store.phoneDo("set", "sound", macSound ? "phone" : "mac") }
                Tile(icon: dark ? "moon.fill" : "sun.max", label: dark ? "Screen off" : "Screen on", on: dark,
                     busy: store.isRunning("phone", "set"), tint: .indigo) { store.phoneDo("set", "screen", dark ? "on" : "off") }
                Tile(icon: "camera.viewfinder", label: "Screenshot", busy: store.isRunning("phone", "screenshot")) { store.phoneDo("screenshot") }
            }
            HStack(spacing: 7) {
                Tile(icon: flag("record") ? "stop.fill" : "record.circle", label: flag("record") ? "Save" : "Record", on: flag("record"),
                     busy: store.isRunning("phone", "record") || store.isRunning("phone", "record-stop"), tint: .red) { store.phoneDo(flag("record") ? "record-stop" : "record") }
                Tile(icon: flag("camera") ? "video.slash" : "video", label: flag("camera") ? "Close cam" : "Back cam", on: flag("camera"),
                     busy: store.isRunning("phone", "camera") || store.isRunning("phone", "camera-stop")) { flag("camera") ? store.phoneDo("camera-stop") : store.phoneDo("camera", "back") }
                Tile(icon: "person.crop.square", label: "Front cam") { store.phoneDo("camera", "front") }
                if store.phoneConnected { Tile(icon: "square.and.arrow.up", label: "Send files", busy: store.isRunning("phone", "send") || store.isRunning("phone", "push")) { store.phoneDo("send") } }
                else { Tile(icon: "arrow.triangle.2.circlepath", label: "Reconnect", busy: store.isRunning("phone", "reconnect")) { store.phoneDo("reconnect") } }
            }
        }
        .overlay { if over { RoundedRectangle(cornerRadius: 12).fill(.ultraThinMaterial).overlay(Label("Drop to send to the phone", systemImage: "arrow.down.circle.fill").font(.system(size: 13, weight: .semibold))).transition(.opacity) } }
        .dropDestination(for: URL.self) { u, _ in store.sendToPhone(u.filter(\.isFileURL)); return true } isTargeted: { t in withAnimation { over = t } }
    }
}

struct LaptopCard: View {
    @ObservedObject var store: Store
    var body: some View {
        let on = store.laptop?.online == true
        Card {
            CardTitle(icon: "laptopcomputer", name: store.laptopName, detail: store.laptop == nil ? "Not found" : on ? "Online" : "Asleep or off", on: on)
            HStack(spacing: 7) {
                if on {
                    Tile(icon: "display", label: "Open screen", busy: store.isRunning("laptop", "screen")) { store.laptopDo("screen") }
                    Tile(icon: "moon.zzz", label: "Sleep…", busy: store.isRunning("laptop", "sleep")) { store.laptopDo("sleep") }
                    Tile(icon: "arrow.counterclockwise", label: "Restart…", busy: store.isRunning("laptop", "restart")) { store.laptopDo("restart") }
                    Tile(icon: "power", label: "Shut down…", busy: store.isRunning("laptop", "shutdown")) { store.laptopDo("shutdown") }
                } else { Tile(icon: "sunrise", label: "Wake", busy: store.isRunning("laptop", "wake")) { store.laptopDo("wake") } }
            }
        }
    }
}

struct Others: View {
    @ObservedObject var store: Store
    var body: some View {
        Card {
            HStack(spacing: 8) {
                Image(systemName: "network").frame(width: 18)
                Text("Tailscale").font(.system(size: 13, weight: .semibold))
                Pulse(on: store.tailscaleUp)
                Spacer()
                if store.tailscaleUp {
                    Menu("\(store.devices.filter(\.online).count) of \(store.devices.count) online") {
                        ForEach(store.devices) { d in
                            Menu((d.online ? "● " : "○ ") + d.name) {
                                Button("Copy IP Address") { store.deviceDo("copy", d) }
                                Button("Ping") { store.deviceDo("ping", d) }
                                Button("Send Files with Taildrop…") { store.deviceDo("send", d) }
                                if d.os == "windows" { Button("Remote Desktop") { store.deviceDo("rdp", d) } }
                                if d.os != "android" && d.os != "iOS" {
                                    Button("SSH") {
                                        let alias = store.settings["LAPTOP_SSH_HOST"] ?? ""
                                        let host = d.id == store.laptop?.id && !alias.isEmpty ? alias : d.ip
                                        if let u = URL(string: "ssh://\(host)") { NSWorkspace.shared.open(u) }
                                    }
                                }
                            }
                        }
                    }.menuStyle(.borderlessButton).fixedSize().font(.system(size: 11))
                } else {
                    Button("Open Tailscale") { NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Tailscale.app")) }.controlSize(.small)
                }
            }
        }
    }
}
