import AVFoundation
import CryptoKit
import SwiftUI

/// The natural voice is a free download, so the app itself stays small. It runs on this Mac, with no internet.
final class Pack: ObservableObject {
    static let shared = Pack()
    static let dir = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support/SARATHI/voice")
    private struct Part { let url: String, sha: String, into: String, folder: String, mb: Double }
    private static let from = "https://github.com/k2-fsa/sherpa-onnx/releases/download/"
    private static let parts = [
        Part(url: from + "v2.0.4/sherpa-onnx-v2.0.4-osx-arm64-shared-lib.tar.bz2", sha: "9a4eed2cc5315d1de1edd5bba8c826605f1c2e319410c50c900f1b5df172751c", into: "engine", folder: "sherpa-onnx-v2.0.4-osx-arm64-shared-lib/lib", mb: 10),
        Part(url: from + "tts-models/sherpa-onnx-supertonic-tts-int8-2026-03-06.tar.bz2", sha: "8c74359f63edd5045d47747f65331f0f6dbcbc91d7e898dd756d631295fe3259", into: "speaker", folder: "sherpa-onnx-supertonic-tts-int8-2026-03-06", mb: 84)]
    @Published var note = ""
    @Published var busy = false
    static var ready: Bool { FileManager.default.fileExists(atPath: dir.path + "/engine/libonnxruntime.dylib") && FileManager.default.fileExists(atPath: dir.path + "/speaker/vocoder.int8.onnx") }

    func get(_ done: @escaping (Bool) -> Void = { _ in }) {
        if busy { return }; if Pack.ready { done(true); return }; busy = true; note = "Getting the voice, 94 MB…"
        Task { @MainActor in
            var ok = true
            for (i, p) in Pack.parts.enumerated() where ok {
                note = "Getting the voice, part \(i + 1) of \(Pack.parts.count)…"
                do { try await Pack.fetch(p) } catch { ok = false; note = (error as? Trouble)?.why ?? "The download didn't finish. Check your internet connection and try again." }
            }
            busy = false; if ok { note = ""; if !CommandLine.arguments.contains("--get-voice") { Ear.shared.again() } }; done(ok)
        }
    }
    struct Trouble: Error { let why: String }
    /// Checks the file is exactly the one this version was tested with before unpacking it.
    private static func fetch(_ p: Part) async throws {
        let fm = FileManager.default, home = dir.appending(path: p.into); if fm.fileExists(atPath: home.path) { return }
        let (file, r) = try await URLSession.shared.download(from: URL(string: p.url)!); defer { try? fm.removeItem(at: file) }
        guard (r as? HTTPURLResponse)?.statusCode == 200 else { throw Trouble(why: "The voice isn't available right now. Try again later.") }
        try await Task.detached {
            var h = SHA256(); let f = try FileHandle(forReadingFrom: file); while let d = try f.read(upToCount: 1 << 20), !d.isEmpty { h.update(data: d) }
            guard h.finalize().map({ String(format: "%02x", $0) }).joined() == p.sha else { throw Trouble(why: "The download wasn't the file I expected, so I didn't use it.") }
            let tmp = dir.appending(path: "new-" + p.into); try? fm.removeItem(at: tmp); try fm.createDirectory(at: tmp, withIntermediateDirectories: true); defer { try? fm.removeItem(at: tmp) }
            let t = Process(); t.executableURL = URL(fileURLWithPath: "/usr/bin/tar"); t.arguments = ["-xjf", file.path, "-C", tmp.path]; try t.run(); t.waitUntilExit()
            guard t.terminationStatus == 0 else { throw Trouble(why: "I couldn't unpack the voice. Check there's space on the disk.") }
            try fm.moveItem(at: tmp.appending(path: p.folder), to: home)
        }.value
    }
    /// Opens the engine. False means the voice hasn't been downloaded.
    static func open() -> Bool { ready && voice_libs(dir.path + "/engine/libonnxruntime.dylib", dir.path + "/engine/libsherpa-onnx-c-api.dylib") == 0 }
}

