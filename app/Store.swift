import SwiftUI
import AppKit

/// Set by --selftest: no links, notices or phone alerts leave the app.
var testing = false

struct Session: Identifiable, Equatable {
    let id: String, name: String, status: String, cwd: String
    let host: String?   // the Claude app's own id for the chat
    let since: Date
    let colorIndex: Int
    var busy: Bool { status == "busy" }
    var needsYou: Bool { status == "waiting" }
    var color: Color { Sprite.palette[colorIndex % Sprite.palette.count] }
}
struct Limit: Identifiable { let id: String, name: String; let pct: Double; let resets: Date? }
struct Device: Identifiable { let id: String, name: String, os: String, ip: String; let online: Bool }

/// Everything the panel and the pet show. Reads Claude Code's local files, and the
/// helper scripts for the limits, phone and laptop.
final class Store: ObservableObject {
    static let home = FileManager.default.homeDirectoryForCurrentUser.path
    static let scripts = home + "/.local/share/sarathi/"
    static let config = home + "/.config/sarathi/config"

    @Published var sessions: [Session] = []
    @Published var limits: [Limit] = []
    @Published var limitsRead: Date?
    @Published var devices: [Device] = []
    @Published var tailscaleUp = false
    @Published var phone: [String: String] = [:]
    @Published var running: Set<String> = []
    var onEvent: ((String, Mood, (() -> Void)?) -> Void)?
    weak var life: Life?
    private var busySince: [String: Date] = [:]

    private var colors: [String: Int] = [:]
    private var firstRead = true
    private let slow = DispatchQueue(label: "sarathi.poll", attributes: .concurrent)
    private var pollingDevices = false
    private(set) var settings: [String: String] = [:]

    var busyCount: Int { sessions.filter(\.busy).count }
    var worried: Bool { limits.contains { $0.pct >= 80 } }
    var laptop: Device? {
        let m = (settings["LAPTOP_MATCH"] ?? "").lowercased()
        if m.isEmpty { return nil }
        return devices.first { $0.name.lowercased().contains(m) }
    }
    // The phone and laptop are optional. Their buttons show once the settings file has them.
    var hasPhone: Bool { ["PHONE_SERIAL", "PHONE_LAN_IP", "PHONE_TS_IP"].contains { !(settings[$0] ?? "").isEmpty } }
    var hasLaptop: Bool { !(settings["LAPTOP_MATCH"] ?? "").isEmpty }
    var phoneName: String { settings["PHONE_NAME"] ?? "Phone" }
    var laptopName: String { settings["LAPTOP_NAME"] ?? "Laptop" }
    var phoneConnected: Bool { phone["link"] != nil && phone["link"] != "none" }

    func start() {
        readSettings(); readSessions(); readLimits(); pollDevices(); refreshLimits()
        every(2) { [weak self] in self?.readSessions() }
        every(15) { [weak self] in self?.pollDevices(); self?.readLimits() }
        every(300) { [weak self] in self?.refreshLimits() }
    }
    private func every(_ s: Double, _ f: @escaping () -> Void) {
        let t = Timer(timeInterval: s, repeats: true) { _ in f() }
        t.tolerance = s * 0.2
        RunLoop.main.add(t, forMode: .common)
    }
    func refreshAll() { readSettings(); readSessions(); pollDevices(); refreshLimits() }

    // MARK: Claude

