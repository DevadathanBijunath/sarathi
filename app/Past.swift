import Foundation

/// Remembers your chats, so you can carry on where you left off. One file on this Mac, readable only by you. The last few turns go along with a question to the online brain, if you've turned that on. Nothing else is sent anywhere.
enum Past {
    struct Turn: Codable, Equatable { var at: Date, q: String, a: String, full: String? = nil }   // full: a follow-up said in full
    static var on: Bool { UserDefaults.standard.object(forKey: "keepsChats") as? Bool ?? true }
    static var now: () -> Date = { Date() }
    private static let file = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Application Support/SARATHI/chats.json")
    private static let most = 1000
    static var turns: [Turn] = testing ? [] : ((try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([Turn].self, from: $0) } ?? [])
    /// Where this chat began. "clear" starts a new one but keeps the old ones.
    private static var began: Date = testing ? .distantPast : (UserDefaults.standard.object(forKey: "chatBegan") as? Date ?? .distantPast)

    private static var full: String?
    static func add(_ q: String, _ a: String) {
        defer { full = nil }
        guard !q.isEmpty, !Extras.isSecret(q), !Extras.isSecret(a) else { return }
        turns.append(Turn(at: now(), q: String(q.prefix(400)), a: String(a.prefix(700)), full: full)); if turns.count > most { turns.removeFirst(turns.count - most) }
        save()
    }
    private static func save() {
        if testing || !on { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(turns), (try? d.write(to: file, options: .atomic)) != nil { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) }
    }
    static func fresh() { began = now(); if !testing { UserDefaults.standard.set(began, forKey: "chatBegan") } }
    static func wipe() { turns = []; fresh(); if !testing { try? FileManager.default.removeItem(at: file) } }
    /// What to show when the app opens again.
    static func shown() -> [Turn] { on ? Array(turns.filter { $0.at > began }.suffix(12)) : [] }
    /// The last few things said, if it was just now.
    static func recent() -> [Turn] { Array(turns.filter { $0.at > began && now().timeIntervalSince($0.at) < 1800 }.suffix(4)) }

    // MARK: follow-ups

