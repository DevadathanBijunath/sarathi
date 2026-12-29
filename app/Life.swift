import SwiftUI
import AppKit

/// Outfit, colour and size of the helper.
enum Outfit: String, CaseIterable, Identifiable {
    case auto, none, santa, party, wizard, crown, cap, shades, scarf
    var id: String { rawValue }
    var label: String { ["auto": "Seasonal", "none": "None", "santa": "Santa", "party": "Party", "wizard": "Wizard", "crown": "Crown",
                         "cap": "Cap", "shades": "Shades", "scarf": "Scarf"][rawValue]! }
    static func seasonal(_ d: Date = Date()) -> Outfit {
        let c = Calendar.current.dateComponents([.month, .day], from: d)
        switch (c.month!, c.day!) {
        case (12, 31), (1, 1): return .party
        case (12, _): return .santa
        case (1, _), (2, _): return .scarf
        case (10, 20...): return .wizard
        case (4...6, _): return .shades
        default: return .none
        }
    }
    var worn: Outfit { self == .auto ? Outfit.seasonal() : self }
}

final class Style: ObservableObject {
    static let shared = Style()
    private let d = UserDefaults.standard
    @Published var outfit: Outfit { didSet { d.set(outfit.rawValue, forKey: "outfit") } }
    @Published var color: Int { didSet { d.set(color, forKey: "color") } }
    @Published var scale: Double { didSet { d.set(scale, forKey: "scale") } }
    init() {
        outfit = Outfit(rawValue: d.string(forKey: "outfit") ?? "") ?? .auto
        color = d.integer(forKey: "color")
        scale = d.object(forKey: "scale") as? Double ?? 3.6
    }
    var tint: Color { Sprite.palette[color % Sprite.palette.count] }
}

struct Todo: Codable, Identifiable, Equatable { var id = UUID(); var text: String; var done = false }
struct Reminder: Codable, Identifiable { var id = UUID(); var text: String; var at: Date }

/// Focus timer, to-dos, reminders and the daily focus log. Kept in the app's preferences.
final class Life: ObservableObject {
    enum Phase: String, Codable { case off, focus, rest }
    struct Saved: Codable {
        var phase = Phase.off, ends = Date(), length = 25, task = ""
        var todos: [Todo] = [], reminders: [Reminder] = [], log: [String: Int] = [:]
        var memories: [String]?, routines: [String: String]?, city: String?, daily: [Daily]?   // optional, so older saves still open
        var hide = ["Roblox", "Instagram", "TV", "Games", "Chess", "News", "Discord"]
    }
    @Published private(set) var s: Saved { didSet { save() } }
    @Published private(set) var now = Date()
    private(set) var missed: [String] = []
    private let prefs: UserDefaults
    var say: ((String, Mood) -> Void)?
    var notify: ((String, String) -> Void)?   // Mac notice, plus the phone when that is on

