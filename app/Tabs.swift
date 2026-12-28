import SwiftUI
import AppKit

struct AskBar: View {
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            HStack { Image(systemName: "sparkles"); Text("Ask Sarathi, or say what to do"); Spacer(); Text(CommandBox.shortcut).foregroundStyle(.secondary) }
                .font(.system(size: 12)).padding(.horizontal, 11).padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(hover ? 0.12 : 0.07)))
        }.buttonStyle(Squash()).onHover { hover = $0 }
    }
}

struct FocusTab: View {
    @ObservedObject var life: Life
    @State private var task = ""
    @State private var todo = ""
    @State private var hide = ""
    var body: some View {
        Card {
            HStack(spacing: 14) {
                ZStack {
                    Circle().stroke(Color.primary.opacity(0.09), lineWidth: 7)
                    Circle().trim(from: 0, to: life.progress).stroke(life.s.phase == .rest ? Color.green : Sprite.palette[0], style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90)).animation(.linear(duration: 1), value: life.progress)
                    VStack(spacing: 0) {
                        Text(life.s.phase == .off ? "\(life.today)" : life.clock).font(.system(size: 19, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                        Text(life.s.phase == .off ? "min today" : life.s.phase == .rest ? "break" : "focus").font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                }.frame(width: 84, height: 84)
                VStack(alignment: .leading, spacing: 7) {
                    if life.s.phase == .off {
                        TextField("What are you working on?", text: $task).textFieldStyle(.roundedBorder).font(.system(size: 12)).onSubmit { life.focus(25, task) }
                        HStack(spacing: 6) { ForEach([15, 25, 50], id: \.self) { m in Tile(icon: m == 15 ? "hare" : m == 25 ? "timer" : "tortoise", label: "\(m) min") { life.focus(m, task) } } }
                    } else {
                        Text(life.s.phase == .rest ? "Stretch, drink some water" : life.s.task.isEmpty ? "Focusing" : life.s.task).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                        HStack(spacing: 6) { Tile(icon: "plus", label: "5 min") { life.extend(5) }; Tile(icon: "stop.fill", label: "Stop") { life.stop() } }
                    }
                }
            }
            let w = life.week, top = max(30, w.map(\.1).max() ?? 0)
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(Array(w.enumerated()), id: \.offset) { i, d in
                    VStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 3).fill(i == 6 ? Sprite.palette[0] : Color.primary.opacity(0.18)).frame(height: max(3, 26 * Double(d.1) / Double(top)))
                        Text(d.0).font(.system(size: 9)).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity).help("\(d.1) min")
                }
                Text(life.streak > 0 ? "🔥 \(life.streak) day\(life.streak == 1 ? "" : "s")" : "Start a streak").font(.system(size: 11, weight: .medium)).frame(width: 84)
            }.frame(height: 42, alignment: .bottom)
        }
        Card {
            HStack { Text("To-dos").font(.system(size: 13, weight: .semibold)); Spacer()
                if life.s.todos.contains(where: \.done) { Button("Clear done") { withAnimation { life.clearDone() } }.buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(.secondary) } }
            TextField("Add something", text: $todo).textFieldStyle(.roundedBorder).font(.system(size: 12))
                .onSubmit { let t = todo.trimmingCharacters(in: .whitespaces); if !t.isEmpty { withAnimation(.spring(duration: 0.3)) { life.add(t) }; todo = "" } }
            ScrollView {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(life.s.todos) { t in
                        HStack(spacing: 7) {
                            Button { withAnimation(.spring(duration: 0.3, bounce: 0.5)) { life.toggle(t) } } label: {
                                Image(systemName: t.done ? "checkmark.circle.fill" : "circle").foregroundStyle(t.done ? .green : .secondary) }.buttonStyle(.plain).accessibilityLabel(t.done ? "Mark not done" : "Mark done")
                            Text(t.text).font(.system(size: 12)).strikethrough(t.done).foregroundStyle(t.done ? .secondary : .primary).lineLimit(1)
                            Spacer()
                            if !t.done { Mini("timer", "Focus on this") { life.focus(25, t.text) } }
                            Mini("xmark", "Delete") { withAnimation { life.remove(t) } }
                        }
                    }
                    ForEach(life.s.reminders.sorted { $0.at < $1.at }) { r in
                        HStack(spacing: 7) {
                            Image(systemName: "bell").foregroundStyle(.orange)
                            Text(r.text).font(.system(size: 12)).lineLimit(1); Spacer()
                            Text(r.at.formatted(date: Calendar.current.isDateInToday(r.at) ? .omitted : .abbreviated, time: .shortened)).font(.system(size: 11)).foregroundStyle(.secondary)
                            Mini("xmark", "Cancel reminder") { life.cancel(r) }
                        }
                    }
                }
            }.frame(height: min(132, Double(life.s.todos.count + life.s.reminders.count) * 23))
        }
        Card {
            Text("Hide these apps while I focus").font(.system(size: 12, weight: .semibold))
            TextField("Roblox, Instagram", text: $hide).textFieldStyle(.roundedBorder).font(.system(size: 11)).onSubmit { life.setHide(hide) }
        }.onAppear { hide = life.s.hide.joined(separator: ", ") }.onDisappear { life.setHide(hide) }
    }
}