/// Answers out loud. Uses the natural voice when it's there, and the Mac's own voice for other languages or without the download.
enum Voice {
    private static let mouth = AVSpeechSynthesizer(), work = DispatchQueue(label: "sarathi.voice", qos: .userInitiated)
    private static let engine = AVAudioEngine(), player = AVAudioPlayerNode()
    private static var model: OpaquePointer?, ready = false, turn = 0, left = 0, rest: DispatchWorkItem?   // model is only touched on `work`
    static let names = ["Aria", "Bella", "Clara", "Dana", "Ella", "Adam", "Ben", "Carl", "Dan", "Evan"]
    static var on: Bool { UserDefaults.standard.bool(forKey: "talks") }
    static var who: Int { min(max(UserDefaults.standard.integer(forKey: "voiceWho"), 0), 9) }
    static var talking: Bool { left > 0 || mouth.isSpeaking }
    private(set) static var saying = ""   // so I don't answer my own voice
    static var finished: () -> Void = {}

    /// Turns written text into words that sound right.
    static func clean(_ s: String) -> String {
        var t = s.replacing(#/https?:\/\/\S+/#, with: "").replacing(#/(\d)\s?°\s?([CF])\b/#) { "\($0.1) degrees" + ($0.2 == "C" ? "" : " Fahrenheit") }
        t = t.replacingOccurrences(of: "°", with: " degrees").replacing(#/[•⏰♪“”"*_#`]/#, with: "").replacing(#/(\d)\s?–\s?(\d)/#) { "\($0.1) to \($0.2)" }.replacing(#/\s[–—]\s/#, with: ", ")
        t = t.replacing(#/(\d) ?km\/h\b/#) { "\($0.1) kilometres an hour" }.replacing(#/(\d) ?GB\b/#) { "\($0.1) gigabytes" }.replacing(#/(\d) ?MB\b/#) { "\($0.1) megabytes" }.replacing(#/(\d) ?km\b/#) { "\($0.1) kilometres" }.replacing(#/ & /#, with: " and ")
        return String(t.unicodeScalars.filter { !($0.properties.isEmojiPresentation || $0.value == 0xFE0F) }.map(Character.init)).replacing(#/[ \t]{2,}/#, with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    /// One sentence at a time, so talking starts almost at once. A long first sentence is cut at a comma.
    static func pieces(_ s: String) -> [String] {
        var out: [String] = []
        for l in clean(s).components(separatedBy: .newlines) {
            l.enumerateSubstrings(in: l.startIndex..., options: .bySentences) { x, _, _, _ in
                let x = (x ?? "").trimmingCharacters(in: .whitespaces); if x.contains(where: { $0.isLetter || $0.isNumber }) { if let p = out.last, x.count < 12 && p.count < 60 || p.contains(#/\b(Dr|Mr|Mrs|Ms|St|Prof|vs|etc|No|approx)\.$/#) { out[out.count - 1] = p + " " + x } else { out.append(x) } }
            }
        }
        if let f = out.first, f.count > 70, let c = f.firstIndex(of: ","), f.distance(from: f.startIndex, to: c) > 15, f.distance(from: c, to: f.endIndex) > 15 { out[0] = String(f[...c]); out.insert(String(f[f.index(after: c)...]).trimmingCharacters(in: .whitespaces), at: 1) }
        return out
    }
    static func say(_ s: String, _ l: String? = nil) {
        stop(); if testing { return }; let text = String(s.prefix(900)); saying = clean(text); let lang = l ?? "en"
        guard ["en", "es", "fr", "pt", "ko"].contains(lang), Pack.ready else {
            let u = AVSpeechUtterance(string: saying); if let l { u.voice = AVSpeechSynthesisVoice(language: l == "hi" ? "hi-IN" : l) }; mouth.speak(u); return
        }
        let all = pieces(text), mine = turn; if all.isEmpty { return }; left = all.count
        for p in all { work.async {
            guard mine == now() else { return }
            let b = make(p, who, lang)
            DispatchQueue.main.async { guard mine == turn else { return }; if let b { play(b, mine) } else { over(mine) } }
        } }
    }
    /// Loads the voice early, so it's ready by the time there's an answer.
    static func warm() { if testing || !on || !Pack.ready { return }; work.async { if model == nil { _ = make("Hi.", 0, "en") } }; sleepSoon() }
    private static func now() -> Int { DispatchQueue.main.sync { turn } }
    /// Only call this on `work`.
    static func make(_ s: String, _ who: Int, _ lang: String) -> AVAudioPCMBuffer? {
        if model == nil { guard Pack.open(), let m = voice_open(Pack.dir.path + "/speaker") else { return nil }; model = OpaquePointer(m) }
        guard let a = voice_make(UnsafeRawPointer(model!), s, Int32(who), 1.05, "{\"lang\":\"\(lang)\"}") else { return nil }; defer { voice_free(a) }
        let n = Int(a.pointee.n); guard n > 0, let p = a.pointee.samples, let f = AVAudioFormat(standardFormatWithSampleRate: Double(a.pointee.sample_rate), channels: 1) else { return nil }
        // Trim the quiet at both ends, and leave a short breath.
        var i = 0, j = n - 1; while i < n, abs(p[i]) < 0.01 { i += 1 }; while j > i, abs(p[j]) < 0.01 { j -= 1 }; i = max(0, i - 800); j = min(n - 1, j + 1500)
        let gap = Int(f.sampleRate * 0.14), len = j - i + 1; guard let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(len + gap)) else { return nil }
        b.frameLength = b.frameCapacity; let o = b.floatChannelData![0]; memset(o, 0, (len + gap) * 4); memcpy(o, p + i, len * 4); return b
    }
    private static func play(_ b: AVAudioPCMBuffer, _ mine: Int) {
        if !ready { engine.attach(player); engine.connect(player, to: engine.mainMixerNode, format: b.format); ready = true }
        if !engine.isRunning { do { engine.prepare(); try engine.start() } catch { left = 0; return } }
        player.scheduleBuffer(b, completionCallbackType: .dataPlayedBack) { _ in DispatchQueue.main.async { over(mine) } }; if !player.isPlaying { player.play() }
    }
    private static func over(_ mine: Int) {
        guard mine == turn, left > 0 else { return }; left -= 1; if left > 0 { return }
        finished(); sleepSoon()
    }
    /// Gives the memory back when nobody has needed the voice for five minutes.
    private static func sleepSoon() {
        rest?.cancel(); let w = DispatchWorkItem { if talking { return }; engine.stop(); work.async { if let m = model { voice_close(UnsafeRawPointer(m)); model = nil } } }
        rest = w; DispatchQueue.main.asyncAfter(deadline: .now() + 300, execute: w)
    }
    static func stop() { turn += 1; mouth.stopSpeaking(at: .immediate); if left > 0 { left = 0; player.stop() }; saying = ""; if model != nil { sleepSoon() } }
    /// `SARATHI --say out.wav text`: writes the natural voice to a file and prints how long it took.
    static func test(_ out: String, _ text: String) {
        work.sync {
            let t = Date(); var first = 0.0, len = 0.0, file: AVAudioFile?
            for (i, p) in pieces(text).enumerated() {
                guard let b = make(p, who, "en") else { print("no voice"); return }; if i == 0 { first = Date().timeIntervalSince(t) }
                if file == nil { file = try? AVAudioFile(forWriting: URL(fileURLWithPath: out), settings: b.format.settings) }; try? file?.write(from: b); len += Double(b.frameLength) / b.format.sampleRate; print("  ", p)
            }
            print(String(format: "first sound after %.2fs, all %.2fs for %.1fs of speech", first, Date().timeIntervalSince(t), len))
        }
    }
}

/// Knows "Hey Sarathi" when it hears it. A small model trained only for this, so nothing is written down until you call.
final class Wake {
    private let mel: UnsafeMutableRawPointer, sound: UnsafeMutableRawPointer, name: UnsafeMutableRawPointer
    private var wait: [Float] = [], frames: [Float] = [], heard: [Float] = [], high = 0, since = 99
    private(set) var top: Float = 0, sure = false   // sure: no need to check the words before answering
    static let hey: Float = 0.5, alone: Float = 0.8, certain: Float = 0.99
    init?() {
        guard Pack.open(), let d = Bundle.main.resourcePath, let a = ort_open(d + "/melspectrogram.onnx"), let b = ort_open(d + "/embedding_model.onnx"), let c = ort_open(d + "/sarathi.onnx") else { return nil }
        mel = a; sound = b; name = c; reset()
    }
    func reset() { wait = [Float](repeating: 0, count: 480); frames = [Float](repeating: 2, count: 76 * 32); heard = []; high = 0; since = 99; top = 0 }
    /// Takes 16 kHz sound. True when the name was just said.
    func add(_ x: [Float]) -> Bool {
        wait += x; var called = false
        while wait.count >= 1760 {
            var a = wait[0..<1760].map { max(-32768, min(32767, $0 * 32767)) }, m = [Float](repeating: 0, count: 256); wait.removeFirst(1280)
            guard ort_run(mel, "input", &a, [1, 1760], 2, "output", &m, 256) == 0 else { return false }
            frames.removeFirst(256); frames += m.map { $0 / 10 + 2 }
            var e = [Float](repeating: 0, count: 96); guard ort_run(sound, "input_1", &frames, [1, 76, 32, 1], 4, "conv2d_19", &e, 96) == 0 else { return false }
            heard += e; if heard.count > 1440 { heard.removeFirst(96) }; since += 1; guard heard.count == 1440 else { continue }
            var p = [Float](repeating: 0, count: 2); guard ort_run(name, "x", &heard, [1, 15, 96], 3, "p", &p, 2) == 0 else { return false }
            top = max(p[0], p[1] - (Wake.alone - Wake.hey)); if top > Wake.hey { high += 1 } else { high = 0 }
            if high == 2, since > 12 { since = 0; called = true; sure = p[0] > Wake.certain }
        }
        return called
    }
}

extension Ear {
    /// `SARATHI --wake a.wav b.wav`: plays sound files to the wake model and prints when it heard the name.
    static func wakeTest(_ files: [String]) {
        guard let w = Wake() else { print("The voice isn't downloaded, or a model is missing."); return }; var total = 0.0; let t = Date()
        for f in files {
            guard let a = try? AVAudioFile(forReading: URL(fileURLWithPath: f), commonFormat: .pcmFormatFloat32, interleaved: false), a.processingFormat.sampleRate == 16000, let b = AVAudioPCMBuffer(pcmFormat: a.processingFormat, frameCapacity: AVAudioFrameCount(a.length)), (try? a.read(into: b)) != nil else { print("needs a 16 kHz file:", f); continue }
            w.reset(); var x = [Float](repeating: 0, count: 32000) + Array(UnsafeBufferPointer(start: b.floatChannelData![0], count: Int(b.frameLength))) + [Float](repeating: 0, count: 8000), at: [String] = [], best: Float = 0, i = 0
            for k in x.indices { x[k] += Float.random(in: -0.0001...0.0001) }
            while i < x.count { if w.add(Array(x[i..<min(x.count, i + 1600)])) { at.append(String(format: "%.1f", Double(i) / 16000 - 2)) }; best = max(best, w.top); i += 1600 }
            total += Double(x.count) / 16000; print((f as NSString).lastPathComponent, at.isEmpty ? "-" : "WOKE " + at.joined(separator: " "), String(format: "%.2f", best))
        }
        print(String(format: "%.0fs of sound in %.1fs", total, Date().timeIntervalSince(t)))
    }
}
