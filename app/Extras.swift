import AppKit
import AVFoundation
import Speech
import Vision

/// Memory, routines, weather, the morning brief, the clipboard, the screen and looking after the Mac.
/// The Windows version of this is windows/src/Extras.cs.
enum Extras {
    static let kinds: Set<String> = ["remember", "recall", "forget", "routine", "routines", "unroutine", "city", "weather", "brief", "clip", "clipsum", "screen", "look", "status", "usage", "talk", "again", "wake"]

    // MARK: understanding

    static func parse(_ t: String) -> Act? {
        func m(_ p: String) -> [String]? {
            let n = t as NSString; guard let x = try! NSRegularExpression(pattern: "^(?:\(p))$", options: .caseInsensitive).firstMatch(in: t, range: NSRange(location: 0, length: n.length)) else { return nil }
            return (0..<x.numberOfRanges).map { x.range(at: $0).location == NSNotFound ? "" : n.substring(with: x.range(at: $0)) }
        }
        if let x = m("(?:when|whenever|if) i say [\"“']?(.+?)[\"”']?(?:, ?| then )(?:then |please |you )?(.+)") { return .mac("routine", x[1].lowercased() + ": " + x[2], 0) }
        if m("(?:what are |show |list )?(?:me )?my routines") != nil { return .mac("routines", "", 0) }
        if let x = m("(?:forget|delete|remove) (?:the |my )?(?:routine (?:called )?(.+)|(.+?) routine)") { return .mac("unroutine", (x[1] + x[2]).lowercased(), 0) }
        if let x = m("(?:my (?:home )?(?:city|town) is|i live in|set my (?:home )?(?:city|town) to) (.+)") { return .mac("city", x[1], 0) }
        if let x = m("(?:remember|don't forget) that (.+)|remember (my .+ (?:is|are) .+|i (?:parked|left|put|kept|like|love|hate|prefer|am) .+)") { return .mac("remember", x[1] + x[2], 0) }
        if m("what do you (?:remember|know)(?: about me)?|what have i told you|show (?:me )?(?:your|my) memor(?:y|ies)") != nil { return .mac("recall", "", 0) }
        if m("forget everything(?: about me)?|clear your memory") != nil { return .mac("forget", "", 0) }
        if let x = m("forget (?:that |about |what i said about )?(.+)"), !["it", "that", "this"].contains(x[1].lowercased()) { return .mac("forget", x[1], 0) }
        if m("good morning|(?:give me |show me |what's |tell me )?(?:my |the )?(?:morning |daily )(?:brief|briefing|update|summary)|brief me|(?:what's|how's|what does|how does) my day(?: look(?:ing)?)?(?: like)?(?: today)?") != nil { return .mac("brief", "", 0) }
        if m("(?:read|show|what's (?:on|in)|what is (?:on|in))(?: me)? (?:my |the )?clipboard|what did i (?:just )?copy") != nil { return .mac("clip", "", 0) }
        if let x = m("(summari[sz]e|explain|translate|simplify|fix|rewrite|shorten)(?: what's (?:on|in))? (?:my |the )?(?:clipboard|what i (?:just )?copied|copied text)(.*)") { return .mac("clipsum", x[1].lowercased() + " this" + x[2], 0) }
        if m("what(?:'s| is| am i| do i have)(?: (?:this|that|it))?(?: i'm| am i)? (?:holding|in my hand|in front of (?:the |my )?(?:camera|webcam|you))(?: up)?|(?:look|have a look|take a look) (?:at (?:this|me|what i'm holding)|through (?:the |my )?(?:camera|webcam))|(?:what (?:do|can) you see|read this|what does this say|look|see)(?: (?:with|through|on|in|using)) (?:the |my )?(?:camera|webcam)|(?:use|open) (?:the |my )?(?:camera|webcam) (?:to|and) (?:read|look|see|tell) .+|scan (?:this |a |the )?(?:qr|bar)(?: ?code)?(?: with (?:the |my )?(?:camera|webcam))?|read (?:this |the )?(?:paper|page|label|note|book|card|sign|qr code) (?:i'm holding|with (?:the |my )?(?:camera|webcam)|to the camera)") != nil { return .mac("look", t, 0) }
        if m("(?:what's|what is|read|explain|summari[sz]e|look at|describe)(?: (?:on|what's on))? (?:my |the |this )(?:screen|window|page)(?: say| for me)?|what am i looking at|what does (?:this|my|the) (?:screen|window|page|error) (?:say|mean)") != nil { return .mac("screen", t, 0) }
        if m("(?:how's|how is|check) (?:my |the |this )?(?:mac|pc|computer|laptop)(?: doing)?|(?:system|computer|mac|pc) (?:status|health)|(?:what's|what is|which apps? (?:is|are)|why is) .*(?:using (?:up )?(?:all )?(?:my |the )?(?:memory|ram|cpu)|(?:computer|mac|pc|laptop) (?:so )?slow)|how much (?:storage|disk space|space|memory|ram) (?:do i have|is|have i got)(?: left| free)?") != nil { return .mac("status", "", 0) }
        if m("(?:clean up|clear|delete|free up) (?:some |my |the |old )?(?:temp(?:orary)? files|disk space|storage|space|junk(?: files)?|cache)") != nil { return .mac("settings", "storage", 0) }
        if m("(?:show |open |change |what are |list )?(?:me )?(?:my |the )?(?:start ?up|login) (?:apps|items|programs)|(?:what|which) (?:apps|programs) (?:start|open|run) (?:by themselves|at startup|when i (?:log|sign) in|on startup)") != nil { return .mac("settings", "startup apps", 0) }
        if m("(?:show |what's )?(?:me )?my (?:screen|app) time(?: today)?|how (?:long|much time) (?:did|have) i (?:use|used|spend|spent)(?: on| in)? (?:my apps|each app|apps|my (?:mac|computer|pc|laptop))(?: today)?|(?:what|which) apps did i use(?: most)?(?: today)?") != nil { return .mac("usage", "", 0) }
        if m("stop (?:counting|tracking) (?:my )?(?:app|screen) time") != nil { return .mac("usage", "off", 0) }
        if m("talk to me|(?:answer|reply|speak)(?: to me)? (?:out loud|aloud)|(?:turn on |start )(?:your voice|talking|speaking)") != nil { return .mac("talk", "on", 0) }
        if m("(?:stop|turn off) (?:talking|speaking|your voice|reading)|be quiet|shut up") != nil { return .mac("talk", "off", 0) }
        if m("read (?:that|it|this)(?: out)?(?: loud| aloud| to me| again)*|say (?:that|it) (?:again|out loud)") != nil { return .mac("again", "", 0) }
        if let x = m("(start|stop) listening(?: (?:for|to) .+)?|turn (on|off) (?:hey sarathi|the wake word)") { return .mac("wake", (x[1] + x[2]).lowercased().hasPrefix("sta") || x[2].lowercased() == "on" ? "on" : "off", 0) }
        return nil
    }