struct StyleTab: View {
    @ObservedObject var style = Style.shared
    @AppStorage("petVisible") var petVisible = true
    @AppStorage("petWalks") var petWalks = true
    @AppStorage("phoneAlerts") var phoneAlerts = true
    let trick: (String) -> Void
    private let grid = Array(repeating: GridItem(.flexible(), spacing: 7), count: 3)
    var body: some View {
        Card {
            Text("Outfit").font(.system(size: 13, weight: .semibold))
            LazyVGrid(columns: grid, spacing: 7) {
                ForEach(Outfit.allCases) { o in
                    Button { withAnimation(.spring(duration: 0.3)) { style.outfit = o } } label: {
                        VStack(spacing: 0) {
                            Canvas { c, s in Sprite.draw(&c, Sprite.pixels(.stand, t: 1, color: style.tint, outfit: o.worn), at: CGPoint(x: s.width / 2 - 19, y: 3), scale: 2.4) }.frame(height: 39)
                            Text(o.label).font(.system(size: 10, weight: .medium))
                        }.padding(.vertical, 5).frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: 9).fill(style.outfit == o ? style.tint.opacity(0.28) : Color.primary.opacity(0.06)))
                    }.buttonStyle(Squash())
                }
            }
            HStack(spacing: 9) {
                ForEach(Sprite.palette.indices, id: \.self) { i in
                    Button { style.color = i } label: {
                        Circle().fill(Sprite.palette[i]).frame(width: 20, height: 20).overlay(Circle().stroke(Color.primary, lineWidth: style.color == i ? 2 : 0).padding(-3))
                    }.buttonStyle(.plain).accessibilityLabel("Color \(i + 1)")
                }
                Spacer()
                Picker("Size", selection: $style.scale) { Text("S").tag(2.8); Text("M").tag(3.6); Text("L").tag(4.6) }.pickerStyle(.segmented).labelsHidden().frame(width: 96)
            }
        }
        Card {
            Text("Tricks").font(.system(size: 13, weight: .semibold))
            HStack(spacing: 7) {
                Tile(icon: "music.note", label: "Dance") { trick("dance") }
                Tile(icon: "circle.grid.2x1.fill", label: "Juggle") { trick("juggle") }
                Tile(icon: "cursorarrow.motionlines", label: "Chase me") { trick("chase") }
                Tile(icon: "figure.fall", label: "Trip") { trick("trip") }
            }
        }
        Card {
            Toggle("Helper on screen", isOn: $petVisible)
            Toggle("Float around", isOn: $petWalks)
            Toggle("Alert my phone when a chat finishes or needs me", isOn: $phoneAlerts)
        }.toggleStyle(.switch).controlSize(.mini).font(.system(size: 12))
    }
}

