import Foundation
import Security

/// Looks things up online: Wikipedia for facts and the day's news, or the whole web through Brave
/// Search if you add your own key. Whatever comes back is only ever read out, never acted on.
enum Web {
    struct Note { let title, url: String; var text: String }
    struct Found { var notes: [Note] = []; var ready: String? = nil; var warning: String? = nil }
    static var on: Bool { UserDefaults.standard.object(forKey: "webAnswers") as? Bool ?? true }

    // MARK: what to look up

    /// The topic of a news question ("" means all of it), or nil if it isn't one.
    static func newsTopic(_ t: String) -> [String]? {
        let s = t.lowercased().replacingOccurrences(of: "’", with: "'")
        guard s.firstMatch(of: #/\b(?:news|headlines)\b|^what(?:'s| is|s) (?:happening|going on) (?:in|around) /#) != nil,
              s.firstMatch(of: #/^(?:open|play|watch|search|google|look|find|go to|add|put|remind|email|mail|text|message|tell (?!me)|write|note|close|show me videos|start|focus)\b|\b(?:my|our|good|bad|great|channel|app|website|paper)\b/#) == nil else { return nil }
        return words(s).filter { !["news", "headline", "happening", "going", "latest", "today", "yesterday", "recent", "current", "top", "breaking", "world", "give", "show", "read", "around", "there", "week", "please", "new", "now", "right", "update", "any"].contains($0) }
    }
    /// General knowledge can go online. Anything about you, or about "him" or "that", stays here.
    static func wants(_ t: String) -> Bool {
        if newsTopic(t) != nil { return true }
        let s = t.lowercased().replacingOccurrences(of: "’", with: "'").replacing(#/^(?:please |can you |could you )?(?:tell me|explain)(?: about| to me)? /#, with: "what ")
        return s.firstMatch(of: #/^(?:what|who|when|where|which|why|how|is|are|was|were|did|does|do|has|have|define)\b/#) != nil
            && s.firstMatch(of: #/\b(?:i|im|my|mine|me|we|us|our|you|your|yours|yourself|he|she|his|her|him|they|them|their|it|this|that|these|those|joke|poem|story)\b/#) == nil
            && words(s).count > 0
    }
    private static let plain: Set<String> = ["a", "an", "the", "of", "in", "on", "at", "to", "for", "from", "by", "with", "and", "or", "is", "are", "was", "were", "be", "been", "do", "does", "did", "has", "have", "had", "can", "will", "what", "whats", "who", "whos", "when", "where", "which", "why", "how", "tell", "me", "about", "explain", "define", "mean", "meaning", "s", "it", "there", "i", "you", "work", "become", "happen", "many", "much"]
    static func words(_ t: String) -> [String] {
        t.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !plain.contains($0) }.map { $0.count > 4 && $0.hasSuffix("s") && !$0.hasSuffix("ss") ? String($0.dropLast()) : $0 }
    }

    // MARK: getting it

    /// Nothing is kept on disk, and a redirect is refused so the search key can't travel to another site.
    private final class Stay: NSObject, URLSessionTaskDelegate {
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest q: URLRequest, completionHandler done: @escaping (URLRequest?) -> Void) { done(nil) }
    }
    private static let net: URLSession = { let c = URLSessionConfiguration.ephemeral; c.timeoutIntervalForRequest = 10; c.timeoutIntervalForResource = 15; c.httpAdditionalHeaders = ["User-Agent": "SarathiAssistant/1.3 (https://github.com/DevadathanBijunath/sarathi)"]; return URLSession(configuration: c, delegate: Stay(), delegateQueue: nil) }()
    struct Refused: Error { let code: Int }
    static func json(_ base: String, _ q: [String: String], _ headers: [String: String] = [:]) async throws -> [String: Any] {
        var u = URLComponents(string: base)!; u.queryItems = q.map { URLQueryItem(name: $0.key, value: $0.value) }
        u.percentEncodedQuery = u.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var r = URLRequest(url: u.url!); headers.forEach { r.setValue($0.value, forHTTPHeaderField: $0.key) }
        let (d, a) = try await net.data(for: r); let code = (a as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw Refused(code: code) }
        return try JSONSerialization.jsonObject(with: d) as? [String: Any] ?? [:]
    }
    /// For Pilot mode's online AI: the same strict connection, with longer to think.
    static func send(_ q: URLRequest) async throws -> Data {
        var q = q; q.timeoutInterval = 45; let (d, a) = try await slow.data(for: q); let code = (a as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw Refused(code: code) }; return d
    }
    private static let slow = URLSession(configuration: .ephemeral, delegate: Stay(), delegateQueue: nil)
    private static func wiki(_ q: [String: String]) async throws -> [String: Any] { try await json("https://en.wikipedia.org/w/api.php", q.merging(["format": "json", "formatversion": "2", "action": q["action"] ?? "query"]) { a, _ in a }) }

    static func look(_ q: String, room: Int) async throws -> Found {
        var out = Found()
        if let topic = newsTopic(q) {
            let n = try await headlines(topic)
            if !n.isEmpty { out.notes = Array(n.prefix(5)); out.ready = out.notes.map { "• \($0.text)" }.joined(separator: "\n"); return out }
            if !hasKey { out.ready = "I didn't find that in the last few days of Wikipedia's news. Try: search \(topic.joined(separator: " ")) news"; return out }
        }
        if hasKey {
            do { out.notes = try await brave(q, room: room); if !out.notes.isEmpty { return out } }
            catch let e as Refused { out.warning = e.code == 429 ? "Brave Search's limit is used up, so I only checked Wikipedia." : "Brave Search didn't accept the key, so I only checked Wikipedia." }
            catch { out.warning = "I couldn't reach Brave Search, so I only checked Wikipedia." }
        }
        out.notes = try await encyclopedia(q, room: room); return out
    }

    /// The best Wikipedia pages for a question, cut down to the parts that talk about it.
    static func encyclopedia(_ q: String, room: Int) async throws -> [Note] {
        let key = words(q); if key.isEmpty { return [] }
        // Four requests in all: the openings of the best pages, found two ways, then all of the top two.
        func pages(_ q: [String: String]) async throws -> [(title: String, url: String, text: String)] {
            let r = (((try await wiki(q.merging(["prop": "extracts|info", "inprop": "url", "explaintext": "1", "redirects": "1"]) { a, _ in a }))["query"] as? [String: Any])?["pages"] as? [[String: Any]] ?? [])
            return r.sorted { ($0["index"] as? Int ?? 0) < ($1["index"] as? Int ?? 0) }.compactMap { p in (p["title"] as? String).flatMap { t in (p["fullurl"] as? String).flatMap { u in (p["extract"] as? String).map { (t, u, $0) } } } }
        }
        func search(_ s: String) async throws -> [(title: String, url: String, text: String)] { try await pages(["generator": "search", "gsrsearch": String(s.prefix(290)), "gsrlimit": "3", "exintro": "1", "exlimit": "max"]) }
        // The whole question and just its main words find different pages, so take the best of both.
        let a = try await search(q), b = try await search(key.joined(separator: " "))
        var hits: [(title: String, url: String, text: String)] = []; for i in 0..<3 { for l in [a, b] where i < l.count && !hits.contains(where: { $0.title == l[i].title }) { hits.append(l[i]) } }
        let first = hits.first?.title   // Wikipedia's own top pick for the whole question
        // Read all of the first page, and of the one whose name fits the question best: "2026 World Cup", not "2026 World Cup Group A".
        func fit(_ t: String) -> Double { let w = Set(words(t)), k = Set(key); return Double(w.intersection(k).count) - 0.6 * Double(w.subtracting(k).count) }
        if let i = hits.indices.max(by: { fit(hits[$0].title) - Double($0) * 0.01 < fit(hits[$1].title) - Double($1) * 0.01 }), i > 0, fit(hits[i].title) > fit(hits[0].title) { let b = hits.remove(at: i); hits.insert(b, at: fit(b.title) >= 1 ? 0 : 1) }
        // "the capital of France", "who wrote Romeo and Juliet": unless a page is about just that, the named thing's own page knows best.
        if let m = q.firstMatch(of: #/\b(?:of|wrote|painted|invented|discovered|composed|directed|made|created|founded|built|designed) (?:the )?(\p{Lu}[\p{L}'’-]*(?: (?:(?:and|of|the|in|a|for|to) )*\p{Lu}[\p{L}'’-]*)*)[?.! ]*$/#), fit(hits.first?.title ?? "") < 2, hits.first?.title != String(m.1), let p = try? await pages(["titles": String(m.1), "exintro": "1"]).first { hits.removeAll { $0.title == p.title }; hits.insert(p, at: 0) }
        for i in 0..<min(2, hits.count) { if let full = try? await pages(["titles": hits[i].title]).first { hits[i] = full } }
        var parts: [(page: Int, text: String, words: Set<String>, bonus: Double)] = [], notes: [Note] = []
        for (i, h) in hits.prefix(4).enumerated() {
            notes.append(Note(title: h.title, url: h.url, text: "")); let name = Set(words(h.title).map(stem))
            for (k, p) in passages(h.text).enumerated() { parts.append((i, p, Set(words(p).map(stem)), Double(name.intersection(key.map(stem)).count) * 0.4 + (k == 0 ? 1.5 : k < 6 ? 0.5 : 0) - Double(i) * 0.4)) }
        }
        // A word that few passages use says more about the question than one they all use.
        let want = Set(key.map(stem)); var weight: [String: Double] = [:]
        for w in want { let n = parts.filter { $0.words.contains(w) }.count; weight[w] = log(1 + Double(parts.count) / Double(1 + n)) }
        let now = q.firstMatch(of: #/(?i)^who(?:'s| is|s)\b|\b(?:current|now)\b/#) != nil
        var best: [(part: (page: Int, text: String, words: Set<String>, bonus: Double), score: Double)] = []
        for p in parts {
            var s = p.bonus
            for w in want where p.words.contains(w) { s += weight[w] ?? 0 }
            if now, p.text.firstMatch(of: #/\b(?:incumbent|current(?:ly)?|as of|since) /#) != nil { s += 1.5 }
            best.append((p, s))
        }
        best.sort { $0.score > $1.score }
        if let i = best.firstIndex(where: { notes[$0.part.page].title == first }), i > 1 { let b = best.remove(at: i); best.insert((b.part, best[0].score), at: 1) }
        var left = room, order: [Int] = []
        for (p, s) in best where left > 80 && s > best[0].score * 0.5 { let s = String(p.text.prefix(left)); notes[p.page].text += (notes[p.page].text.isEmpty ? "" : "\n") + s; left -= s.count; if !order.contains(p.page) { order.append(p.page) } }
        return order.map { notes[$0] }
    }
    private static func stem(_ w: String) -> String { w.count > 5 ? String(w.prefix(5)) : w }
    /// Pieces of up to 450 letters that end with a sentence, without the pronunciations small AIs trip over.
    static func passages(_ text: String) -> [String] {
        var out: [String] = []
        for l in text.components(separatedBy: "\n") where l.count > 60 {
            var piece = ""
            for s in l.replacing(#/\s?\([^()]*[^\x00-\x7F–—’‘“”°²³][^()]*\)/#, with: "").components(separatedBy: ". ") {
                if !piece.isEmpty, piece.count + s.count > 450 { out.append(piece); piece = "" }
                piece += (piece.isEmpty ? "" : ". ") + s.prefix(450)
            }
            if piece.count > 30 { out.append(piece) }
            if out.count > 400 { break }
        }
        return out
    }

    /// Wikipedia's list of the day's news. Each story links to the newspaper it came from.
    static func headlines(_ topic: [String]) async throws -> [Note] {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyy_MMMM_d"
        var out: [Note] = [], failed: Error?
        for d in 0..<(topic.isEmpty ? 2 : 4) {
            do {
                let w = ((try await wiki(["action": "parse", "prop": "wikitext", "page": "Portal:Current_events/" + f.string(from: Date().addingTimeInterval(Double(-d) * 86400))]))["parse"] as? [String: Any])?["wikitext"] as? String ?? ""
                out += stories(w, topic)
            } catch { failed = error }
            if out.count >= 5 { break }
        }
        if out.isEmpty, let failed { throw failed }
        return out
    }
    static func stories(_ wikitext: String, _ topic: [String]) -> [Note] {
        var by: [[Note]] = [[]], trail = [String](repeating: "", count: 9)
        for l in wikitext.components(separatedBy: "\n") {
            if l.hasPrefix("'''") || l.hasPrefix(";") { by.append([]); continue }
            let deep = l.prefix { $0 == "*" }.count; guard deep > 0, deep < 9 else { continue }
            let text = clean(l); trail[deep] = text; for k in (deep + 1)..<10 where k < 9 { trail[k] = "" }
            guard let s = l.firstMatch(of: #/\[(https?:\/\/[^\s\]]+)\s+\(?([^\]]+?)\)?\]/#) else { continue }
            let near = Set(words(trail[1...deep].joined(separator: " ")))
            if topic.allSatisfy({ k in near.contains { $0 == k || k.count > 3 && $0.hasPrefix(k) } }) { by[by.count - 1].append(Note(title: clean(String(s.2)), url: String(s.1), text: text)) }
        }
        var out: [Note] = []; for i in 0..<(by.map(\.count).max() ?? 0) { for g in by where i < g.count { out.append(g[i]) } }   // a mix of subjects, not five of one
        return out
    }
    private static func clean(_ l: String) -> String {
        l.replacing(#/<ref.*?<\/ref>|<[^>]+>|\{\{.*?\}\}/#, with: "").replacing(#/\s*\[https?:[^\]]*\]/#, with: "").replacing(#/\[\[(?:[^\]|]*\|)?([^\]]*)\]\]/#) { String($0.1) }
            .replacing(#/'{2,}|^[*:\s]+/#, with: "").trimmingCharacters(in: .whitespaces)
    }

    // MARK: the whole web, with your own key

    static var braveURL = "https://api.search.brave.com/res/v1/llm/context", testKey: String?
    static func brave(_ q: String, room: Int) async throws -> [Note] {
        guard let k = testKey ?? key else { return [] }
        var p = ["q": q.split(separator: " ").prefix(70).joined(separator: " ").prefix(590).description, "maximum_number_of_tokens": "2048"]
        if newsTopic(q) != nil { p["freshness"] = "pw" }
        let all = ((try await json(braveURL, p, ["X-Subscription-Token": k]))["grounding"] as? [String: Any])?["generic"] as? [[String: Any]] ?? []
        var left = room, out: [Note] = []
        for r in all.prefix(4) where left > 80 {
            guard let u = r["url"] as? String, u.hasPrefix("http") else { continue }
            let s = String((r["snippets"] as? [String] ?? []).joined(separator: "\n").prefix(min(left, room / 2))); if s.isEmpty { continue }
            out.append(Note(title: r["title"] as? String ?? u, url: u, text: s)); left -= s.count
        }
        return out
    }
    /// The key sits in the Mac's Keychain. `hasKey` is a plain note that one is there, so nothing has to unlock it to check.
    static var hasKey: Bool { testKey != nil || UserDefaults.standard.bool(forKey: "braveKeySaved") }
    private static func slot(_ n: String) -> [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: testing ? "SARATHI self-test" : n, kSecAttrAccount: "key"] }
    static func stored(_ n: String) -> String? { var r: CFTypeRef?; return SecItemCopyMatching(slot(n).merging([kSecReturnData: true]) { a, _ in a } as CFDictionary, &r) == errSecSuccess ? (r as? Data).flatMap { String(data: $0, encoding: .utf8) } : nil }
    static func store(_ k: String, _ n: String) -> Bool { SecItemDelete(slot(n) as CFDictionary); return k.isEmpty || SecItemAdd(slot(n).merging([kSecValueData: Data(k.utf8)]) { a, _ in a } as CFDictionary, nil) == errSecSuccess }
    static var key: String? { stored("SARATHI Brave Search") }
    @discardableResult static func save(_ k: String) -> Bool { let ok = store(k, "SARATHI Brave Search"); if !testing { UserDefaults.standard.set(ok && !k.isEmpty, forKey: "braveKeySaved") }; return ok }
}

/// `SARATHI --web question...` prints what it finds and answers. `--fake address` stands in for Brave in tests.
func webTest(_ a: [String]) async {
    setvbuf(stdout, nil, _IONBF, 0); var a = a; let verbose = a.first == "-v"; if verbose { a.removeFirst() }
    if let i = a.firstIndex(of: "--fake"), i + 1 < a.count, a[i + 1].hasPrefix("http://127.0.0.1:") { Web.braveURL = a[i + 1]; Web.testKey = "test"; a.removeSubrange(i...i + 1) }
    for q in a {
        let t = Date(); print("Q \(q)"); guard Web.wants(q) else { print("  stays on this Mac"); continue }
        do {
            let f = try await Web.look(q, room: 2000); print(String(format: "  looked in %.1fs", Date().timeIntervalSince(t)), f.notes.map { "\($0.title) (\($0.text.count))" }, f.warning ?? "")
            if verbose { f.notes.forEach { print("  [\($0.title)] \($0.text)") } }
            var s = f.ready ?? ""; if f.ready == nil { s = try await AppleAI.fromNotes(q, f.notes) { _ in } ?? "(memory)" }
            print("A \(s)"); print(String(format: "  %.1fs", Date().timeIntervalSince(t)), f.notes.prefix(3).map(\.url))
        } catch { print("  ERROR \(error)") }
    }
}