    // MARK: memory

    static func isSecret(_ s: String) -> Bool { s.range(of: "\\b(?:password|passcode|passphrase|pin|otp|cvv|(?:secret|api|private|recovery) (?:key|phrase|code)|(?:card|aadhaar|passport|account|social security) (?:number|no))\\b|(?:\\d[ -]?){12,}", options: [.regularExpression, .caseInsensitive]) != nil }
    private static let small: Set<String> = ["remember", "tell", "again", "name", "keep", "thing", "should", "would", "called", "about", "most", "s"]
    private static func keys(_ t: String) -> Set<String> { Set(Web.words(t.replacingOccurrences(of: "’", with: "'")).filter { $0.count > 1 && !small.contains($0) && !["my", "me", "we", "our", "you", "your", "it", "that", "this", "she", "he", "her", "his"].contains($0) }.map { w in for e in ["ing", "ed", "s"] where w.count > e.count + 2 && w.hasSuffix(e) { return String(w.dropLast(e.count)) }; return w }) }
    /// The thing you told me that answers this question, if there is one.
    static func recall(_ q: String, _ all: [String]) -> String? {
        guard q.range(of: "^(?:hey |sarathi,? |do you (?:remember|know) |tell me |can you tell me )*(?:what|what's|whats|where|where's|when|when's|who|who's|which|how|do i|did i|am i|is my|are my)\\b", options: [.regularExpression, .caseInsensitive]) != nil, q.range(of: "\\b(?:i|my|me|mine|we|our)\\b|['’]s \\w+", options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        let k = keys(q); if k.isEmpty { return nil }
        let best = all.map { ($0, Double(k.intersection(keys($0)).count) / Double(k.count)) }.max { $0.1 < $1.1 }
        return best.map { $0.1 >= 0.6 ? $0.0 : nil } ?? nil
    }
    static func matching(_ x: String, _ all: [String]) -> [String] { let k = keys(x); return k.isEmpty ? [] : all.filter { k.isSubset(of: keys($0)) } }

    // MARK: weather, from Open-Meteo. Only the place's name is sent.

    static func sky(_ c: Int) -> String {
        switch c { case 0: "clear"; case 1, 2: "partly cloudy"; case 3: "cloudy"; case 45, 48: "foggy"; case 51...57: "drizzle"; case 61, 80: "light rain"; case 63, 66, 81: "rain"; case 65, 67, 82: "heavy rain"; case 71...77, 85, 86: "snow"; case 95...99: "thunderstorms"; default: "mixed" }
    }
    /// The place you most likely mean: in your own country first, then the biggest.
    static func pick(_ r: [[String: Any]], _ hint: String, _ home: String) -> [String: Any]? {
        let h = hint.lowercased(), near = r.filter { x in !h.isEmpty && ["country", "admin1", "country_code"].contains { k in (x[k] as? String ?? "").lowercased() == h } }
        return (near.isEmpty ? r : near).max { a, b in func s(_ x: [String: Any]) -> Double { (x["country_code"] as? String == home ? 1e9 : 0) + (x["population"] as? Double ?? 0) }; return s(a) < s(b) }
    }
    static func forecast(_ place: String, _ d: [String: Any]) -> String? {
        guard let c = d["current"] as? [String: Any], let now = c["temperature_2m"] as? Double, let y = d["daily"] as? [String: Any], let hi = y["temperature_2m_max"] as? [Double], let lo = y["temperature_2m_min"] as? [Double], let code = y["weather_code"] as? [Int], hi.count > 1, lo.count > 1, code.count > 1 else { return nil }
        let rain = (y["precipitation_probability_max"] as? [Any])?.map { $0 as? Int ?? 0 } ?? [0, 0]
        func day(_ i: Int) -> String { "\(Int(lo[i].rounded()))–\(Int(hi[i].rounded()))°, \(sky(code[i])), \(i < rain.count ? rain[i] : 0)% chance of rain" }
        return "\(place): \(Int(now.rounded()))° and \(sky(c["weather_code"] as? Int ?? -1)) now. Today \(day(0)). Tomorrow \(day(1))."
    }
    static func weather(_ place: String) async throws -> String {
        let p = place.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }, home = Locale.current.region?.identifier ?? ""
        let g = try await Web.json("https://geocoding-api.open-meteo.com/v1/search", ["name": p.first ?? place, "count": "10", "language": "en"])
        guard let x = pick(g["results"] as? [[String: Any]] ?? [], p.count > 1 ? p[1] : "", home), let la = x["latitude"] as? Double, let lo = x["longitude"] as? Double else { return "I couldn't find a place called “\(place)”." }
        let d = try await Web.json("https://api.open-meteo.com/v1/forecast", ["latitude": "\(la)", "longitude": "\(lo)", "current": "temperature_2m,weather_code", "daily": "temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code", "timezone": "auto", "forecast_days": "2"])
        return forecast("\(x["name"] as? String ?? place), \(x["country"] as? String ?? "")", d) ?? "The weather service sent something I couldn't read."
    }

