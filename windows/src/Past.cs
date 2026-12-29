using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace Sarathi {
public class Turn { public DateTime At { get; set; } public string Q { get; set; } public string A { get; set; } public string Full { get; set; } }   // Full: a follow-up said in full
/// Remembers your chats, so you can carry on where you left off. One file on this PC, in your own user folder. Nothing here is sent anywhere.
public static class Past {
    const RegexOptions O = RegexOptions.IgnoreCase; const int Most = 1000;
    public static bool On = true; public static Func<DateTime> Now = () => DateTime.Now; public static List<string> Memories = new List<string>();
    static string file; static DateTime began = DateTime.MinValue; public static List<Turn> Turns = new List<Turn>();
    public class Kept { public DateTime Began { get; set; } public List<Turn> Turns { get; set; } }

    public static void Open(string path) {
        file = path; if (path == null || !File.Exists(path)) return;
        try { var k = Json().Deserialize<Kept>(File.ReadAllText(path)); if (k == null) return; Turns = k.Turns ?? Turns; foreach (var t in Turns) t.At = t.At.ToLocalTime(); began = k.Began.ToLocalTime(); }
        catch (Exception) { try { File.Copy(path, path + ".broken", true); } catch (Exception) { } }
    }
    static JavaScriptSerializer Json() { return new JavaScriptSerializer { MaxJsonLength = 20000000 }; }
    static void Save() { if (file == null || !On) return; try { Directory.CreateDirectory(Path.GetDirectoryName(file)); File.WriteAllText(file + ".new", Json().Serialize(new Kept { Began = began.ToUniversalTime(), Turns = Turns })); if (File.Exists(file)) File.Replace(file + ".new", file, null); else File.Move(file + ".new", file); } catch (IOException) { } catch (UnauthorizedAccessException) { } }
    static string Cut(string s, int n) { return s.Length > n ? s.Substring(0, n) : s; }
    static string full;
    public static void Add(string q, string a) {
        string f = full; full = null; q = q ?? ""; a = a ?? ""; if (q == "" || Extras.IsSecret(q) || Extras.IsSecret(a)) return;
        var l = Turns.LastOrDefault(); if (l != null && l.Q == Cut(q, 400) && (Now() - l.At).TotalSeconds < 90) l.A = Cut((l.A + "\n" + a).Trim(), 700); else Turns.Add(new Turn { At = Now(), Q = Cut(q, 400), A = Cut(a, 700), Full = f });   // one request can have two answers
        if (Turns.Count > Most) Turns.RemoveRange(0, Turns.Count - Most); Save();
    }
    /// "clear" starts a new chat but keeps the old ones.
    public static void Fresh() { began = Now(); Save(); }
    public static void Wipe() { Turns = new List<Turn>(); began = Now(); if (file != null) try { File.Delete(file); } catch (Exception) { } }
    public static List<Turn> Shown() { return On ? Last(Turns.Where(t => t.At > began), 12) : new List<Turn>(); }
    public static List<Turn> Recent() { return Last(Turns.Where(t => t.At > began && (Now() - t.At).TotalSeconds < 1800), 4); }
    static List<T> Last<T>(IEnumerable<T> x, int n) { var l = x.ToList(); return l.Skip(Math.Max(0, l.Count - n)).ToList(); }

    // --- follow-ups: "how old is he?" and "what about France?" only make sense with what came before
    public static bool Leans(string t) {
        string s = t.ToLower().Replace("\u2019", "'"); int n = s.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries).Length;
        if (Regex.IsMatch(s, @"^(?:and|but|or|so|also|what about|how about|what else|who else|which one|tell me more|more about|go on|why not|really)\b|^(?:why|how|when|where|who|more)[?.! ]*$|^(?:why|how) (?:so|come)[?.! ]*$")) return true;
        return n <= 14 && Regex.IsMatch(s, @"\b(?:he|she|him|her|his|hers|they|them|their|theirs|its|that|those|these|there|the (?:first|second|third|last|other) one)\b|\bit\b(?! (?:raining|sunny|cold|hot|snowing|today|now)\b)");
    }
    static string Talk(IEnumerable<Turn> t, int room) { return string.Join("\n", t.Select(x => "User: " + x.Q + (x.A == "" ? "" : "\nSarathi: " + Cut(x.A, room)))); }
    /// Says the follow-up in full. It may only use words from this chat, so nothing made up gets in. Null means it stays as it was.
    public static string Whole(string q) {
        var r = Recent(); full = null; if (r.Count == 0 || !Leans(q)) return null; full = Swap(q, r.Last()); if (full != null || !Ai.Ready || Cloud.Ready) return full;   // the online brain reads the chat itself
        try {
            var f = Ai.Fill("Rewrite the user's new message so that it makes sense without the chat. Replace words like he, it, that and there with the name they stand for. Keep the same meaning and keep it short. Don't answer it. If it already makes sense alone, copy it.",
                "Chat:\n" + Talk(Last(r, 2), 260) + "\n\nNew message: " + q, new { type = "object", properties = new { message = new { type = "string" } }, required = new[] { "message" }, additionalProperties = false });
            object x; return f.TryGetValue("message", out x) && x is string ? full = Checked((string)x, q, r) : null;
        } catch (Exception) { return null; }
    }
    static readonly Regex Proper = new Regex(@"\p{Lu}[\p{L}'\u2019.-]*(?: (?:(?:de|da|van|von|of|the|bin|al) )?\p{Lu}[\p{L}'\u2019.-]*)*");
    /// Names in a sentence, leaving out its first word unless more of a name follows it.
    public static List<string> Names(string s) {
        var o = new List<string>();
        foreach (var p in Regex.Split(s, @"[!?\n]|\. ")) { string t = p.Trim(); foreach (Match m in Proper.Matches(t)) { string x = Regex.Replace(m.Value, @"['\u2019]s?$", "").Trim('.', '\'', '\u2019', '-'); if (x.Length < 2 || !x.Contains(" ") && (m.Index == 0 && !Regex.IsMatch(t, "^" + Regex.Escape(x) + " (?:was|is|wrote)") || Regex.IsMatch(x, "^(?:I|It|He|She|The|This|That|They|There)$"))) continue; o.Add(x); } }
        return o;
    }
    /// The two commonest follow-ups, by rule: "what about Japan?" and "where was he born?". Small AIs get these wrong.
    public static string Swap(string q, Turn last) {
        string before = (last.Full ?? last.Q).Trim(' ', '?', '!', '.'), t = q.Trim(' ', '?', '!', '.').Replace("\u2019", "'");
        var m = Regex.Match(t, @"^(?:and |but |so |ok |okay )*(?:what about|how about|and)(?: for| in| of)? ((?!(?:that|it|he|she|they|why|how|what|when|where|who|is|are|does|do|did|can|tell|then|the (?:first|second|third|last|other))\b)[^,]{2,40})$", O);
        if (m.Success && Regex.IsMatch(before, @"^(?:what|who|when|where|which|why|how|is|are|was|were|do|does|did|can|tell me|weather)\b", O)) {
            string old = Names(before).LastOrDefault(); if (old != null) { int i = before.LastIndexOf(old, StringComparison.Ordinal); return before.Substring(0, i) + m.Groups[1].Value + before.Substring(i + old.Length) + "?"; }
            var o = Regex.Match(before, @"^(.* (?:of|in|for|about|on|to|is|are) )((?:the |a |an )?[\w'-]+)$"); return o.Success ? o.Groups[1].Value + m.Groups[1].Value + "?" : null;
        }
        var p = Regex.Match(t, @"\b(he|she|him|her|his)\b", O); if (!p.Success) return null;
        // "who is Ada Lovelace" is about her. "who wrote Hamlet" is about whoever the answer names.
        var asked = Names(before); var told = Names(last.A).Where(n => !asked.Any(k => k.Contains(n) || n.Contains(k))).ToList();
        bool about = Regex.IsMatch(before, @"^(?:who (?:is|was)|who's|tell me about|what did|when did|where (?:is|was|did)|how (?:old|tall|rich) (?:is|was)|when (?:is|was)|what (?:is|was))\b", O);
        string who = about ? asked.LastOrDefault() ?? told.FirstOrDefault() : told.FirstOrDefault(); if (who == null) return null;
        bool own = p.Value.ToLower() == "his" || p.Value.ToLower() == "her" && Regex.IsMatch(t, @"\bher \w", O);
        return Regex.Replace(t, @"\b" + p.Value + @"\b", (own ? who + "'s" : who).Replace("$", "$$")) + "?";
    }
    public static string Checked(string x, string q, List<Turn> r) {
        string s = x.Trim(' ', '\n', '"', '\u201C', '\u201D'); if (s == "" || s.Contains("\n") || s.Length > 160) return null;
        var from = new HashSet<string>(Web.Words(q + " " + Talk(r, 700))); var made = Web.Words(s);
        var was = Web.Words(q).Where(w => !Regex.IsMatch(w, "^(?:he|she|him|her|his|they|them|their|that|this|these|those|one)$")).ToList(); if (was.Count(w => !made.Contains(w)) * 2 > was.Count) return null;   // it answered instead of rewriting
        return made.Count > 0 && made.All(w => from.Contains(w) || from.Any(k => k.Length > 3 && w.Length > 3 && (k.StartsWith(w) || w.StartsWith(k)))) ? s : null;
    }

    // --- remembering
    static List<Turn> Related(string q, List<Turn> not, int n) {
        var k = Extras.Keys(q); if (k.Count == 0) return new List<Turn>();
        return Turns.Select((t, i) => new { t, i, fit = Extras.Keys(t.Q + " " + t.A).Count(k.Contains) / (double)k.Count }).Where(x => x.fit >= 0.5 && !not.Contains(x.t)).OrderByDescending(x => x.fit).ThenByDescending(x => x.i).Take(n).Select(x => x.t).ToList();
    }
    /// What the AI should know before it answers: older chats about the same thing, and what you asked it to remember. This chat goes to it as real messages.
    public static string Context(string q) {
        var r = Recent(); var old = On ? Related(q, r, 2) : new List<Turn>(); var k = Extras.Keys(q + " " + string.Join(" ", r.Select(x => x.Q)));
        var told = Last(Memories.Where(m => Extras.Keys(m).Overlaps(k)), 4); var o = new List<string>();
        if (told.Count > 0) o.Add("The user told you before:\n" + string.Join("\n", told.Select(x => "- " + x)));
        if (old.Count > 0) o.Add("From an older chat:\n" + Talk(old, 200));
        string s = string.Join("\n\n", o); return s.Length > 1500 ? s.Substring(s.Length - 1500) : s;
    }
    static readonly HashSet<string> Filler = new HashSet<string>("did ask asked asking talk talked talking say said chat chats chatted discuss discussed conversation conversations last time remember question questions our we past old previous today yesterday earlier before show week first thing things know ago day days on history were was just sunday monday tuesday wednesday thursday friday saturday me my you your i that have been this tell told any anything something again".Split(' '));
    static bool AboutChats(string q) { return Regex.IsMatch(q, @"\b(?:did|have|were|was) (?:i|we)\b.*\b(?:talk|ask|chat|discuss|say|said)|\b(?:old|past|previous|last) (?:chats?|conversations?|question)\b", O); }
    static string Named(DateTime d) { int n = (Now().Date - d.Date).Days; return n == 0 ? "Earlier today" : n == 1 ? "Yesterday" : n < 7 ? "On " + d.DayOfWeek : "On " + d.ToString("d MMMM", CultureInfo.InvariantCulture); }

    /// Answers "what did we talk about yesterday?" and "what did I ask you about volcanoes?". Null means you asked something else.
    public static string Reply(string t) {
        string s = Rules.Tidy(t).ToLower().Replace("\u2019", "'"); Func<string, bool> has = p => Regex.IsMatch(s, p); const string verb = "(?:talk(?:ed|ing)?|ask(?:ed|ing)?|chat(?:ted|ting)?|discuss(?:ed|ing)?|speak(?:ing)?|say|said)";
        if (has(@"^(?:please )?(?:forget|delete|erase|wipe) (?:all )?(?:of )?(?:our|my|the|your) (?:old |past |previous )?(?:chats?|conversations?|chat history|history)(?: history)?$")) { int n = Turns.Count; Wipe(); return n == 0 ? "There were no old chats to delete." : "Done. I've deleted all our old chats."; }
        if (!(has(@"\b(?:what|which|when)\b.*\b(?:did|have|were|was) (?:i|we)\b.*\b" + verb + @"\b(?!.* (?:he|she|they|him|her|them)\b)") || has(@"\b(?:do you remember|remember when) (?:when |what )?(?:we|i) " + verb + @"\b") || has(@"\bwhat did you (?:say|tell me)\b.*\babout\b") || has(@"^(?:show|see|open|what(?:'s| is| was| were)) (?:me )?(?:my|our) (?:last|old|past|previous|chat) (?:chats?|conversations?|questions?|history)\b"))) return null;
        if (!On && Turns.Count == 0) return "I don't keep our chats. You can turn that on under Talking.";
        var now = Now(); IEnumerable<Turn> pool = Turns; string when = "";
        if (has(@"\byesterday\b")) { pool = pool.Where(x => x.At.Date == now.Date.AddDays(-1)); when = "yesterday"; }
        else if (has(@"\btoday\b")) { pool = pool.Where(x => x.At.Date == now.Date); when = "today"; }
        else if (has(@"\blast week\b")) { pool = pool.Where(x => (now - x.At).TotalDays < 14 && (now - x.At).TotalDays > 1); when = "last week"; }
        else foreach (DayOfWeek d in Enum.GetValues(typeof(DayOfWeek))) if (has(@"\b" + d.ToString().ToLower() + @"\b")) { int b = ((int)now.DayOfWeek - (int)d + 7) % 7; var on = now.Date.AddDays(-(b == 0 ? 7 : b)); pool = pool.Where(x => x.At.Date == on); when = "on " + d; break; }
        var topic = Extras.Keys(s); topic.ExceptWith(Filler); topic.ExceptWith(Filler.SelectMany(f => Extras.Keys(f)).ToList()); var p0 = pool.Where(x => !AboutChats(x.Q)).ToList();
        if (topic.Count > 0) {
            p0 = p0.Where(x => Extras.Keys(x.Q + " " + x.A).Overlaps(topic)).ToList(); if (p0.Count == 0) return "I can't find a chat about that" + (when == "" ? "" : " " + when) + ".";
            var l = p0.Last(); return Named(l.At) + " you asked: \u201C" + l.Q + "\u201D." + (l.A == "" ? "" : "\nI said: " + l.A) + (p0.Count > 1 ? "\nWe've talked about it " + p0.Count + " times." : "");
        }
        if (p0.Count == 0) return when == "" ? "This is our first chat, so there's nothing to look back on yet." : "We didn't talk " + when + ".";
        if (has(@"\blast (?:question|thing)\b|\bjust (?:ask|say)\b")) { var l = p0.Last(); return "You asked: \u201C" + l.Q + "\u201D." + (l.A == "" ? "" : "\nI said: " + l.A); }
        var all = Enumerable.Reverse(p0).GroupBy(x => x.Q.ToLower()).Select(g => g.First().Q).ToList(); when = when == "" ? "Lately" : char.ToUpper(when[0]) + when.Substring(1);
        return when + " you asked me:\n" + string.Join("\n", all.Take(6).Reverse().Select(x => "\u2022 " + x)) + (all.Count > 6 ? "\nand " + (all.Count - 6) + " more." : "");
    }

    /// SARATHI.exe --chat file AI-folder: the same conversation test as on the Mac. Nothing is opened or changed.
    public static int Test(string path) {
        int ok = 0, n = 0; string a = "";
        foreach (var l in File.ReadAllLines(path).Where(x => !x.StartsWith("#"))) {
            if (l == "") { Turns = new List<Turn>(); continue; }
            if (l[0] == '>') { n++; bool good = l.Substring(1).Split('|').Any(w => a.ToLower().Contains(w.Trim().ToLower())); if (good) ok++; Console.WriteLine(good ? "  ok" : "  MISS, wanted" + l.Substring(1)); continue; }
            string r = Reply(l); if (r != null) { a = r; Console.WriteLine("you: " + l + "\n  " + r.Replace("\n", " / ")); continue; }
            string q = Whole(l) ?? l; List<Note> links; try { a = Main.Think(q, Web.Wants(q) && !Leans(q), s => { }, out links); if (links != null) Console.WriteLine("  (web)"); } catch (Exception e) { a = "(" + e.Message + ")"; }
            Console.WriteLine("you: " + l + (q == l ? "" : "  [" + q + "]") + "\n  " + a.Replace("\n", " / ")); Add(l, a);
        }
        Console.WriteLine(ok + "/" + n + " right, AI memory " + Math.Round(Ai.ServerMb) + " MB"); Ai.Stop(); return ok == n ? 0 : 1;
    }
}
}
