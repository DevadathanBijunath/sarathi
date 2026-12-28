using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Threading;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace Sarathi {
public class Note { public string Title, Url, Text = ""; }
public class Found { public List<Note> Notes = new List<Note>(); public string Ready, Warning; }

/// Looks things up online: Wikipedia for facts and the day's news, or the whole web through Brave
/// Search if you add your own key. Whatever comes back is only ever read out, never acted on.
/// The Mac version of this is app/Web.swift.
public static class Web {
    const RegexOptions O = RegexOptions.IgnoreCase;
    static readonly HashSet<string> Plain = new HashSet<string>("a an the of in on at to for from by with and or is are was were be been do does did has have had can will what whats who whos when where which why how tell me about explain define mean meaning s it there i you work become happen many much".Split(' '));
    static readonly HashSet<string> NewsWords = new HashSet<string>("news headline happening going latest today yesterday recent current top breaking world give show read around there week please new now right update any".Split(' '));

    // --- what to look up
    public static List<string> Words(string t) { return Regex.Matches(t.ToLower(), @"[\p{L}\p{N}]+").Cast<Match>().Select(m => m.Value).Where(w => !Plain.Contains(w)).Select(w => w.Length > 4 && w.EndsWith("s") && !w.EndsWith("ss") ? w.Substring(0, w.Length - 1) : w).ToList(); }
    static string Stem(string w) { return w.Length > 5 ? w.Substring(0, 5) : w; }
    /// The topic of a news question (empty means all of it), or null if it isn't one.
    public static List<string> NewsTopic(string t) {
        string s = t.ToLower().Replace("\u2019", "'").Trim();
        if (!Regex.IsMatch(s, @"\b(?:news|headlines)\b|^what(?:'s| is|s) (?:happening|going on) (?:in|around) ") || Regex.IsMatch(s, @"^(?:open|play|watch|search|google|look|find|go to|add|put|remind|email|mail|text|message|tell (?!me)|write|note|close|show me videos|start|focus)\b|\b(?:my|our|good|bad|great|channel|app|website|paper)\b")) return null;
        return Words(s).Where(w => !NewsWords.Contains(w)).ToList();
    }
    /// General knowledge can go online. Anything about you, or about "him" or "that", stays here.
    public static bool Wants(string t) {
        if (NewsTopic(t) != null) return true;
        string s = Regex.Replace(t.ToLower().Replace("\u2019", "'").Trim(), @"^(?:please |can you |could you )?(?:tell me|explain)(?: about| to me)? ", "what ");
        return Regex.IsMatch(s, @"^(?:what|who|when|where|which|why|how|is|are|was|were|did|does|do|has|have|define)\b") && !Regex.IsMatch(s, @"\b(?:i|im|my|mine|me|we|us|our|you|your|yours|yourself|he|she|his|her|him|they|them|their|it|this|that|these|those|joke|poem|story)\b") && Words(s).Count > 0;
    }

    // --- getting it
    class Refused : Exception { public int Code; }
    public static Dictionary<string, object> Json(string address, Dictionary<string, string> q, string key) {
        ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
        var r = (HttpWebRequest)WebRequest.Create(address + "?" + string.Join("&", q.Select(p => p.Key + "=" + Uri.EscapeDataString(p.Value)))); r.UserAgent = "SarathiAssistant/1.3 (https://github.com/DevadathanBijunath/sarathi)"; r.Timeout = r.ReadWriteTimeout = 10000; r.AutomaticDecompression = DecompressionMethods.GZip;
        r.AllowAutoRedirect = false;   // so the search key can't travel to another site
        if (key != null) r.Headers["X-Subscription-Token"] = key;
        try { using (var a = (HttpWebResponse)r.GetResponse()) { if (a.StatusCode != HttpStatusCode.OK) throw new Refused { Code = (int)a.StatusCode }; using (var s = new StreamReader(a.GetResponseStream(), Encoding.UTF8)) return new JavaScriptSerializer { MaxJsonLength = 20000000 }.Deserialize<Dictionary<string, object>>(s.ReadToEnd()); } }
        catch (WebException e) { var a = e.Response as HttpWebResponse; if (a == null) throw; using (a) throw new Refused { Code = (int)a.StatusCode }; }
    }
    static Dictionary<string, object> Wiki(params string[] kv) { var q = new Dictionary<string, string> { { "format", "json" }, { "formatversion", "2" }, { "action", "query" } }; for (int i = 0; i < kv.Length; i += 2) q[kv[i]] = kv[i + 1]; return Json("https://en.wikipedia.org/w/api.php", q, null); }
    static Dictionary<string, object> In(Dictionary<string, object> d, string k) { object v; return d != null && d.TryGetValue(k, out v) ? v as Dictionary<string, object> : null; }
    static List<Dictionary<string, object>> Rows(Dictionary<string, object> d, string k) { object v; var a = d != null && d.TryGetValue(k, out v) ? v as ArrayList : null; return a == null ? new List<Dictionary<string, object>>() : a.OfType<Dictionary<string, object>>().ToList(); }
    static string Str(Dictionary<string, object> d, string k) { object v; return d != null && d.TryGetValue(k, out v) ? v as string : null; }
    static string Cut(string s, int n) { return s.Length > n ? s.Substring(0, n) : s; }

    public static Found Look(string q, int room) {
        var o = new Found(); var topic = NewsTopic(q);
        if (topic != null) {
            var n = Headlines(topic); if (n.Count > 0) { o.Notes = n.Take(5).ToList(); o.Ready = string.Join("\n", o.Notes.Select(x => "\u2022 " + x.Text)); return o; }
            if (!HasKey) { o.Ready = "I didn't find that in the last few days of Wikipedia's news. Try: search " + string.Join(" ", topic) + " news"; return o; }
        }
        var n0 = Fact(q) ?? Opening(q); if (n0 != null) { o.Notes = new List<Note> { n0 }; o.Ready = n0.Text; return o; }
        if (HasKey) {
            try { o.Notes = Brave(q, room); if (o.Notes.Count > 0) return o; }
            catch (Refused e) { o.Warning = e.Code == 429 ? "Brave Search's limit is used up, so I only checked Wikipedia." : "Brave Search didn't accept the key, so I only checked Wikipedia."; }
            catch (Exception) { o.Warning = "I couldn't reach Brave Search, so I only checked Wikipedia."; }
        }
        o.Notes = Encyclopedia(q, room); return o;
    }

    /// Title, address and text of each page.
    static List<string[]> Pages(params string[] kv) {
        return Rows(In(Wiki(kv.Concat(new[] { "prop", "extracts|info", "inprop", "url", "explaintext", "1", "redirects", "1" }).ToArray()), "query"), "pages").OrderBy(p => { object n; return p.TryGetValue("index", out n) ? Convert.ToInt32(n) : 0; }).Select(p => new[] { Str(p, "title"), Str(p, "fullurl"), Str(p, "extract") }).Where(p => p.All(x => x != null)).ToList();
    }
    class Part { public int Page; public string Text; public HashSet<string> Words; public double Score; }
    /// Questions with one exact answer, which Wikidata keeps as a fact. No AI, so nothing is made up. | what to look up | what the office must be called | the answer
    static readonly string[][] Facts = {
        new[] { @"who (?:wrote|is the author of|was the author of) (.+?)", "P50 P86", "", "T was written by V." },
        new[] { @"who painted (.+?)", "P170", "", "T was painted by V." },
        new[] { @"who (?:sculpted|drew|made) (.+?)", "P170", "", "T was made by V." },
        new[] { @"who directed (.+?)", "P57", "", "T was directed by V." },
        new[] { @"who composed (.+?)", "P86", "", "T was composed by V." },
        new[] { @"who (?:invented|discovered) (.+?)", "P61", "", "T: V." },
        new[] { @"who (?:founded|started|created) (.+?)", "P112 P170", "", "T was founded by V." },
        new[] { @"what(?:'s|s| is) the capital(?: city)? of (.+?)", "P36", "", "The capital of T is V." },
        new[] { @"what(?:'s|s| is) the (?:currency|money) (?:of|in|used in) (.+?)", "P38", "", "The currency of T is the V." },
        new[] { @"(?:what(?:'s|s| is) the population of|how many people (?:live|are) in) (.+?)", "P1082", "", "T has about V peopleY." },
        new[] { @"who(?:'s|s| is) the (?:current )?president of (.+?)", "P35", "P1906 president", "The president of T is V." },
        new[] { @"who(?:'s|s| is) the (?:current )?(?:prime minister|pm) of (.+?)", "P6", "P1313 prime minister", "The prime minister of T is V." },
        new[] { @"how (?:tall|high) is (.+?)", "P2048 P2044", "", "T is V tall." },
        new[] { @"how long is (.+?)", "P2043", "", "T is V long." },
        new[] { @"how old is (.+?)", "P569", "", "AGE" },
        new[] { @"when(?: was|'s|s| is) (.+?) (?:born|birthday)", "P569", "", "T was born on V." },
        new[] { @"where was (.+?) born", "P19", "", "T was born in V." },
        new[] { @"when did (.+?) die", "P570", "", "T died on V." },
        new[] { @"who(?:'s|s| is) the (?:current )?(?:ceo|chief executive|boss) (?:of|at) (.+?)", "P169", "", "The CEO of T is V." },
        new[] { @"when did (.+?) end", "P582", "", "T ended on V." },
        new[] { @"when did (.+?) (?:start|begin)", "P580", "", "T began on V." },
    };
    public static int Ask(string q, out string about) {
        about = null; q = q.Replace('\u2019', '\'');
        for (int i = 0; i < Facts.Length; i++) { var m = Regex.Match(q, "^(?:please |can you |could you )?(?:tell me )?" + Facts[i][0] + "[?.! ]*$", O); if (!m.Success) continue; about = Regex.Replace(m.Groups[1].Value, "^(?:the|a|an) ", "", O); return Regex.IsMatch(about, @"\b(?:it|this|that|he|she|they|him|her|you|i|my|your)\b", O) || about.Length > 60 ? -1 : i; }
        return -1;
    }
    static Note Fact(string q) {
        string s; int i = Ask(q, out s); if (i < 0) return null; return (Facts[i][1] == "P169" ? Fact(q, i, s + " (company)") : null) ?? Fact(q, i, s);   // the company, not the fruit
    }
    static Note Fact(string q, int i, string s) {
        var f = Facts[i]; const string data = "https://www.wikidata.org/w/api.php";
        try {
            var p = Rows(In(Wiki("prop", "info|pageprops", "inprop", "url", "redirects", "1", "titles", s), "query"), "pages").FirstOrDefault(); if (p == null) return null;
            var pp = In(p, "pageprops"); if (pp == null || pp.ContainsKey("disambiguation")) return null; string id = Str(pp, "wikibase_item"), title = Str(p, "title"), url = Str(p, "fullurl"); if (id == null || title == null || url == null) return null;
            // Only the facts that are needed, side by side: everything known about a country is millions of letters.
            var c = new Dictionary<string, object>(); bool bad = false; var jobs = f[1].Split(' ').Concat(f[2] == "" ? new string[0] : new[] { f[2].Split(' ')[0] }).Concat(f[3] == "AGE" ? new[] { "P570" } : new string[0]).Select(k => { var t = new Thread(() => { try { object v; var got = In(Json(data, new Dictionary<string, string> { { "action", "wbgetclaims" }, { "entity", id }, { "property", k }, { "format", "json" } }, null), "claims"); if (got != null && got.TryGetValue(k, out v)) lock (c) c[k] = v; } catch (Exception) { bad = true; } }); t.Start(); return t; }).ToList(); foreach (var t in jobs) t.Join(); if (bad) return null;
            // The preferred facts, or else all that still hold.
            string asOf = ""; Func<Dictionary<string, object>, string> year = x => { var p5 = Rows(In(x, "qualifiers"), "P585").FirstOrDefault(); return Str(In(In(p5, "datavalue"), "value"), "time") ?? ""; };
            Func<string, List<object>> get = k => { var l = Rows(c, k).Where(x => Str(x, "rank") != "deprecated" && (!x.ContainsKey("qualifiers") || !In(x, "qualifiers").ContainsKey("P582"))).ToList(); var best = l.Where(x => Str(x, "rank") == "preferred").ToList(); if (k == "P1082" && l.Count > 0) { var fresh = l.OrderByDescending(x => year(x), StringComparer.Ordinal).First(); if (year(fresh) != "") { best = new List<Dictionary<string, object>> { fresh }; asOf = year(fresh).Substring(1, 4); } } return (best.Count == 0 ? l : best).Select(x => { var d = In(In(x, "mainsnak"), "datavalue"); object v; return d != null && d.TryGetValue("value", out v) ? v : null; }).Where(x => x != null).ToList(); };
            var val = f[1].Split(' ').Select(get).FirstOrDefault(x => x.Count > 0); if (val == null) return null;
            string name = (Regex.IsMatch(q, "\\bthe " + Regex.Escape(s), O) && !title.ToLower().StartsWith("the ") ? "the " : "") + Regex.Replace(title, @" \(.*\)$", ""), say; Func<string, string> up = x => x.StartsWith("the ") ? "T" + x.Substring(1) : x; var a = val[0] as Dictionary<string, object>; var z = val[val.Count - 1] as Dictionary<string, object>; if (a == null) return null;
            if (a.ContainsKey("time")) {
                DateTime? d; string t = Day(Str(a, "time"), Convert.ToInt32(a["precision"]), out d); if (t == null) return null;
                if (f[3] == "AGE") { if (d == null) return null; if (get("P570").Count > 0) { var g0 = get("P570")[0] as Dictionary<string, object>; DateTime? d2; string t2 = Day(Str(g0, "time"), Convert.ToInt32(g0["precision"]), out d2); if (d2 == null) return null; int n2 = d2.Value.Year - d.Value.Year; if (d.Value.AddYears(n2) > d2.Value) n2--; return new Note { Title = title, Url = url, Text = name + " died on " + t2 + ", aged " + n2 + "." }; } int n = DateTime.Now.Year - d.Value.Year; if (d.Value.AddYears(n) > DateTime.Now) n--; return new Note { Title = title, Url = url, Text = name + " is " + n + ", born on " + t + "." }; }
                say = f[3].Replace(" V.", " " + t + "."); if (d == null) say = say.Replace(" on " + t, " in " + t);
            } else if (z != null && z.ContainsKey("amount")) {
                double n; if (!double.TryParse(Str(z, "amount"), NumberStyles.Any, CultureInfo.InvariantCulture, out n)) return null; bool folk = f[1] == "P1082"; string u;
                if (!new Dictionary<string, string> { { "Q11573", "metres" }, { "Q174728", "centimetres" }, { "Q3710", "feet" }, { "Q828224", "kilometres" }, { "Q253276", "miles" }, { "1", "" } }.TryGetValue((Str(z, "unit") ?? "").Split('/').Last(), out u) || u == "" && !folk) return null;
                Func<double, string, string> w = (x, k) => x.ToString(k, CultureInfo.InvariantCulture); say = f[3].Replace("V", (folk && n >= 1e9 ? w(n / 1e9, "0.00") + " billion" : folk && n >= 1e6 ? w(n / 1e6, "0.0") + " million" : w(n, "#,0.##")) + (u == "" ? "" : " " + u)).Replace("Y.", asOf == "" ? "." : ", counted in " + asOf + ".");
            } else {
                var ids = val.Take(3).Select(x => Str(x as Dictionary<string, object>, "id")).ToList(); if (ids.Any(x => x == null)) return null; string post = null, want = "";
                if (f[2] != "") { int cut = f[2].IndexOf(' '); want = f[2].Substring(cut + 1); var o = get(f[2].Substring(0, cut)).FirstOrDefault() as Dictionary<string, object>; if (o == null) return null; post = Str(o, "id"); }
                var all = In(Json(data, new Dictionary<string, string> { { "action", "wbgetentities" }, { "ids", string.Join("|", post == null ? ids : ids.Concat(new[] { post })) }, { "props", "labels" }, { "languages", "en|mul" }, { "format", "json" } }, null), "entities");
                Func<string, string> label = x => { var l = In(In(all, x), "labels"); if (l == null) return null; var e = l.ContainsKey("en") ? In(l, "en") : l.ContainsKey("mul") ? In(l, "mul") : null; return e == null ? null : Str(e, "value"); };
                if (post != null && !(label(post) ?? "").ToLower().Contains(want)) return want == "president" && label(post) != null && label(ids[0]) != null ? new Note { Title = title, Url = url, Text = up(name + " doesn't have a president. Its head of state is " + label(ids[0]) + ".") } : null; var g = ids.Select(label).ToList(); if (g.Any(x => x == null)) return null;
                say = f[3].Replace("V", g.Count < 2 ? g[0] : string.Join(", ", g.Take(g.Count - 1)) + " and " + g.Last()); if (f[1] == "P61") say = name + " is credited to " + say.Substring(3);
            }
            return new Note { Title = title, Url = url, Text = up(say.StartsWith("T ") ? name + say.Substring(1) : new Regex(@"\bT\b").Replace(say, name.Replace("$", "$$"), 1)).Replace("..", ".") };
        } catch (Exception) { return null; }
    }
    /// "+1945-09-02T00:00:00Z" as words. The date is only there when the day is known.
    static string Day(string t, int p, out DateTime? d) {
        d = null; var m = Regex.Match(t ?? "", @"^\+0*(\d{1,4})-(\d\d)-(\d\d)"); if (p < 9 || !m.Success) return null; if (p < 11) return m.Groups[1].Value;
        DateTime x; if (!DateTime.TryParseExact(m.Groups[1].Value.PadLeft(4, '0') + "-" + m.Groups[2].Value + "-" + m.Groups[3].Value, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out x)) return null; d = x; return x.ToString("d MMMM yyyy", CultureInfo.InvariantCulture);
    }
    /// "What is a black hole", "who was Marie Curie", "tell me about volcanoes": the thing itself, or null when it's any other kind of question.
    public static string Subject(string q) {
        var m = Regex.Match(q.Replace('\u2019', '\''), @"^(?:please |can you |could you )?(?:(?:what|who)(?:'s|s| is| are| was| were)|(?:tell me|what do you know) about|explain|define) (?:an? |the )?(.+?)[?.! ]*$", O); if (!m.Success) return null;
        string x = m.Groups[1].Value; if (Regex.IsMatch(x, @"\b(?:of|in|on|at|for|to|by|from|with|and|or|than|between|what|why|how|when|where|who|which|if|is|are|do|does|current|currently|latest|best|new|next|now|today|wrong|up|happening|going|difference|most|first|last|biggest|largest|president|minister|price|capital|population|weather|time)\b", O)) return null;
        int n = Words(x).Count; return n >= 1 && n <= 4 ? x : null;
    }
    /// The first lines of the page about that thing. This is the quickest answer there is, and it needs no AI.
    static Note Opening(string q) {
        string s = Subject(q); if (s == null) return null;
        try {
            var p = Rows(In(Wiki("prop", "extracts|info|pageprops", "ppprop", "disambiguation", "inprop", "url", "explaintext", "1", "exintro", "1", "redirects", "1", "titles", s), "query"), "pages").FirstOrDefault(); if (p == null || p.ContainsKey("pageprops")) return null;
            string t = Str(p, "title"), u = Str(p, "fullurl"), x = Str(p, "extract"); if (t == null || u == null || x == null) return null;
            var k = new HashSet<string>(Words(s).Select(Stem)); var w = new HashSet<string>(Words(Regex.Replace(t, @" \(.*\)$", "")).Select(Stem)); if (!(k.IsSubsetOf(w) || w.Count > 0 && w.IsSubsetOf(k))) return null;
            for (int i = 0; i < 3; i++) x = Regex.Replace(x, @"\s*\([^()]*\)", ""); var l = Voice.Pieces(x.Split('\n')[0], false); if (l.Count == 0 || l[0].Length <= 30) return null;
            return new Note { Title = t, Url = u, Text = l.Count > 1 && l[0].Length + l[1].Length < 330 ? l[0] + " " + l[1] : l[0] };
        } catch (Exception) { return null; }
    }
    /// The best Wikipedia pages for a question, cut down to the parts that talk about it.
    static List<Note> Encyclopedia(string q, int room) {
        var key = Words(q); if (key.Count == 0) return new List<Note>();
        // Four requests in all: the openings of the best pages, found two ways, then all of the top two.
        Func<string, List<string[]>> search = s => Pages("generator", "search", "gsrsearch", Cut(s, 290), "gsrlimit", "3", "exintro", "1", "exlimit", "max");
        // The whole question and just its main words find different pages, so take the best of both.
        List<string[]> b = null; var two = new Thread(() => { try { b = search(string.Join(" ", key)); } catch (Exception) { } }); two.Start(); var a = search(q); two.Join(); if (b == null) b = new List<string[]>(); var hits = new List<string[]>(); for (int i = 0; i < 3; i++) foreach (var l in new[] { a, b }) if (i < l.Count && !hits.Any(h => h[0] == l[i][0])) hits.Add(l[i]);
        string first = hits.Count > 0 ? hits[0][0] : null;   // Wikipedia's own top pick for the whole question
        // Read all of the first page, and of the one whose name fits the question best: "2026 World Cup", not "2026 World Cup Group A".
        Func<string, double> fit = t => { var w = Words(t).Distinct().ToList(); int n = w.Count(key.Contains); return n - 0.6 * (w.Count - n); };
        if (hits.Count > 1) { var best = hits.OrderByDescending(h => fit(h[0])).First(); if (fit(best[0]) > fit(hits[0][0])) { hits.Remove(best); hits.Insert(fit(best[0]) >= 1 ? 0 : 1, best); } }
        // "the capital of France", "who wrote Romeo and Juliet": unless a page is about just that, the named thing's own page knows best.
        var place = Regex.Match(q, @"\b(?:of|wrote|painted|invented|discovered|composed|directed|made|created|founded|built|designed) (?:the )?(\p{Lu}[\p{L}'\u2019-]*(?: (?:(?:and|of|the|in|a|for|to) )*\p{Lu}[\p{L}'\u2019-]*)*)[?.! ]*$");
        if (place.Success && (hits.Count == 0 || fit(hits[0][0]) < 2 && hits[0][0] != place.Groups[1].Value)) try { var p = Pages("titles", place.Groups[1].Value, "exintro", "1"); if (p.Count > 0) { hits.RemoveAll(h => h[0] == p[0][0]); hits.Insert(0, p[0]); } } catch (Exception) { }
        var whole = Enumerable.Range(0, Math.Min(2, hits.Count)).Select(i => { string[] got = hits[i]; var t = new Thread(() => { try { var full = Pages("titles", got[0]); if (full.Count > 0) got = full[0]; } catch (Exception) { } }); t.Start(); return (Action)(() => { t.Join(); hits[i] = got; }); }).ToList(); foreach (var w in whole) w();
        var parts = new List<Part>(); var notes = new List<Note>(); int rank = 0;
        foreach (var h in hits.Take(4)) {
            notes.Add(new Note { Title = h[0], Url = h[1] }); double low = rank++ * 0.4 - Words(h[0]).Select(Stem).Distinct().Count(x => key.Select(Stem).Contains(x)) * 0.4; int k = 0;
            foreach (var p in Passages(h[2])) { var w = new HashSet<string>(Words(p).Select(Stem)); parts.Add(new Part { Page = notes.Count - 1, Text = p, Words = w, Score = (k == 0 ? 1.5 : k < 6 ? 0.5 : 0) - low }); k++; }
        }
        // A word that few passages use says more about the question than one they all use.
        bool now = Regex.IsMatch(q, @"^who(?:'s| is|s)\b|\b(?:current|now)\b", O);
        foreach (var w in key.Select(Stem).Distinct()) { double v = Math.Log(1 + parts.Count / (1.0 + parts.Count(p => p.Words.Contains(w)))); foreach (var p in parts) if (p.Words.Contains(w)) p.Score += v; }
        if (now) foreach (var p in parts) if (Regex.IsMatch(p.Text, @"\b(?:incumbent|current(?:ly)?|as of|since) ")) p.Score += 1.5;
        parts = parts.OrderByDescending(p => p.Score).ToList(); int at = parts.FindIndex(p => notes[p.Page].Title == first); if (at > 1) { var b1 = parts[at]; parts.RemoveAt(at); b1.Score = parts[0].Score; parts.Insert(1, b1); } int left = room; var order = new List<Note>();
        foreach (var p in parts) { if (left <= 80 || p.Score <= parts[0].Score * 0.5) break; var n = notes[p.Page]; string s = Cut(p.Text, left); n.Text += (n.Text == "" ? "" : "\n") + s; left -= s.Length; if (!order.Contains(n)) order.Add(n); }
        return order;
    }
    /// Pieces of up to 450 letters that end with a sentence, without the pronunciations small AIs trip over.
    static List<string> Passages(string text) {
        var o = new List<string>();
        foreach (var l in text.Split('\n')) {
            if (l.Length <= 60) continue; string piece = "";
            foreach (var s in Regex.Replace(l, @"\s?\([^()]*[^\x00-\x7F\u2013\u2014\u2018\u2019\u201C\u201D\u00B0\u00B2\u00B3][^()]*\)", "").Split(new[] { ". " }, StringSplitOptions.None)) { if (piece != "" && piece.Length + s.Length > 450) { o.Add(piece); piece = ""; } piece += (piece == "" ? "" : ". ") + Cut(s, 450); }
            if (piece.Length > 30) o.Add(piece); if (o.Count > 400) break;
        }
        return o;
    }

    /// Wikipedia's list of the day's news. Each story links to the newspaper it came from.
    public static List<Note> Headlines(List<string> topic) {
        var o = new List<Note>(); Exception failed = null;
        for (int d = 0; d < (topic.Count == 0 ? 2 : 4) && o.Count < 5; d++)
            try { o.AddRange(Stories(Str(In(Wiki("action", "parse", "prop", "wikitext", "page", "Portal:Current_events/" + DateTime.UtcNow.AddDays(-d).ToString("yyyy_MMMM_d", CultureInfo.InvariantCulture)), "parse"), "wikitext") ?? "", topic)); } catch (Exception e) { failed = e; }
        if (o.Count == 0 && failed != null) throw failed; return o;
    }
    public static List<Note> Stories(string wikitext, List<string> topic) {
        var by = new List<List<Note>> { new List<Note>() }; var trail = new string[9];
        foreach (var raw in wikitext.Split('\n')) {
            string l = raw.TrimEnd('\r'); if (l.StartsWith("'''") || l.StartsWith(";")) { by.Add(new List<Note>()); continue; }
            int deep = l.Length - l.TrimStart('*').Length; if (deep == 0 || deep > 8) continue; string text = Clean(l); trail[deep] = text; for (int k = deep + 1; k < 9; k++) trail[k] = "";
            var m = Regex.Match(l, @"\[(https?://[^\s\]]+)\s+\(?([^\]]+?)\)?\]"); if (!m.Success) continue; var near = Words(string.Join(" ", trail.Skip(1).Take(deep)));
            if (topic.All(k => near.Any(w => w == k || k.Length > 3 && w.StartsWith(k)))) by[by.Count - 1].Add(new Note { Title = Clean(m.Groups[2].Value), Url = m.Groups[1].Value, Text = text });
        }
        var o = new List<Note>(); for (int i = 0; i < by.Max(g => g.Count); i++) foreach (var g in by) if (i < g.Count) o.Add(g[i]); return o;   // a mix of subjects, not five of one
    }
    static string Clean(string l) {
        l = Regex.Replace(l, @"<ref.*?</ref>|<[^>]+>|\{\{.*?\}\}", ""); l = Regex.Replace(l, @"\s*\[https?:[^\]]*\]", ""); l = Regex.Replace(l, @"\[\[(?:[^\]|]*\|)?([^\]]*)\]\]", "$1"); return Regex.Replace(l, @"'{2,}|^[*:\s]+", "").Trim();
    }

    // --- the whole web, with your own key
    public static string BraveUrl = "https://api.search.brave.com/res/v1/llm/context", TestKey;
    static List<Note> Brave(string q, int room) {
        var p = new Dictionary<string, string> { { "q", Cut(string.Join(" ", q.Split(' ').Take(70)), 590) }, { "maximum_number_of_tokens", "2048" } }; if (NewsTopic(q) != null) p["freshness"] = "pw"; int left = room; var o = new List<Note>();
        foreach (var r in Rows(In(Json(BraveUrl, p, TestKey ?? Key), "grounding"), "generic").Take(4)) {
            string u = Str(r, "url"); object sn; if (left <= 80 || u == null || !u.StartsWith("http")) continue; string s = r.TryGetValue("snippets", out sn) && sn is ArrayList ? Cut(string.Join("\n", ((ArrayList)sn).OfType<string>()), Math.Min(left, room / 2)) : ""; if (s == "") continue;
            o.Add(new Note { Title = Str(r, "title") ?? u, Url = u, Text = s }); left -= s.Length;
        }
        return o;
    }
    /// The key is locked by Windows to this account, so the file is useless to anyone else.
    public static string KeyFile = Path.Combine(Life.Folder, "search-key.bin");
    public static bool HasKey { get { return TestKey != null || File.Exists(KeyFile); } }
    public static string Key { get { return Encoding.UTF8.GetString(ProtectedData.Unprotect(File.ReadAllBytes(KeyFile), null, DataProtectionScope.CurrentUser)); } }
    public static void SaveKey(string k) { if (k == "") { File.Delete(KeyFile); return; } Directory.CreateDirectory(Path.GetDirectoryName(KeyFile)); File.WriteAllBytes(KeyFile, ProtectedData.Protect(Encoding.UTF8.GetBytes(k), null, DataProtectionScope.CurrentUser)); }
}
}