    // MARK: the screen

    /// Reads the words in the window you're using. The picture is deleted at once and never leaves this Mac.
    static func readScreen() async -> (app: String, text: String)? {
        guard let a = NSWorkspace.shared.frontmostApplication, let w = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]])?.first(where: { $0[kCGWindowOwnerPID as String] as? pid_t == a.processIdentifier && $0[kCGWindowLayer as String] as? Int == 0 }), let id = w[kCGWindowNumber as String] as? Int else { return nil }
        let f = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png"); defer { try? FileManager.default.removeItem(at: f) }
        guard Store.sh("/usr/sbin/screencapture", ["-x", "-o", "-l", "\(id)", f.path]).code == 0 else { return nil }
        return (a.localizedName ?? "This app", words(in: f))
    }
    static func words(in f: URL) -> String {
        let r = VNRecognizeTextRequest(); r.recognitionLevel = .accurate; r.usesLanguageCorrection = true
        try? VNImageRequestHandler(url: f).perform([r]); return (r.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }

    // MARK: this Mac

    static func status() -> String {
        var apps: [String: Double] = [:], cpu = 0.0
        for l in Store.sh("/bin/ps", ["-axo", "rss=,%cpu=,comm="]).out.split(separator: "\n") {
            let p = l.split(separator: " ", maxSplits: 2); guard p.count == 3, let m = Double(p[0]) else { continue }; cpu += Double(p[1]) ?? 0
            let path = String(p[2]).trimmingCharacters(in: .whitespaces), n = path.firstMatch(of: #/\/([^\/]+)\.app\//#).map { String($0.1) }; if let n { apps[n, default: 0] += m / 1048576 }
        }
        let vm = Store.sh("/usr/bin/vm_stat", []).out; func pages(_ k: String) -> Double { vm.split(separator: "\n").first { $0.hasPrefix(k) }.flatMap { Double($0.filter { c in c.isNumber }) } ?? 0 }
        let size = Double(vm.firstMatch(of: #/page size of (\d+)/#).flatMap { Double($0.1) } ?? 16384), total = Double(ProcessInfo.processInfo.physicalMemory), used = (pages("Pages active") + pages("Pages wired") + pages("Pages occupied")) * size
        let disk = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]), free = Double(disk?.volumeAvailableCapacityForImportantUsage ?? 0) / 1e9
        let top = apps.sorted { $0.value > $1.value }.prefix(4).map { "\($0.key) \(String(format: "%.1f", $0.value)) GB" }.joined(separator: ", ")
        return "Memory \(Int(min(100, used / total * 100)))% used, processor \(Int(min(100, cpu / Double(ProcessInfo.processInfo.activeProcessorCount))))% busy, \(Int(free)) GB of disk space free\(free < 15 ? ", which is getting low" : "").\nUsing the most memory: \(top)."
    }
    static func showTime(_ d: [String: Int]) -> String {
        let l = d.filter { $0.value >= 60 }.sorted { $0.value > $1.value }; if l.isEmpty { return "" }
        func t(_ s: Int) -> String { s >= 3600 ? "\(s / 3600) h \(s % 3600 / 60) min" : "\(s / 60) min" }
        return "Today: \(t(l.reduce(0) { $0 + $1.value })) in all.\n" + l.prefix(6).map { "• \($0.key): \(t($0.value))" }.joined(separator: "\n")
    }
}

/// Minutes in each app today. Off until you ask for it, kept only on this Mac, and only for a week.
enum AppTime {
    static var on: Bool { get { UserDefaults.standard.bool(forKey: "appTime") } set { UserDefaults.standard.set(newValue, forKey: "appTime"); if !newValue { days = [:]; UserDefaults.standard.removeObject(forKey: "appTimeDays") } } }
    private static var days = UserDefaults.standard.dictionary(forKey: "appTimeDays") as? [String: [String: Int]] ?? [:], ticks = 0
    private static var day: String { Date().formatted(.iso8601.year().month().day()) }
    static var today: [String: Int] { days[day] ?? [:] }
    static func tick() {
        guard !testing, on, CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) < 120, let n = NSWorkspace.shared.frontmostApplication?.localizedName, n != "loginwindow" else { return }
        days[day, default: [:]][n, default: 0] += 1; ticks += 1
        if ticks % 60 == 0 { for k in days.keys.sorted().dropLast(7) { days[k] = nil }; UserDefaults.standard.set(days, forKey: "appTimeDays") }
    }
}