    /// "how old is he?" and "what about France?" only make sense with what came before.
    static func leans(_ t: String) -> Bool {
        let s = t.lowercased().replacingOccurrences(of: "’", with: "'"), n = s.split(separator: " ").count
        if s.range(of: "^(?:and|but|or|so|also|what about|how about|what else|who else|which one|tell me more|more about|go on|why not|really)\\b|^(?:why|how|when|where|who|more)[?.! ]*$|^(?:why|how) (?:so|come)[?.! ]*$", options: .regularExpression) != nil { return true }
        return n <= 14 && s.range(of: "\\b(?:he|she|him|her|his|hers|they|them|their|theirs|its|that|those|these|there|the (?:first|second|third|last|other) one)\\b|\\bit\\b(?! (?:raining|sunny|cold|hot|snowing|today|now)\\b)", options: .regularExpression) != nil
    }
    static func talk(_ t: [Turn], _ room: Int = 260) -> String { t.map { "User: \($0.q)" + ($0.a.isEmpty ? "" : "\nSarathi: \($0.a.prefix(room))") }.joined(separator: "\n") }
    /// Says the follow-up in full. It may only use words from this chat, so nothing made up gets in. Nil means it stays as it was.
    static func whole(_ q: String) async -> String? {
        let r = recent(); full = nil; guard !r.isEmpty, leans(q) else { return nil }
        if let s = swap(q, r.last!) { full = s; return s }
        guard AppleAI.problem == nil, !Cloud.ready else { return nil }   // the online brain reads the chat itself
        let rules = "Rewrite the user's new message so that it makes sense without the chat. Replace words like he, it, that and there with the name they stand for. Keep the same meaning and keep it short. Don't answer it. If it already makes sense alone, copy it."
        guard let x = try? await AppleAI.limited(12, { try await AppleAI.line(rules, "Chat:\n\(talk(Array(r.suffix(2))))\n\nNew message: \(q)") }) else { return nil }
        full = checked(x, q, r); return full
    }
    private static func find(_ p: String, _ s: String) -> [String]? {
        guard let m = try! NSRegularExpression(pattern: p).firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
        return (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }
    }
    private static let proper = "\\p{Lu}[\\p{L}'’.-]*(?: (?:(?:de|da|van|von|of|the|bin|al) )?\\p{Lu}[\\p{L}'’.-]*)*"
    /// Names in a sentence, leaving out its first word unless more of a name follows it.
    static func names(_ s: String) -> [String] {
        let r = try! NSRegularExpression(pattern: proper)
        return s.components(separatedBy: CharacterSet(charactersIn: "!?\n")).flatMap { $0.components(separatedBy: ". ") }.flatMap { p -> [String] in
            let t = p.trimmingCharacters(in: .whitespaces)
            return r.matches(in: t, range: NSRange(t.startIndex..., in: t)).compactMap { m in
                let x = (t as NSString).substring(with: m.range).replacing(#/['’]s?$/#, with: "").trimmingCharacters(in: CharacterSet(charactersIn: ".'’-")), one = !x.contains(" ")
                return x.count < 2 || one && (m.range.location == 0 && !t.hasPrefix(x + " was") && !t.hasPrefix(x + " is") && !t.hasPrefix(x + " wrote") || ["I", "It", "He", "She", "The", "This", "That", "They", "There"].contains(x)) ? nil : x
            }
        }
    }
    /// The two commonest follow-ups, by rule: "what about Japan?" and "where was he born?". Small AIs get these wrong.
    static func swap(_ q: String, _ last: Turn) -> String? {
        let before = (last.full ?? last.q).trimmingCharacters(in: CharacterSet(charactersIn: " ?!.")), t = q.trimmingCharacters(in: CharacterSet(charactersIn: " ?!.")).replacingOccurrences(of: "’", with: "'")
        if let m = find("(?i)^(?:and |but |so |ok |okay )*(?:what about|how about|and)(?: for| in| of)? ((?!(?:that|it|he|she|they|why|how|what|when|where|who|is|are|does|do|did|can|tell|then|the (?:first|second|third|last|other))\\b)[^,]{2,40})$", t), leansOnQuestion(before) {
            if let old = names(before).last, let r = before.range(of: old, options: .backwards) { return before.replacingCharacters(in: r, with: m[1]) + "?" }
            if let o = find("^(.* (?:of|in|for|about|on|to|is|are) )((?:the |a |an )?[\\w'-]+)$", before) { return o[1] + m[1] + "?" }
            return nil
        }
        guard let p = find("(?i)\\b(he|she|him|her|his)\\b", t) else { return nil }
        // "who is Ada Lovelace" is about her. "who wrote Hamlet" is about whoever the answer names.
        let asked = names(before), told = names(last.a).filter { n in !asked.contains { $0.contains(n) || n.contains($0) } }
        let about = find("(?i)^(?:who (?:is|was)|who's|tell me about|what did|when did|where (?:is|was|did)|how (?:old|tall|rich) (?:is|was)|when (?:is|was)|what (?:is|was))\\b", before) != nil
        guard let who = about ? asked.last ?? told.first : told.first else { return nil }
        let own = p[1].lowercased() == "his" || p[1].lowercased() == "her" && find("(?i)\\bher \\w", t) != nil
        return t.replacingOccurrences(of: "\\b\(p[1])\\b", with: own ? who + "'s" : who, options: .regularExpression) + "?"
    }
    private static func leansOnQuestion(_ s: String) -> Bool { find("(?i)^(?:what|who|when|where|which|why|how|is|are|was|were|do|does|did|can|tell me|weather)\\b", s) != nil }
    static func checked(_ x: String, _ q: String, _ r: [Turn]) -> String? {
        let s = x.trimmingCharacters(in: CharacterSet(charactersIn: " \n\"“”")); if s.isEmpty || s.contains("\n") || s.count > 160 { return nil }
        let from = Set(Web.words(q + " " + talk(r, 700))), new = Web.words(s), kept = Set(new), was = Web.words(q).filter { !["he", "she", "him", "her", "his", "they", "them", "their", "that", "this", "these", "those", "one"].contains($0) }
        if was.filter({ !kept.contains($0) }).count * 2 > was.count { return nil }   // it answered instead of rewriting
        return !new.isEmpty && new.allSatisfy({ w in from.contains(w) || from.contains { $0.count > 3 && w.count > 3 && ($0.hasPrefix(w) || w.hasPrefix($0)) } }) ? s : nil
    }

    // MARK: remembering

    private static func related(_ q: String, _ not: [Turn], _ n: Int) -> [Turn] {
        let k = Extras.keys(q); if k.isEmpty { return [] }
        var found: [(at: Int, t: Turn, fit: Double)] = []
        for (i, t) in turns.enumerated() where !not.contains(t) {
            let fit = Double(k.intersection(Extras.keys(t.q + " " + t.a)).count) / Double(k.count)
            if fit >= 0.5 { found.append((i, t, fit)) }
        }
        found.sort { $0.fit != $1.fit ? $0.fit > $1.fit : $0.at > $1.at }
        return found.prefix(n).map { $0.t }
    }
    /// What the AI should know before it answers: this chat, older chats about the same thing, and what you asked it to remember.
    static func context(_ q: String, _ memories: [String]) -> String {
        let r = recent(), old = on ? related(q, r, 2) : [], k = Extras.keys(q + " " + r.map(\.q).joined(separator: " "))
        let told = memories.filter { !k.isDisjoint(with: Extras.keys($0)) }.suffix(4); var out: [String] = []
        if !told.isEmpty { out.append("The user told you before:\n" + told.map { "- \($0)" }.joined(separator: "\n")) }
        if !old.isEmpty { out.append("From an older chat:\n" + talk(old, 200)) }
        if !r.isEmpty { out.append("This chat so far:\n" + talk(r)) }
        return String(out.joined(separator: "\n\n").suffix(2600))
    }

    private static let filler: Set<String> = ["did", "ask", "asked", "asking", "talk", "talked", "talking", "say", "said", "chat", "chats", "chatted", "discuss", "discussed", "conversation", "conversations", "last", "time", "remember", "question", "questions", "our", "we", "past", "old", "previous", "today", "yesterday", "earlier", "before", "show", "week", "first", "thing", "things", "know", "ago", "day", "days", "on", "history", "were", "was", "just", "sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "me", "my", "you", "your", "i", "that", "have", "been", "this", "tell", "told", "any", "anything", "something", "again"]
    /// Answers "what did we talk about yesterday?" and "what did I ask you about volcanoes?". Nil means you asked something else.
    static func reply(_ t: String) -> String? {
        let s = Rules.tidy(t).lowercased().replacingOccurrences(of: "’", with: "'")
        func has(_ p: String) -> Bool { s.range(of: p, options: .regularExpression) != nil }
        if has("^(?:please )?(?:forget|delete|erase|wipe) (?:all )?(?:of )?(?:our|my|the|your) (?:old |past |previous )?(?:chats?|conversations?|chat history|history)(?: history)?$") { let n = turns.count; wipe(); return n == 0 ? "There were no old chats to delete." : "Done. I've deleted all our old chats." }
        let verb = "(?:talk(?:ed|ing)?|ask(?:ed|ing)?|chat(?:ted|ting)?|discuss(?:ed|ing)?|speak(?:ing)?|say|said)"
        guard has("\\b(?:what|which|when)\\b.*\\b(?:did|have|were|was) (?:i|we)\\b.*\\b\(verb)\\b(?!.* (?:he|she|they|him|her|them)\\b)") || has("\\b(?:do you remember|remember when) (?:when |what )?(?:we|i) \(verb)\\b") || has("\\bwhat did you (?:say|tell me)\\b.*\\babout\\b") || has("^(?:show|see|open|what(?:'s| is| was| were)) (?:me )?(?:my|our) (?:last|old|past|previous|chat) (?:chats?|conversations?|questions?|history)\\b") else { return nil }
        if !on && turns.isEmpty { return "I don't keep our chats. You can turn that on under Talking." }
        var cal = Calendar.current; cal.locale = Locale(identifier: "en_US"); let n = now(); var pool = turns, when = ""
        func day(_ back: Int) -> Date { cal.date(byAdding: .day, value: -back, to: n)! }
        if has("\\byesterday\\b") { pool = pool.filter { cal.isDate($0.at, inSameDayAs: day(1)) }; when = "yesterday" }
        else if has("\\btoday\\b") { pool = pool.filter { cal.isDate($0.at, inSameDayAs: n) }; when = "today" }
        else if has("\\blast week\\b") { pool = pool.filter { n.timeIntervalSince($0.at) < 14 * 86400 && n.timeIntervalSince($0.at) > 86400 }; when = "last week" }
        else if let i = cal.weekdaySymbols.firstIndex(where: { has("\\b\($0.lowercased())\\b") }) { let b = (cal.component(.weekday, from: n) - 1 - i + 7) % 7; let d = day(b == 0 ? 7 : b); pool = pool.filter { cal.isDate($0.at, inSameDayAs: d) }; when = "on \(cal.weekdaySymbols[i])" }
        let topic = Extras.keys(s).subtracting(filler).subtracting(filler.map { Extras.keys($0) }.reduce([], { $0.union($1) }))
        if !topic.isEmpty {
            pool = pool.filter { reply0($0.q) && !topic.isDisjoint(with: Extras.keys($0.q + " " + $0.a)) }
            guard let l = pool.last else { return "I can't find a chat about that\(when.isEmpty ? "" : " " + when)." }
            let more = pool.count > 1 ? "\nWe've talked about it \(pool.count) times." : ""
            return "\(name(l.at, cal)) you asked: “\(l.q)”." + (l.a.isEmpty ? "" : "\nI said: \(l.a)") + more
        }
        pool = pool.filter { reply0($0.q) }
        if pool.isEmpty { return when.isEmpty ? "This is our first chat, so there's nothing to look back on yet." : "We didn't talk \(when)." }
        if has("\\blast (?:question|thing)\\b|\\bjust (?:ask|say)\\b") { let l = pool.last!; return "You asked: “\(l.q)”." + (l.a.isEmpty ? "" : "\nI said: \(l.a)") }
        var seen = Set<String>(); let list = pool.reversed().filter { seen.insert($0.q.lowercased()).inserted }.prefix(6).reversed()
        return (when.isEmpty ? "Lately" : when.prefix(1).uppercased() + when.dropFirst()) + " you asked me:\n" + list.map { "• \($0.q)" }.joined(separator: "\n") + (seen.count > 6 ? "\nand \(seen.count - 6) more." : "")
    }
    /// Leaves out questions about the chats themselves.
    private static func reply0(_ q: String) -> Bool { q.range(of: "\\b(?:did|have|were|was) (?:i|we)\\b.*\\b(?:talk|ask|chat|discuss|say|said)|\\b(?:old|past|previous|last) (?:chats?|conversations?|question)\\b", options: [.regularExpression, .caseInsensitive]) == nil }
    private static func name(_ d: Date, _ cal: Calendar) -> String {
        let n = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now())).day ?? 0
        return n == 0 ? "Earlier today" : n == 1 ? "Yesterday" : n < 7 ? "On " + cal.weekdaySymbols[cal.component(.weekday, from: d) - 1] : "On " + d.formatted(.dateTime.day().month(.wide))
    }