struct WebCard: View {
    @AppStorage("webAnswers") var on = true
    @AppStorage("braveKeySaved") var saved = false
    @State private var key = ""
    @State private var failed = false
    var body: some View {
        Card {
            Toggle("Look up questions online", isOn: $on).toggleStyle(.switch).controlSize(.mini)
            Text("General questions and news go to Wikipedia and Wikidata. Turn this off to keep every question on this Mac.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if on {
                if saved { HStack { Text("Also searching the whole web with Brave."); Spacer(); Button("Remove key") { Web.save("") } } }
                else {
                    HStack { SecureField("Brave Search key (optional)", text: $key).textFieldStyle(.roundedBorder); Button("Save") { failed = !Web.save(key.trimmingCharacters(in: .whitespacesAndNewlines)); key = "" }.disabled(key.isEmpty) }
                    Text(failed ? "The Keychain didn't save it. Please try again." : "Searches the whole web. Brave may charge you if you go past its free monthly credit.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }.font(.system(size: 11)).controlSize(.small)
    }
}

/// Pilot mode: off until you switch it on, with the optional key for a bigger AI.
struct PilotCard: View {
    @AppStorage("pilot") var on = false
    @AppStorage("pilotKeySaved") var saved = false
    @AppStorage("pilotModel") var model = ""
    @State private var key = ""
    @State private var failed = false
    @State private var allowed = Pilot.allowed
    var body: some View {
        Card {
            Toggle("Pilot mode: press buttons in my apps", isOn: $on).toggleStyle(.switch).controlSize(.mini).onChange(of: on) { if on, !Pilot.allowed { Pilot.askPermission() } }
            if on {
                if !allowed { HStack { Text("Switch on SARATHI under Accessibility to let it work.").fixedSize(horizontal: false, vertical: true); Spacer(); Button("Open") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!) } } }
                Text("Say: open Calculator and add 12 and 30. I ask before sending, buying or deleting. Esc twice, or moving the mouse, stops me.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if saved {
                    HStack { Text("Harder jobs use OpenRouter."); Spacer(); Button("Remove key") { PilotAI.save("") } }
                    TextField("Model (openrouter/free)", text: $model).textFieldStyle(.roundedBorder)
                } else {
                    HStack { SecureField("OpenRouter key (optional)", text: $key).textFieldStyle(.roundedBorder); Button("Save") { failed = !PilotAI.save(key.trimmingCharacters(in: .whitespacesAndNewlines)); key = "" }.disabled(key.isEmpty) }
                }
                Text(failed ? "The Keychain didn't save it. Please try again." : saved ? "For those jobs, the words in the window I'm using go to OpenRouter and the AI it picks." : "Adds a bigger online AI for harder jobs. The words in the window I'm using would then go online.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }.font(.system(size: 11)).controlSize(.small).onAppear { allowed = Pilot.allowed }
            .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in if on { allowed = Pilot.allowed } }
    }
}

struct TalkCard: View {
    @AppStorage("talks") var talks = false
    @AppStorage("listens") var listens = false
    @AppStorage("keepsChats") var keeps = true
    @AppStorage("voiceWho") var who = 0
    @ObservedObject var pack = Pack.shared
    @ObservedObject var owner = Owner.shared
    var body: some View {
        Card {
            Toggle("Answer out loud", isOn: $talks).toggleStyle(.switch).controlSize(.mini).onChange(of: talks) { if !talks { Voice.stop() } }
            if Pack.ready { Picker("Voice", selection: $who) { ForEach(0..<Voice.names.count, id: \.self) { Text(Voice.names[$0]).tag($0) } }.onChange(of: who) { Voice.say("Hi, I'm \(Voice.names[who]). This is how I sound.") } }
            else {
                HStack { Text(pack.note.isEmpty ? "Get a natural voice, and better hearing for my name. It runs on this Mac, with no internet." : pack.note).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true); Spacer(); Button(pack.busy ? "Getting it…" : "Get, 123 MB") { pack.get { if $0 { Voice.say("Hi, I'm Sarathi. This is my new voice.") } } }.disabled(pack.busy) }
            }
            Toggle("Listen for “Sarathi” or “Hey Sarathi”", isOn: Binding(get: { listens }, set: { Ear.shared.set($0) })).toggleStyle(.switch).controlSize(.mini)
            if listens { Text("The microphone stays on while this is on. Your Mac does the listening, so no sound is saved or sent.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            if listens, Pack.ready {
                HStack {
                    Text(pack.busy ? pack.note : owner.note != "" ? owner.note : owner.known ? "Answers only your voice. Use the microphone button for anyone else." : "Answers anyone who says the name.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true); Spacer()
                    if owner.note != "" { Button("Cancel") { Ear.shared.stopLearning() } } else if owner.known { Button("Forget my voice") { owner.forget() } } else { Button("Learn my voice") { pack.get { if $0 { Ear.shared.learn() } } }.disabled(pack.busy) }
                }
            }
            Toggle("Remember our chats", isOn: $keeps).toggleStyle(.switch).controlSize(.mini).help("Kept only on this Mac. To delete them, say: forget our chats")
        }.font(.system(size: 11)).controlSize(.small)
    }
}