/// Reads answers out loud with the Mac's own voice.
enum Voice {
    private static let mouth = AVSpeechSynthesizer()
    static var on: Bool { UserDefaults.standard.bool(forKey: "talks") }
    static var talking: Bool { mouth.isSpeaking }
    static func clean(_ s: String) -> String { s.replacing(#/https?:\/\/\S+/#, with: "").replacingOccurrences(of: "°", with: " degrees").replacing(#/[•⏰♪“”]/#, with: "").replacingOccurrences(of: "–", with: " to ").trimmingCharacters(in: .whitespacesAndNewlines) }
    static func say(_ s: String, _ l: String? = nil) { stop(); if !testing { let u = AVSpeechUtterance(string: String(clean(s).prefix(900))); if let l { u.voice = AVSpeechSynthesisVoice(language: l == "hi" ? "hi-IN" : l) }; mouth.speak(u) } }
    static func stop() { mouth.stopSpeaking(at: .immediate) }
}

/// Listens for "Sarathi" or "Hey Sarathi". Off until you turn it on. The Mac turns speech into words by itself, so no sound is kept or sent.
final class Ear {
    static let shared = Ear()
    static var on: Bool { UserDefaults.standard.bool(forKey: "listens") }
    var heard: (String) -> Void = { _ in }, woke: () -> Void = {}, problem: (String) -> Void = { _ in }
    private let engine = AVAudioEngine()
    private var line: Line?, timer: Timer?, last = "", changed = Date(), awake = false, round = 0

    /// The Mac spells the name many ways. After "hey" a loose match is safe. On its own it has to be a word nobody says by accident, at the start of a sentence.
    private static let name = "sar+a+th?[iey]+|sar+a+f[iey]+|ser+a+(?:ph|f|th)[iey]+|saarath?[iy]+|sarath,? he"
    private static let loose = name + "|sarth?[iy]|sara ?th?[iey]+|sar(?:a|ah),? (?:tea|tee|the|thee|t|v|vee)|surat[hi]+|sorority"
    private static let hey = try! NSRegularExpression(pattern: "\\b(?:hey|hi|okay|ok|hello)[, ]+(?:\(loose))\\b[,.!? ]*", options: .caseInsensitive)
    private static let bare = try! NSRegularExpression(pattern: "(?:^|[.!?] )\\s*(?:\(name))\\b(?!'s|’s| (?:is|was|has|said|says|and|will|told|came|went|did|does|had)\\b)[,.!? ]*", options: .caseInsensitive)
    /// What was said after the name, or nil if I wasn't called.
    static func command(_ t: String) -> String? {
        let n = t as NSString, all = NSRange(location: 0, length: n.length)
        guard let m = hey.matches(in: t, range: all).last ?? bare.matches(in: t, range: all).last else { return nil }
        return n.substring(from: m.range.upperBound).trimmingCharacters(in: .whitespaces)
    }
    func set(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: "listens"); if testing { return }; if !on { stop(); return }
        AVCaptureDevice.requestAccess(for: .audio) { mic in DispatchQueue.main.async {
            guard Ear.on else { return }
            if mic { self.start() } else { self.fail("I need permission to listen. Allow SARATHI under Microphone in System Settings, Privacy & Security.") }
        } }
    }
    private func fail(_ why: String) { stop(); UserDefaults.standard.set(false, forKey: "listens"); problem(why) }
    private func start() {
        stop(); round += 1; let mine = round
        Task { @MainActor in
            do {
                let l = try await Line { t in DispatchQueue.main.async { if mine == self.round { self.hear(t) } } }
                guard mine == self.round, Ear.on else { l.end(); return }
                let mic = engine.inputNode, f = mic.outputFormat(forBus: 0); guard f.sampleRate > 0, f.channelCount > 0 else { l.end(); fail("I can't find a microphone."); return }
                line = l; mic.installTap(onBus: 0, bufferSize: 2048, format: f) { b, _ in l.add(b) }
                engine.prepare(); try engine.start(); last = ""; awake = false; changed = Date()
                timer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in self?.check() }
            } catch { if mine == self.round { fail((error as? Line.Trouble)?.why ?? "I couldn't start the microphone.") } }
        }
    }
    private func hear(_ t: String) {
        guard t != last, !Voice.talking else { return }
        last = t; changed = Date(); if !awake, Ear.command(t) != nil { awake = true; woke() }
    }
    private func check() {
        guard awake else { return }; let quiet = Date().timeIntervalSince(changed)
        if let c = Ear.command(last), !c.isEmpty { if quiet > 1.4 { awake = false; last = ""; line?.forget(); heard(c) } }
        else if quiet > 8 { awake = false; last = ""; line?.forget() }
    }
    private func stop() { timer?.invalidate(); timer = nil; round += 1; awake = false; if engine.isRunning { engine.inputNode.removeTap(onBus: 0); engine.stop() }; line?.end(); line = nil }

