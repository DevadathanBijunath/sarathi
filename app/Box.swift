import SwiftUI
import AppKit
import Carbon.HIToolbox

// MARK: the box

final class KeyPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
}

final class CommandBox {
    static let shortcut = "⌃⌥C"
    private let panel: KeyPanel
    private var hot: EventHotKeyRef?
    init(_ brain: Brain) {
        panel = KeyPanel(contentRect: CGRect(x: 0, y: 0, width: 560, height: 440), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isOpaque = false; panel.backgroundColor = .clear; panel.level = .floating; panel.hidesOnDeactivate = false; panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: BoxView(brain: brain) { [weak self] in self?.panel.orderOut(nil) })
        NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in self?.panel.orderOut(nil) }
    }
    var view: NSView? { panel.contentView }
    var isOpen: Bool { panel.isVisible }
    func toggle() {
        if panel.isVisible { panel.orderOut(nil); return }
        let a = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main ?? NSScreen.screens[0]).visibleFrame
        panel.setFrameOrigin(CGPoint(x: a.midX - 280, y: a.maxY - a.height * 0.18 - 440))
        panel.makeKeyAndOrderFront(nil)
        AppleAI.warmUp()
        NotificationCenter.default.post(name: .boxOpened, object: nil)
    }
    /// A system-wide shortcut. This API needs no accessibility permission.
    func registerShortcut() -> Bool {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, me in
            Unmanaged<CommandBox>.fromOpaque(me!).takeUnretainedValue().toggle(); return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        return RegisterEventHotKey(UInt32(kVK_ANSI_C), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x54434C44, id: 1), GetApplicationEventTarget(), 0, &hot) == noErr
    }
}
extension Notification.Name { static let boxOpened = Notification.Name("sarathi.box") }

struct BoxView: View {
    @ObservedObject var brain: Brain
    @ObservedObject var style = Style.shared
    let close: () -> Void
    @State private var text = ""
    @FocusState private var typing: Bool
    private var chips: [String] { ["focus 25", "todo ", "remind me in 20 min to ", "play lofi", "my list", "dance", "help"] }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                TimelineView(.periodic(from: .now, by: 0.125)) { tl in
                    Canvas { c, _ in
                        let t = (tl.date.timeIntervalSinceReferenceDate * 8).rounded(.down) / 8
                        Sprite.draw(&c, Sprite.pixels(brain.thinking ? .work : .stand, t: t, color: style.tint, outfit: style.outfit.worn), at: CGPoint(x: 1, y: 4), scale: 2.1)
                    }
                }.frame(width: 36, height: 40)
                TextField(brain.hearing.map { $0.isEmpty ? "Listening…" : $0 } ?? "Ask Sarathi, or say what to do", text: $text).textFieldStyle(.plain).font(.system(size: 19)).focused($typing)
                    .onSubmit { brain.submit(text); text = "" }.onExitCommand(perform: close)
                Mini(brain.hearing == nil ? "mic" : "waveform", brain.hearing == nil ? "Talk to me" : "Stop listening") { typing = true; Ear.shared.tap() }
            }.padding(.horizontal, 14).padding(.vertical, 10)
            Divider().opacity(0.5)
            if !brain.lines.isEmpty {
                ScrollViewReader { sv in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(brain.lines.filter { !$0.text.isEmpty }) { l in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(l.text).textSelection(.enabled)
                                    ForEach(Array(l.links.enumerated()), id: \.offset) { _, n in
                                        if let u = URL(string: n.url), ["http", "https"].contains(u.scheme?.lowercased() ?? "") { Link(destination: u) { Label("\(n.title), \(u.host() ?? "")", systemImage: "link").lineLimit(1) }.font(.system(size: 11)).help(n.url) }
                                    }
                                }.font(.system(size: 13))
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(l.me ? style.tint.opacity(0.25) : Color.primary.opacity(0.07)))
                                    .frame(maxWidth: .infinity, alignment: l.me ? .trailing : .leading).id(l.id)
                            }
                            if brain.thinking { Text(brain.pilot?.running == true ? "Working in your apps… Esc twice stops me" : brain.looking ? "Looking it up online…" : "Thinking… (free, on this Mac)").font(.system(size: 12)).foregroundStyle(.secondary) }
                        }.padding(12)
                    }.frame(maxHeight: 280).fixedSize(horizontal: false, vertical: brain.lines.count < 5)
                        .onChange(of: brain.lines.count) { if let i = brain.lines.last?.id { withAnimation { sv.scrollTo(i, anchor: .bottom) } } }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(chips, id: \.self) { c in
                        Button(c.trimmingCharacters(in: .whitespaces) + (c.hasSuffix(" ") ? "…" : "")) { if c.hasSuffix(" ") { text = c; typing = true } else { brain.submit(c) } }
                            .buttonStyle(.plain).font(.system(size: 11, weight: .medium)).padding(.horizontal, 9).padding(.vertical, 4)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                    }
                }.padding(.horizontal, 12)
            }.padding(.vertical, 8)
        }
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(nsColor: .windowBackgroundColor)).overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.primary.opacity(0.14))))
        .frame(width: 536).padding(12).frame(maxHeight: .infinity, alignment: .top)
        .onAppear { typing = true }.onReceive(NotificationCenter.default.publisher(for: .boxOpened)) { _ in typing = true }
    }
}
