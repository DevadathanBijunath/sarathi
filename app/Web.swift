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
    /// "Why is the sky blue", "how do vaccines work": the Mac's own AI knows these, so there's nothing to wait for.
    static func timeless(_ q: String) -> Bool { q.firstMatch(of: #/(?i)^(?:please |can you |could you )?(?:explain )?(?:why (?:is|are|do|does|did|can|can't|don't|doesn't)|how (?:do|does|can|are|is) .*\b(?:work|works|made|form|formed|fly|happen|grow)|how to)\b/#) != nil && q.firstMatch(of: #/(?i)\b(?:now|today|currently|latest|recent|recently|this (?:week|month|year)|20[2-9]\d|price|news|war|election)\b/#) == nil }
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
        if let n = await fact(q) { out.notes = [n]; out.ready = n.text; return out }
        if let n = await opening(q) { out.notes = [n]; out.ready = n.text; return out }
        if hasKey {
            do { out.notes = try await brave(q, room: room); if !out.notes.isEmpty { return out } }
            catch let e as Refused { out.warning = e.code == 429 ? "Brave Search's limit is used up, so I only checked Wikipedia." : "Brave Search didn't accept the key, so I only checked Wikipedia." }
            catch { out.warning = "I couldn't reach Brave Search, so I only checked Wikipedia." }
        }
        out.notes = try await encyclopedia(q, room: room); return out
    }

    /// Questions with one exact answer, which Wikidata keeps as a fact. No AI, so nothing is made up. | what to look up | what the office must be called | the answer
    private static let facts: [(String, String, String, String)] = [
        (#"who (?:wrote|is the author of|was the author of) (.+?)"#, "P50 P86", "", "T was written by V."),
        (#"who painted (.+?)"#, "P170", "", "T was painted by V."),
        (#"who (?:sculpted|drew|made) (.+?)"#, "P170", "", "T was made by V."),
        (#"who directed (.+?)"#, "P57", "", "T was directed by V."),
        (#"who composed (.+?)"#, "P86", "", "T was composed by V."),
        (#"who (?:invented|discovered) (.+?)"#, "P61", "", "T: V."),
        (#"who (?:founded|started|created) (.+?)"#, "P112 P170", "", "T was founded by V."),
        (#"what(?:'s|s| is) the capital(?: city)? of (.+?)"#, "P36", "", "The capital of T is V."),
        (#"what(?:'s|s| is) the (?:currency|money) (?:of|in|used in) (.+?)"#, "P38", "", "The currency of T is the V."),
        (#"(?:what(?:'s|s| is) the population of|how many people (?:live|are) in) (.+?)"#, "P1082", "", "T has about V peopleY."),
        (#"who(?:'s|s| is) the (?:current )?president of (.+?)"#, "P35", "P1906 president", "The president of T is V."),
        (#"who(?:'s|s| is) the (?:current )?(?:prime minister|pm) of (.+?)"#, "P6", "P1313 prime minister", "The prime minister of T is V."),
        (#"how (?:tall|high) is (.+?)"#, "P2048 P2044", "", "T is V tall."),
        (#"how long is (.+?)"#, "P2043", "", "T is V long."),
        (#"how old is (.+?)"#, "P569", "", "AGE"),
        (#"when(?: was|'s|s| is) (.+?) (?:born|birthday)"#, "P569", "", "T was born on V."),
        (#"where was (.+?) born"#, "P19", "", "T was born in V."),
        (#"when did (.+?) die"#, "P570", "", "T died on V."),
        (#"who(?:'s|s| is) the (?:current )?(?:ceo|chief executive|boss) (?:of|at) (.+?)"#, "P169", "", "The CEO of T is V."),
        (#"when did (.+?) end"#, "P582", "", "T ended on V."),
        (#"when did (.+?) (?:start|begin)"#, "P580", "", "T began on V."),
    ]
    static func ask(_ q: String) -> (Int, String)? {
        let t = q.replacingOccurrences(of: "’", with: "'")
        for (i, f) in facts.enumerated() { if let r = try? Regex("(?i)(?:please |can you |could you )?(?:tell me )?" + f.0 + "[?.! ]*"), let m = t.wholeMatch(of: r), m.output.count > 1, let s = m.output[1].substring { let x = s.replacing(#/^(?i:the|a|an) /#, with: ""); return x.contains(#/\b(?i:it|this|that|he|she|they|him|her|you|i|my|your)\b/#) || x.count > 60 ? nil : (i, String(x)) } }
        return nil
    }
    static func fact(_ q: String) async -> Note? {
        guard let (i, s) = ask(q) else { return nil }
        if facts[i].1 == "P169", let n = await fact(q, i, s + " (company)") { return n }   // the company, not the fruit
        return await fact(q, i, s)
    }
    private static func fact(_ q: String, _ i: Int, _ s: String) async -> Note? {
        let f = facts[i], data = "https://www.wikidata.org/w/api.php"
        guard let r = try? await wiki(["prop": "info|pageprops", "inprop": "url", "redirects": "1", "titles": s]), let p = ((r["query"] as? [String: Any])?["pages"] as? [[String: Any]])?.first,
              let pp = p["pageprops"] as? [String: Any], pp["disambiguation"] == nil, let id = pp["wikibase_item"] as? String, let title = p["title"] as? String, let url = p["fullurl"] as? String else { return nil }
        // Only the facts that are needed: everything known about a country is millions of letters.
        var need: [String] = f.1.components(separatedBy: " "); if f.2 != "" { need.append(f.2.components(separatedBy: " ")[0]) }; if f.3 == "AGE" { need.append("P570") }; let wanted = need
        guard let c = try? await withThrowingTaskGroup(of: (String, [[String: Any]]).self, returning: [String: [[String: Any]]].self, body: { g in
            for k in wanted { g.addTask { let r = try await json(data, ["action": "wbgetclaims", "entity": id, "property": k, "format": "json"]), l = (r["claims"] as? [String: Any])?[k]; return (k, l as? [[String: Any]] ?? []) } }
            var o: [String: [[String: Any]]] = [:]; for try await (k, v) in g { o[k] = v }; return o }) else { return nil }
        /// The preferred facts, or else all that still hold.
        var asOf = ""; func year(_ x: [String: Any]) -> String { ((((x["qualifiers"] as? [String: Any])?["P585"] as? [[String: Any]])?.first?["datavalue"] as? [String: Any])?["value"] as? [String: Any])?["time"] as? String ?? "" }
        func get(_ k: String) -> [Any] {
            let l = (c[k] ?? []).filter { $0["rank"] as? String != "deprecated" && ($0["qualifiers"] as? [String: Any])?["P582"] == nil }; var best = l.filter { $0["rank"] as? String == "preferred" }
            if k == "P1082", let new = l.max(by: { year($0) < year($1) }), year(new) > "" { best = [new]; asOf = String(year(new).dropFirst().prefix(4)) }
            return (best.isEmpty ? l : best).compactMap { (($0["mainsnak"] as? [String: Any])?["datavalue"] as? [String: Any])?["value"] }
        }
        guard let v = f.1.split(separator: " ").lazy.map({ get(String($0)) }).first(where: { !$0.isEmpty }) else { return nil }
        let the = q.range(of: "the " + s, options: .caseInsensitive) != nil && !title.lowercased().hasPrefix("the "), name = (the ? "the " : "") + title.replacing(#/ \(.*\)$/#, with: ""); var say = ""
        if let t = v[0] as? [String: Any], let when = t["time"] as? String, let d = day(when, t["precision"] as? Int ?? 0) {
            if f.3 == "AGE" {
                guard let b = d.date else { return nil }; let end = (get("P570").first as? [String: Any]).flatMap { x in (x["time"] as? String).flatMap { day($0, x["precision"] as? Int ?? 0) } }
                if !get("P570").isEmpty { guard let end, let x = end.date else { return nil }; return Note(title: title, url: url, text: "\(name) died on \(end.text), aged \(Calendar.current.dateComponents([.year], from: b, to: x).year ?? 0).") }
                let n = Calendar.current.dateComponents([.year], from: b, to: Date()).year ?? 0; return Note(title: title, url: url, text: "\(name) is \(n), born on \(d.text).")
            }
            say = f.3.replacingOccurrences(of: " V.", with: " " + d.text + "."); if d.date == nil { say = say.replacingOccurrences(of: " on " + d.text, with: " in " + d.text) }
        } else if let a = v.last as? [String: Any], let n = Double((a["amount"] as? String ?? "").replacingOccurrences(of: "+", with: "")) {
            let unit = ["Q11573": "metres", "Q174728": "centimetres", "Q3710": "feet", "Q828224": "kilometres", "Q253276": "miles", "1": ""][(a["unit"] as? String ?? "").components(separatedBy: "/").last ?? ""]
            guard let unit, unit != "" || f.1 == "P1082" else { return nil }; let k = NumberFormatter(); k.locale = Locale(identifier: "en_US"); k.numberStyle = .decimal; k.maximumFractionDigits = 2
            let big = n >= 1e9 ? String(format: "%.2f billion", n / 1e9) : n >= 1e6 ? String(format: "%.1f million", n / 1e6) : k.string(from: n as NSNumber) ?? ""; say = f.3.replacingOccurrences(of: "V", with: (f.1 == "P1082" ? big : k.string(from: n as NSNumber) ?? "") + (unit == "" ? "" : " " + unit)).replacingOccurrences(of: "Y.", with: asOf == "" ? "." : ", counted in \(asOf).")
        } else {
            let ids = v.prefix(3).compactMap { ($0 as? [String: Any])?["id"] as? String }, office = f.2.split(separator: " ", maxSplits: 1).map(String.init), post = office.isEmpty ? nil : (get(office[0]).first as? [String: Any])?["id"] as? String
            guard !ids.isEmpty, let n = try? await json(data, ["action": "wbgetentities", "ids": (ids + [post].compactMap { $0 }).joined(separator: "|"), "props": "labels", "languages": "en|mul", "format": "json"]), let all = n["entities"] as? [String: Any] else { return nil }
            func label(_ i: String) -> String? { let l = (all[i] as? [String: Any])?["labels"] as? [String: Any]; return ((l?["en"] ?? l?["mul"]) as? [String: Any])?["value"] as? String }
            if !office.isEmpty { guard let post, let l = label(post) else { return nil }; if !l.lowercased().contains(office[1]) { guard office[1] == "president", let v = label(ids[0]) else { return nil }; return Note(title: title, url: url, text: up("\(name) doesn't have a president. Its head of state is \(v).")) } }
            let w = ids.compactMap(label); guard w.count == ids.count else { return nil }; say = f.3.replacingOccurrences(of: "V", with: w.count < 2 ? w[0] : w.dropLast().joined(separator: ", ") + " and " + w.last!)
            if f.1 == "P61" { say = "\(name) is credited to " + say.dropFirst(3) }
        }
        return Note(title: title, url: url, text: up(say.hasPrefix("T ") ? name + say.dropFirst(1) : say.replacing(#/\bT\b/#, with: name, maxReplacements: 1)).replacingOccurrences(of: "..", with: "."))
    }
    private static func up(_ s: String) -> String { s.hasPrefix("the ") ? "T" + s.dropFirst() : s }
    /// "+1945-09-02T00:00:00Z" as words. The date is only there when the day is known.
    private static func day(_ t: String, _ p: Int) -> (text: String, date: Date?)? {
        guard p >= 9, let m = t.firstMatch(of: #/^\+0*(\d{1,4})-(\d\d)-(\d\d)/#), let y = Int(m.1) else { return nil }; if p < 11 { return (String(y), nil) }
        guard let mo = Int(m.2), let d = Int(m.3), (1...12).contains(mo), let x = Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: mo, day: d)) else { return nil }
        return ("\(d) \(["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"][mo - 1]) \(y)", x)
    }
    /// "What is a black hole", "who was Marie Curie", "tell me about volcanoes": the thing itself, or nil when it's any other kind of question.
    static func subject(_ q: String) -> String? {
        guard let m = q.replacingOccurrences(of: "’", with: "'").wholeMatch(of: #/(?i)(?:please |can you |could you )?(?:(?:what|who)(?:'s|s| is| are| was| were)|(?:tell me|what do you know) about|explain|define) (?:an? |the )?(.+?)[?.! ]*/#) else { return nil }
        let x = String(m.1); if x.firstMatch(of: #/(?i)\b(?:of|in|on|at|for|to|by|from|with|and|or|than|between|what|why|how|when|where|who|which|if|is|are|do|does|current|currently|latest|best|new|next|now|today|wrong|up|happening|going|difference|most|first|last|biggest|largest|president|minister|price|capital|population|weather|time)\b/#) != nil { return nil }
        return (1...4).contains(words(x).count) ? x : nil
    }
    /// The first lines of the page about that thing. This is the quickest answer there is, and it needs no AI.
    static func opening(_ q: String) async -> Note? {
        guard let s = subject(q), let r = try? await wiki(["prop": "extracts|info|pageprops", "ppprop": "disambiguation", "inprop": "url", "explaintext": "1", "exintro": "1", "redirects": "1", "titles": s]),
              let p = ((r["query"] as? [String: Any])?["pages"] as? [[String: Any]])?.first, p["pageprops"] == nil, let t = p["title"] as? String, let u = p["fullurl"] as? String, var x = p["extract"] as? String else { return nil }
        let k = Set(words(s).map(stem)), w = Set(words(t.replacing(#/ \(.*\)$/#, with: "")).map(stem)); guard k.isSubset(of: w) || w.isSubset(of: k) && !w.isEmpty else { return nil }
        for _ in 0..<3 { x = x.replacing(#/\s*\([^()]*\)/#, with: "") }
        let l = Voice.pieces(x.components(separatedBy: "\n").first ?? "", first: false); guard let a = l.first, a.count > 30 else { return nil }
        return Note(title: t, url: u, text: l.count > 1 && a.count + l[1].count < 330 ? a + " " + l[1] : a)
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
        async let one = search(q), two = search(key.joined(separator: " ")); let a = try await one, b = try await two
        var hits: [(title: String, url: String, text: String)] = []; for i in 0..<3 { for l in [a, b] where i < l.count && !hits.contains(where: { $0.title == l[i].title }) { hits.append(l[i]) } }
        let first = hits.first?.title   // Wikipedia's own top pick for the whole question
        // Read all of the first page, and of the one whose name fits the question best: "2026 World Cup", not "2026 World Cup Group A".
        func fit(_ t: String) -> Double { let w = Set(words(t)), k = Set(key); return Double(w.intersection(k).count) - 0.6 * Double(w.subtracting(k).count) }
        if let i = hits.indices.max(by: { fit(hits[$0].title) - Double($0) * 0.01 < fit(hits[$1].title) - Double($1) * 0.01 }), i > 0, fit(hits[i].title) > fit(hits[0].title) { let b = hits.remove(at: i); hits.insert(b, at: fit(b.title) >= 1 ? 0 : 1) }
        // "the capital of France", "who wrote Romeo and Juliet": unless a page is about just that, the named thing's own page knows best.
        if let m = q.firstMatch(of: #/\b(?:of|wrote|painted|invented|discovered|composed|directed|made|created|founded|built|designed) (?:the )?(\p{Lu}[\p{L}'’-]*(?: (?:(?:and|of|the|in|a|for|to) )*\p{Lu}[\p{L}'’-]*)*)[?.! ]*$/#), fit(hits.first?.title ?? "") < 2, hits.first?.title != String(m.1), let p = try? await pages(["titles": String(m.1), "exintro": "1"]).first { hits.removeAll { $0.title == p.title }; hits.insert(p, at: 0) }
        let names = hits.prefix(2).map(\.title); async let p0 = names.count > 0 ? try? pages(["titles": names[0]]).first : nil, p1 = names.count > 1 ? try? pages(["titles": names[1]]).first : nil
        if let f = await p0 { hits[0] = f }; if let f = await p1 { hits[1] = f }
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