    /// Sound in, words out. While the room is quiet nothing is passed on, so the speech reader rests.
    final class Line {
        struct Trouble: Error { let why: String }
        private let analyzer: SpeechAnalyzer, format: AVAudioFormat, feed: AsyncStream<AnalyzerInput>.Continuation, lock = NSLock()
        private var turn: AVAudioConverter?, floor: Float = 0.004, before: [AVAudioPCMBuffer] = [], said = "", from = CMTime.zero, at = CMTime.zero, reader: Task<Void, Never>?
        private(set) var passed = 0, held = 0

        init(_ out: @escaping (String) -> Void) async throws {
            let no = Trouble(why: "This Mac can't turn English speech into words by itself yet. Turn on Dictation in System Settings, Keyboard, then try again.")
            let here = Locale.current.language.languageCode?.identifier == "en" ? Locale.current : Locale(identifier: "en-US")
            var l = await SpeechTranscriber.supportedLocale(equivalentTo: here); if l == nil { l = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en-US")) }; guard let l else { throw no }
            let t = SpeechTranscriber(locale: l, preset: .progressiveTranscription)
            _ = try? await AssetInventory.reserve(locale: l)
            guard await AssetInventory.status(forModules: [t]) == .installed, let f = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t]) else { throw no }
            analyzer = SpeechAnalyzer(modules: [t]); format = f; let (s, c) = AsyncStream<AnalyzerInput>.makeStream(); feed = c
            let hints = AnalysisContext(); hints.contextualStrings = [.general: ["Sarathi", "Hey Sarathi"]]; try? await analyzer.setContext(hints)
            reader = Task { [weak self] in
                do { for try await r in t.results { guard let self else { return }; if let x = self.take(String(r.text.characters), r.range, r.isFinal) { out(x) } } } catch { }
            }
            try await analyzer.start(inputSequence: s)
        }
        /// Finished words plus the ones still being worked out. Anything from before the last request is dropped.
        private func take(_ t: String, _ r: CMTimeRange, _ done: Bool) -> String? {
            lock.lock(); defer { lock.unlock() }; if r.start < from { return nil }
            let all = said + t; if done { said = String(all.suffix(400)) }; return all.trimmingCharacters(in: .whitespaces)
        }
        func forget() { lock.lock(); said = ""; from = at; lock.unlock() }
        func add(_ b: AVAudioPCMBuffer) {
            if turn == nil || turn!.inputFormat != b.format { turn = AVAudioConverter(from: b.format, to: format) }
            guard let turn, let o = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(Double(b.frameLength) * format.sampleRate / b.format.sampleRate) + 32) else { return }
            var given = false; turn.convert(to: o, error: nil) { _, s in if given { s.pointee = .noDataNow; return nil }; given = true; s.pointee = .haveData; return b }; guard o.frameLength > 0 else { return }
            var sum: Float = 0; let n = Int(o.frameLength)
            if let p = o.floatChannelData?[0] { for i in 0..<n { sum += p[i] * p[i] } } else if let p = o.int16ChannelData?[0] { for i in 0..<n { let x = Float(p[i]) / 32768; sum += x * x } }
            let level = (sum / Float(n)).squareRoot(); floor = level < floor ? max(0.0005, level) : min(0.02, floor * 1.002)
            if level > max(0.003, floor * 2.5) { quiet = 0 } else { quiet += Double(n) / format.sampleRate }
            if quiet < 1.6 { for x in before { send(x) }; before = []; send(o) } else { held += 1; before.append(o); if before.count > 10 { before.removeFirst() } }
        }
        private var quiet = 99.0
        private func send(_ b: AVAudioPCMBuffer) { passed += 1; lock.lock(); at = at + CMTime(value: CMTimeValue(b.frameLength), timescale: CMTimeScale(format.sampleRate)); lock.unlock(); feed.yield(AnalyzerInput(buffer: b)) }
        func end() { feed.finish(); reader?.cancel(); let a = analyzer; Task { await a.cancelAndFinishNow() } }
        /// For the tests: waits for the last words.
        func finish() async { feed.finish(); try? await analyzer.finalizeAndFinishThroughEndOfInput(); await reader?.value }
    }
    /// `SARATHI --hear a.aiff b.aiff`: plays sound files through the same path as the microphone, with quiet around them.
    static func test(_ files: [String]) async {
        for f in files {
            guard let a = try? AVAudioFile(forReading: URL(fileURLWithPath: f)) else { print("can't open", f); continue }
            var words = ""; do {
                let l = try await Line { words = $0 }; let t = Date()
                func quiet(_ s: Double) { for _ in 0..<Int(s * 10) { let b = AVAudioPCMBuffer(pcmFormat: a.processingFormat, frameCapacity: AVAudioFrameCount(a.processingFormat.sampleRate / 10))!; b.frameLength = b.frameCapacity; l.add(b) } }
                quiet(3); while let b = AVAudioPCMBuffer(pcmFormat: a.processingFormat, frameCapacity: 2048), (try? a.read(into: b)) != nil, b.frameLength > 0 { l.add(b) }; quiet(3)
                await l.finish(); print((f as NSString).lastPathComponent, "|", words, "|", command(words).map { "WOKE: \($0)" } ?? "-", String(format: "| %.2fs, held %d%%", Date().timeIntervalSince(t), l.held * 100 / max(1, l.held + l.passed)))
            } catch { print("error", (error as? Line.Trouble)?.why ?? "\(error)") }
        }
    }
}