    /// `SARATHI --chat file`: one message per line, an empty line starts a new chat. Nothing is opened or changed. Lines under a message that start with ">" are words its answer must have, split by |.
    static func test(_ path: String) async {
        let all = ((try? String(contentsOfFile: path, encoding: .utf8)) ?? "").components(separatedBy: "\n").filter { !$0.hasPrefix("#") }; var ok = 0, n = 0, a = ""
        for l in all {
            if l.isEmpty { turns = []; continue }
            if l.hasPrefix(">") { n += 1; let want = l.dropFirst().split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }, good = want.contains { a.lowercased().contains($0) }; ok += good ? 1 : 0; print(good ? "  ok" : "  MISS, wanted\(l.dropFirst())"); continue }
            if let r = reply(l) { a = r; print("you: \(l)\n  \(r.replacingOccurrences(of: "\n", with: " / "))"); continue }
            let q = await whole(l) ?? l; a = ""; let c = context(q, [])
            if Web.on, Web.wants(q), !leans(q), let f = try? await AppleAI.limited(20, { try await Web.look(q, room: 2000) }) { a = f.ready ?? ""; if a.isEmpty, !f.notes.isEmpty { a = (try? await AppleAI.fromNotes(q, f.notes) { _ in }) ?? "" }; if !a.isEmpty { print("  (web)") } }
            if a.isEmpty { do { try await AppleAI.limited(40) { try await AppleAI.answer(q, before: c) { a = $0 } } } catch { a = "(\(error))" } }
            print("you: \(l)\(q == l ? "" : "  [\(q)]")\n  \(a.replacingOccurrences(of: "\n", with: " / "))"); add(l, a)
        }
        print("\(ok)/\(n) right")
    }
}
