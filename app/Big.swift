import SwiftUI
import CryptoKit

/// The bigger AI: a free, open one that runs on this Mac and answers questions better than Apple's.
/// It needs a download and a good amount of memory. So it only starts when the Mac has room, it closes
/// itself a few minutes after your last question, and Apple's AI answers whenever it isn't ready.
final class Big: ObservableObject {
    static let shared = Big()
    struct Part { let url: String, sha: String, name: String, size: Int64 }
    static let engine = Part(url: "https://github.com/ggml-org/llama.cpp/releases/download/b13729/llama-b13729-bin-macos-arm64.tar.gz", sha: "3b8458cfc42f940fd9d13c442674900f20f5c143701e153ab706698689225bbf", name: "engine.tgz", size: 17924220)
    static let brain = Part(url: "https://huggingface.co/unsloth/gemma-4-E2B-it-qat-GGUF/resolve/main/gemma-4-E2B-it-qat-UD-Q4_K_XL.gguf", sha: "e531007218dfab990486a5de7676a6932d6ea8dea233d1f698d7c21cf8a16889", name: "brain.gguf", size: 2620370976)
    static var dir = ProcessInfo.processInfo.environment["BIGAI"].map { URL(fileURLWithPath: $0) } ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support/SARATHI/ai")
    static var file: String { dir.path + "/" + brain.name }
    static var server: String { dir.path + "/engine/llama-server" }
    static var ready: Bool { FileManager.default.fileExists(atPath: file) && FileManager.default.isExecutableFile(atPath: server) }
    static var fits: Bool { ProcessInfo.processInfo.physicalMemory >= 8_000_000_000 }
    static var on: Bool { get { UserDefaults.standard.object(forKey: "bigAI") as? Bool ?? true } set { UserDefaults.standard.set(newValue, forKey: "bigAI"); if !newValue { shared.stop() } } }
    static var sizeText: String { String(format: "%.1f GB", Double(engine.size + brain.size) / 1e9) }

    @Published var note = ""
    @Published var busy = false
    struct Trouble: Error { let why: String }

    // MARK: getting it

    private var getting: Process?
    func get(_ done: @escaping (Bool) -> Void = { _ in }) {
        if busy { return }; if Big.ready { done(true); return }; busy = true; note = "Starting the download…"
        Task.detached { [self] in
            var why = ""
            do {
                let fm = FileManager.default; try fm.createDirectory(at: Big.dir, withIntermediateDirectories: true)
                let free = (try? Big.dir.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? 0
                guard free > Big.brain.size + 2_000_000_000 else { throw Trouble(why: "There isn't enough free space on the disk. It needs about \(Int((Double(Big.brain.size) + 2e9) / 1e9) + 1) GB free.") }
                if !fm.isExecutableFile(atPath: Big.server) {
                    let z = try await fetch(Big.engine), tmp = Big.dir.appending(path: "engine.new"); try? fm.removeItem(at: tmp); try fm.createDirectory(at: tmp, withIntermediateDirectories: true); defer { try? fm.removeItem(at: tmp); try? fm.removeItem(atPath: z) }
                    let t = Process(); t.executableURL = URL(fileURLWithPath: "/usr/bin/tar"); t.arguments = ["-xzf", z, "-C", tmp.path, "--strip-components", "1"]; try t.run(); t.waitUntilExit()
                    guard t.terminationStatus == 0 else { throw Trouble(why: "I couldn't unpack the AI's engine.") }
                    let home = Big.dir.appending(path: "engine"); try? fm.removeItem(at: home); try fm.moveItem(at: tmp, to: home)
                }
                if !fm.fileExists(atPath: Big.file) { _ = try await fetch(Big.brain) }
            } catch { why = (error as? Trouble)?.why ?? "The download didn't finish. Press Get again to carry on from where it stopped." }
            await MainActor.run { [why] in busy = false; note = why; done(why.isEmpty) }
        }
    }
    func cancel() { getting?.terminate() }
    /// Carries on from where it stopped, and only keeps a file that is exactly the one this version was tested with.
    private func fetch(_ p: Part) async throws -> String {
        let part = Big.dir.path + "/" + p.name + ".part", end = Big.dir.path + "/" + p.name
        func got() -> Int64 { ((try? FileManager.default.attributesOfItem(atPath: part))?[.size] as? NSNumber)?.int64Value ?? 0 }
        if got() > p.size { try? FileManager.default.removeItem(atPath: part) }
        if got() < p.size {
            let c = Process(); c.executableURL = URL(fileURLWithPath: "/usr/bin/curl"); c.arguments = ["-fsSL", "--proto", "=https", "--proto-redir", "=https", "-C", "-", "--retry", "5", "-o", part, p.url]; try c.run(); getting = c
            while c.isRunning { try await Task.sleep(for: .milliseconds(500)); let n = Int(Double(got()) / Double(p.size) * 100); await MainActor.run { note = "Getting the better AI, \(n)%" } }
            guard c.terminationStatus == 0 else { throw Trouble(why: "The download stopped. Press Get again to carry on from there.") }
        }
        await MainActor.run { note = "Checking the download…" }
        var h = SHA256(); let f = try FileHandle(forReadingFrom: URL(fileURLWithPath: part))
        while try autoreleasepool(invoking: { guard let d = try f.read(upToCount: 1 << 22), !d.isEmpty else { return false }; h.update(data: d); return true }) {}
        guard h.finalize().map({ String(format: "%02x", $0) }).joined() == p.sha else { try? FileManager.default.removeItem(atPath: part); throw Trouble(why: "The download was damaged, so I threw it away. Try again.") }
        try FileManager.default.moveItem(atPath: part, toPath: end); return end
    }
    func remove() { stop(); try? FileManager.default.removeItem(at: Big.dir); objectWillChange.send() }

    // MARK: running it

    private let lock = NSLock(); private var run: Process?, port = 0, key = "", up = false, asking = 0, round = 0
    /// Memory that's free now or can be given back at once.
    static var roomGb: Double {
        var s = vm_statistics64(), n = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        guard withUnsafeMutablePointer(to: &s, { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &n) } }) == KERN_SUCCESS else { return 0 }
        return Double(UInt64(s.free_count) + UInt64(s.purgeable_count) + UInt64(s.external_page_count)) * Double(vm_kernel_page_size) / 1e9
    }