    func readSessions() {
        let dir = Store.home + "/.claude/sessions"
        var found: [Session] = []
        for f in (try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? [] where f.hasSuffix(".json") {
            guard let d = FileManager.default.contents(atPath: dir + "/" + f),
                  let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                  let pid = j["pid"] as? Int32 ?? (j["pid"] as? Int).map(Int32.init), Store.isClaude(pid),
                  let id = j["sessionId"] as? String else { continue }
            let cwd = j["cwd"] as? String ?? ""
            if cwd.hasSuffix("/.cache/claude-usage") { continue }  // our own limits check
            let name = (j["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? (cwd as NSString).lastPathComponent
            if colors[id] == nil { colors[id] = colors.count }
            let ms = (j["statusUpdatedAt"] as? Double) ?? 0
            found.append(Session(id: id, name: name, status: j["status"] as? String ?? "unknown", cwd: cwd,
                                 host: j["hostSessionId"] as? String,
                                 since: Date(timeIntervalSince1970: ms / 1000), colorIndex: colors[id]!))
        }
        found.sort { colors[$0.id]! < colors[$1.id]! }
        let old = Dictionary(sessions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        if found != sessions { sessions = found }
        if !firstRead {
            for s in found {
                guard let o = old[s.id], o.status != s.status else { continue }
                if s.busy { busySince[s.id] = Date() }
                let go = { [weak self] in _ = self?.jump(s) }
                if s.needsYou {
                    onEvent?("\(s.name) needs you", .alert, go); alertPhone("Claude needs you", s.name, tag: s.id)
                } else if o.busy && s.status == "idle" {
                    if life?.focusing == true { life?.holdBack(s.name); continue }
                    onEvent?("\(s.name) is done", .happy, go)
                    // Quick replies aren't worth a buzz in your pocket.
                    if Date().timeIntervalSince(busySince[s.id] ?? .distantPast) > 60 { alertPhone("Claude is done", s.name, tag: s.id) }
                }
            }
        }
        firstRead = false
    }

    /// Opens the chat in the Claude app, with the same link its own Dock menu uses.
    @discardableResult func jump(_ s: Session) -> URL? {
        if let h = s.host, h.wholeMatch(of: #/[A-Za-z0-9_-]+/#) != nil, let u = URL(string: "claude://code/continue?session=\(h)&source=desktop_action") { if !testing { NSWorkspace.shared.open(u) }; return u }
        if FileManager.default.fileExists(atPath: s.cwd) { NSWorkspace.shared.open(URL(fileURLWithPath: s.cwd)) }  // started in a terminal
        return nil
    }

    /// Shows a notification on the phone itself, over the adb link. Nothing goes through a server.
    func alertPhone(_ title: String, _ text: String, tag: String) {
        guard !testing, UserDefaults.standard.bool(forKey: "phoneAlerts") else { return }
        slow.async { _ = Store.sh(Store.scripts + "sarathi-phone.sh", ["alert", title, text, tag]) }
    }
    func alertMac(_ title: String, _ text: String) {
        guard !testing else { return }
        slow.async {
            _ = Store.sh("/usr/bin/osascript", ["-e", "on run argv", "-e", "display notification (item 2 of argv) with title (item 1 of argv)", "-e", "end run", title, text])
        }
    }

    /// A crash can leave a session file behind, so check the pid still belongs to Claude.
    static func isClaude(_ pid: Int32) -> Bool {
        var buf = [CChar](repeating: 0, count: 4096)
        return proc_pidpath(pid, &buf, 4096) > 0 && String(cString: buf).lowercased().contains("claude")
    }

    func readLimits() {
        guard let d = FileManager.default.contents(atPath: Store.home + "/.cache/claude-usage/latest.json"),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
        var out: [Limit] = []
        for (k, n) in [("five_hour", "5-hour"), ("seven_day", "Weekly"), ("seven_day_fable", "Fable")] {
            guard let w = j[k] as? [String: Any], var p = w["used_percentage"] as? Double else { continue }
            let r = (w["resets_at"] as? Double).map { Date(timeIntervalSince1970: $0) }
            if let r, r < Date() { p = 0 }
            out.append(Limit(id: k, name: n, pct: p, resets: r))
            alert(k, n, p, r)
        }
        limits = out
        limitsRead = (j["captured_at"] as? Double).map { Date(timeIntervalSince1970: $0) }
    }

    /// One notice per limit window.
    private func alert(_ key: String, _ name: String, _ pct: Double, _ resets: Date?) {
        let level = Double(settings["USAGE_ALERT_PERCENT"] ?? "80") ?? 80
        guard level > 0, pct >= level, let resets else { return }
        let dir = Store.home + "/.cache/sarathi", path = dir + "/alerted-" + key
        let stamp = String(Int(resets.timeIntervalSince1970))
        let seen = (try? String(contentsOfFile: path, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        if seen == stamp { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? stamp.write(toFile: path, atomically: true, encoding: .utf8)
        onEvent?("\(name) limit is at \(Int(pct))%", .alert, nil)
        alertMac("Claude \(name) limit at \(Int(pct))%", "Resets \(resets.formatted(.relative(presentation: .named))).")
    }

    func refreshLimits() {
        slow.async {
            _ = Store.sh(Store.scripts + "sarathi-usage.py", [])
            DispatchQueue.main.async { self.readLimits() }
        }
    }

    // MARK: devices

    func readSettings() {
        var out: [String: String] = [:]
        for l in ((try? String(contentsOfFile: Store.config, encoding: .utf8)) ?? "").split(separator: "\n") {
            guard let m = String(l).firstMatch(of: #/^([A-Z_]+)="([^"]*)"/#) else { continue }
            out[String(m.1)] = String(m.2)
        }
        settings = out
    }

    func pollDevices() {
        if pollingDevices { return }
        pollingDevices = true
        slow.async {
            let ts = ["/usr/local/bin/tailscale", "/opt/homebrew/bin/tailscale", "/Applications/Tailscale.app/Contents/MacOS/Tailscale"]
                .first { FileManager.default.isExecutableFile(atPath: $0) }
            var up = false, list: [Device] = []
            if let ts, let d = Store.sh(ts, ["status", "--json"]).out.data(using: .utf8),
               let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                up = j["BackendState"] as? String == "Running"
                for p in ((j["Peer"] as? [String: [String: Any]]) ?? [:]).values {
                    list.append(Device(id: p["ID"] as? String ?? UUID().uuidString, name: p["HostName"] as? String ?? "Device",
                                       os: p["OS"] as? String ?? "", ip: (p["TailscaleIPs"] as? [String])?.first ?? "",
                                       online: p["Online"] as? Bool ?? false))
                }
            }
            list.sort { ($0.online ? 0 : 1, $0.name.lowercased()) < ($1.online ? 0 : 1, $1.name.lowercased()) }
            var ph: [String: String] = [:]
            if self.hasPhone { for l in Store.sh(Store.scripts + "sarathi-phone.sh", ["status"]).out.split(separator: "\n") {
                let kv = l.split(separator: "=", maxSplits: 1).map(String.init)
                if kv.count == 2 { ph[kv[0]] = kv[1] }
            } }
            DispatchQueue.main.async {
                self.pollingDevices = false
                withAnimation(.spring(duration: 0.4)) { self.tailscaleUp = up; self.devices = list; self.phone = ph }
            }
        }
    }

    // MARK: actions

    func phoneDo(_ args: String...) { run("sarathi-phone.sh", args) }
    func laptopDo(_ args: String...) { run("sarathi-laptop.sh", args) }
    func deviceDo(_ verb: String, _ d: Device) { run("sarathi-action.sh", [verb, d.ip, d.name]) }
    func sendToPhone(_ files: [URL]) {
        onEvent?("Sending \(files.count == 1 ? files[0].lastPathComponent : "\(files.count) files") to the phone", .happy, nil)
        run("sarathi-phone.sh", ["push"] + files.map(\.path))
    }

    private func run(_ script: String, _ args: [String]) {
        let key = script + (args.first ?? "")
        if running.contains(key) { return }
        running.insert(key)
        slow.async {
            _ = Store.sh(Store.scripts + script, args)
            DispatchQueue.main.async { self.running.remove(key); self.pollDevices() }
        }
    }
    func isRunning(_ script: String, _ verb: String) -> Bool { running.contains("sarathi-\(script).sh" + verb) }

    static func sh(_ path: String, _ args: [String]) -> (code: Int32, out: String) {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: path); p.arguments = args
        p.standardOutput = pipe; p.standardError = FileHandle.nullDevice; p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return (-1, "") }
        let d = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(data: d, encoding: .utf8) ?? "")
    }
}