    init(prefs: UserDefaults = .standard) {
        self.prefs = prefs
        s = prefs.data(forKey: "life").flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } ?? Saved()
    }
    func remember(_ t: String) { s.memories = (s.memories ?? []).filter { $0.caseInsensitiveCompare(t) != .orderedSame }.suffix(199) + [t] }
    func forget(_ l: [String]) { s.memories = (s.memories ?? []).filter { !l.contains($0) } }
    func routine(_ n: String, _ steps: String?) { var r = s.routines ?? [:]; r[n] = steps; s.routines = r }
    func daily(_ l: [Daily]) { s.daily = l }
    var run: ((String) -> Bool)?   // does a daily job, or says false when it has to wait
    func live(in c: String) { s.city = c }
    private func save() { prefs.set(try? JSONEncoder().encode(s), forKey: "life") }

    var focusing: Bool { s.phase == .focus }
    var left: Int { max(0, Int(s.ends.timeIntervalSince(now).rounded(.up))) }
    var clock: String { String(format: "%d:%02d", left / 60, left % 60) }
    var progress: Double { s.phase == .off ? 0 : 1 - Double(left) / Double(max(1, s.length * 60)) }

    func start() {
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] n in
            guard let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            self?.guardAgainst(a)
        }
    }

    func tick(_ date: Date = Date()) {
        AppTime.tick()
        let due = s.reminders.filter { $0.at <= date }
        if !due.isEmpty {
            s.reminders.removeAll { r in due.contains { $0.id == r.id } }
            for r in due { say?("Reminder: \(r.text)", .alert); notify?("Reminder", r.text) }
        }
        for (i, j) in (s.daily ?? []).enumerated() where j.due(date) {
            let isNote = j.job.range(of: "(?i)^remind me (?:to |about )?", options: .regularExpression)
            if let r = isNote { let x = String(j.job[r.upperBound...]); say?("Reminder: \(x)", .alert); notify?("Reminder", x) } else if run?(j.job) != true { continue }
            s.daily![i].last = Daily.stamp(date); break
        }
        guard s.phase != .off else { return }
        now = date
        guard date >= s.ends else { return }
        if s.phase == .focus {
            // Woke up long after it should have ended: count the time, skip the party.
            log(s.length)
            let rest = s.length >= 45 ? 10 : 5
            let news = missed.isEmpty ? "" : " Meanwhile, finished: \(missed.joined(separator: ", "))."
            missed = []
            let late = date.timeIntervalSince(s.ends) > 600
            shortcut(on: false)
            if late { s.phase = .off; return }
            NSSound(named: "Glass")?.play()
            say?("\(s.length) minutes done! Take \(rest).\(news)", .dance)
            notify?("Focus finished", "\(s.length) minutes\(s.task.isEmpty ? "" : " on \(s.task)"). Take a \(rest)-minute break.\(news)")
            s.phase = .rest; s.length = rest; s.ends = date.addingTimeInterval(Double(rest * 60))
        } else {
            s.phase = .off; s.length = 25
            say?("Break's over. Ready for another round?", .happy)
            notify?("Break's over", "Ready for another round?")
        }
    }

    func focus(_ minutes: Int, _ task: String = "") {
        if focusing { log(elapsed) }
        now = Date()
        s.length = min(max(minutes, 1), 240); s.task = task; s.ends = now.addingTimeInterval(Double(s.length * 60)); s.phase = .focus
        missed = []
        shortcut(on: true)
        say?(task.isEmpty ? "Focus time. \(s.length) minutes, let's go." : "\(s.length) minutes on \(task). Let's go.", .happy)
        if let a = NSWorkspace.shared.frontmostApplication { guardAgainst(a) }
    }
    func rest(_ minutes: Int) { if focusing { stop() }; now = Date(); s.length = min(max(minutes, 1), 60); s.ends = now.addingTimeInterval(Double(s.length * 60)); s.phase = .rest }
    func extend(_ minutes: Int) { guard s.phase != .off else { return }; s.length += minutes; s.ends += Double(minutes * 60) }
    func stop() {
        if focusing { log(elapsed); shortcut(on: false) }
        s.phase = .off; s.length = 25
        if !missed.isEmpty { say?("Finished while you focused: \(missed.joined(separator: ", "))", .happy); missed = [] }
    }
    private var elapsed: Int { max(0, s.length - Int((s.ends.timeIntervalSinceNow / 60).rounded(.up))) }
    /// While focusing, "session finished" news waits for the break.
    func holdBack(_ name: String) { if !missed.contains(name) { missed.append(name) } }

    // Distracting apps are hidden, never quit, so nothing in them is lost.
    private func guardAgainst(_ a: NSRunningApplication) {
        guard !testing, focusing, let n = a.localizedName, s.hide.contains(where: { $0.caseInsensitiveCompare(n) == .orderedSame }) else { return }
        say?("\(n) can wait. \(max(1, left / 60)) min to go!", .alert)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in if self?.focusing == true { a.hide() } }
    }
    func setHide(_ text: String) { s.hide = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }

    /// macOS lets only Shortcuts switch Do Not Disturb. If shortcuts with these names exist, they run.
    private func shortcut(on: Bool) {
        guard prefs == .standard else { return }
        let name = on ? "Focus On" : "Focus Off"
        DispatchQueue.global().async {
            if Store.sh("/usr/bin/shortcuts", ["list"]).out.split(separator: "\n").contains(Substring(name)) { _ = Store.sh("/usr/bin/shortcuts", ["run", name]) }
        }
    }

    // log
    static func key(_ d: Date) -> String { let c = Calendar.current.dateComponents([.year, .month, .day], from: d); return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!) }
    private func log(_ m: Int) { if m > 0 { s.log[Life.key(Date()), default: 0] += m } }
    var today: Int { s.log[Life.key(Date())] ?? 0 }
    var week: [(String, Int)] {
        (0..<7).reversed().map { i in
            let d = Calendar.current.date(byAdding: .day, value: -i, to: Date())!
            return (d.formatted(.dateTime.weekday(.narrow)), s.log[Life.key(d)] ?? 0)
        }
    }
    var streak: Int {
        var n = 0, d = Date()
        if today == 0 { d = Calendar.current.date(byAdding: .day, value: -1, to: d)! }
        while (s.log[Life.key(d)] ?? 0) > 0 { n += 1; d = Calendar.current.date(byAdding: .day, value: -1, to: d)! }
        return n
    }

    // to-dos and reminders
    func add(_ t: String) { s.todos.append(Todo(text: t)) }
    func toggle(_ t: Todo) { guard let i = s.todos.firstIndex(where: { $0.id == t.id }) else { return }; s.todos[i].done.toggle(); if s.todos[i].done { say?("Nice, that's done!", .happy) } }
    func remove(_ t: Todo) { s.todos.removeAll { $0.id == t.id } }
    func clearDone() { s.todos.removeAll(where: \.done) }
    func remind(_ t: String, at d: Date) { s.reminders.append(Reminder(text: t, at: d)) }
    func cancel(_ r: Reminder) { s.reminders.removeAll { $0.id == r.id } }
}