/// Most of the AI is a file the Mac can drop and read again, so it runs well with about 1 GB free. Measured on an 8 GB MacBook with Chrome open.
    static let need = 0.6
    /// The Mac's own warning: 1 is fine, 2 is busy, 4 means it's about to run out.
    static var strained: Bool { var v: Int32 = 1, n = MemoryLayout<Int32>.size; return sysctlbyname("kern.memorystatus_vm_pressure_level", &v, &n, nil, 0) == 0 && v >= 4 }
    var isUp: Bool { lock.lock(); defer { lock.unlock() }; return up && run?.isRunning == true }

    /// Starts it when you call me, so it's ready by the time you've finished asking.
    func warm() {
        guard Big.on, Big.ready else { return }
        lock.lock(); defer { lock.unlock() }; later()
        if run?.isRunning == true || Big.strained || Big.roomGb < Big.need { return }
        up = false; key = UUID().uuidString; port = Big.freePort(); guard port > 0 else { return }
        // A small shell stands beside it, and closes it if Sarathi ever stops without saying so.
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", "\"$0\" \"$@\" & s=$!; trap 'kill $s; exit' TERM INT; while kill -0 \(getpid()) 2>/dev/null && kill -0 $s 2>/dev/null; do sleep 1; done; kill $s 2>/dev/null",
                       Big.server, "-m", Big.file, "--host", "127.0.0.1", "--port", "\(port)", "-c", "4096", "-np", "1", "-ngl", "99", "--jinja", "--cache-ram", "0"]
        var e = ProcessInfo.processInfo.environment; e["LLAMA_API_KEY"] = key; p.environment = e; p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return }; run = p; let port = port
        Task.detached { [self] in
            for _ in 0..<300 {
                try? await Task.sleep(for: .milliseconds(200)); if !p.isRunning { return }
                if let (_, r) = try? await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)/health")!), (r as? HTTPURLResponse)?.statusCode == 200 { mark(p); return }
            }
            stop()
        }
    }
    private func mark(_ p: Process) { lock.lock(); if run === p { up = true }; lock.unlock() }
    private func later() {   // called with the lock held
        round += 1; let mine = round
        DispatchQueue.global().asyncAfter(deadline: .now() + 240) { [self] in lock.lock(); let over = mine == round && asking == 0; lock.unlock(); if over { stop() } }
    }
    func stop() { lock.lock(); let p = run; run = nil; up = false; lock.unlock(); p?.terminate() }
    private static func freePort() -> Int {
        let s = socket(AF_INET, SOCK_STREAM, 0); defer { close(s) }; var a = sockaddr_in(); a.sin_family = sa_family_t(AF_INET); a.sin_addr.s_addr = inet_addr("127.0.0.1"); var n = socklen_t(MemoryLayout<sockaddr_in>.size)
        return withUnsafeMutablePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, n) == 0 && getsockname(s, $0, &n) == 0 } } ? Int(UInt16(bigEndian: a.sin_port)) : 0
    }
    /// True when it can answer now, or within `seconds`.
    func soon(_ seconds: Double) async -> Bool {
        guard Big.on, Big.ready else { return false }; warm(); let end = Date().addingTimeInterval(seconds)
        while !isUp, Date() < end { if !going { return false }; try? await Task.sleep(for: .milliseconds(100)) }
        return isUp
    }
    private var going: Bool { lock.lock(); defer { lock.unlock() }; return run?.isRunning == true }
    private var door: (Int, String) { lock.lock(); defer { lock.unlock() }; return (port, key) }
    private func count(_ n: Int) { lock.lock(); asking += n; later(); lock.unlock() }
    /// Picks one of the options and nothing else.
    func pick(_ rules: String, _ shown: [(String, String)], _ text: String, _ options: [String]) async throws -> String {
        count(1); defer { count(-1) }; let (port, key) = door
        var r = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/v1/chat/completions")!); r.httpMethod = "POST"; r.timeoutInterval = 30; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        let m = [["role": "system", "content": rules]] + shown.flatMap { [["role": "user", "content": $0.0], ["role": "assistant", "content": $0.1]] } + [["role": "user", "content": text]]
        r.httpBody = try JSONSerialization.data(withJSONObject: ["messages": m, "temperature": 0, "max_tokens": 24, "chat_template_kwargs": ["enable_thinking": false], "grammar": "root ::= " + options.map { "\"\($0)\"" }.joined(separator: " | ")] as [String: Any])
        let (d, a) = try await URLSession.shared.data(for: r)
        guard (a as? HTTPURLResponse)?.statusCode == 200, let o = try JSONSerialization.jsonObject(with: d) as? [String: Any], let c = ((o["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String, options.contains(c.trimmingCharacters(in: .whitespacesAndNewlines)) else { throw URLError(.badServerResponse) }
        return c.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// Answers, a few words at a time.
    @discardableResult func ask(_ rules: String, _ text: String, most: Int = 350, _ part: (String) -> Void = { _ in }) async throws -> String {
        count(1); defer { count(-1) }
        let (port, key) = door
        var r = URLRequest(url: URL(string: "http://127.0.0.1:\(port)/v1/chat/completions")!); r.httpMethod = "POST"; r.timeoutInterval = 60; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        r.httpBody = try JSONSerialization.data(withJSONObject: ["messages": [["role": "system", "content": rules], ["role": "user", "content": text]], "stream": true, "temperature": 0, "max_tokens": most, "chat_template_kwargs": ["enable_thinking": false]] as [String: Any])
        let (s, a) = try await URLSession.shared.bytes(for: r); guard (a as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        var out = ""
        for try await l in s.lines where l.hasPrefix("data: {") {
            guard let d = try? JSONSerialization.jsonObject(with: Data(l.dropFirst(6).utf8)) as? [String: Any], let w = ((d["choices"] as? [[String: Any]])?.first?["delta"] as? [String: Any])?["content"] as? String else { continue }
            out += w; part(out)
        }
        guard !out.isEmpty else { throw URLError(.cannotParseResponse) }; return out
    }
}

struct BigPart: View {
    @ObservedObject var big = Big.shared
    @State private var on = Big.on
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Better answers").font(.system(size: 13, weight: .semibold)); Spacer()
                if big.busy { Button("Stop") { big.cancel() }.controlSize(.small) }
                else if Big.ready { Toggle("", isOn: $on).labelsHidden().toggleStyle(.switch).controlSize(.mini).onChange(of: on) { Big.on = on } }
                else { Button("Get, \(Big.sizeText)") { big.get() }.controlSize(.small).disabled(!Big.fits) }
            }
            Text(!big.note.isEmpty ? big.note : !Big.fits ? "This Mac doesn't have enough memory for it." : Big.ready ? "A bigger AI on this Mac answers your questions. When memory is short, Apple's AI answers instead." : "A bigger, free AI that runs on this Mac, even offline. Nothing you ask leaves it.")
                .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if Big.ready, !big.busy { Button("Remove it, \(Big.sizeText)") { big.remove() }.controlSize(.small) }
        }
    }
}
