using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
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
    /// The best Wikipedia pages for a question, cut down to the parts that talk about it.
    static List<Note> Encyclopedia(string q, int room) {
        var key = Words(q); if (key.Count == 0) return new List<Note>();
        // Four requests in all: the openings of the best pages, found two ways, then all of the top two.
        Func<string, List<string[]>> search = s => Pages("generator", "search", "gsrsearch", Cut(s, 290), "gsrlimit", "3", "exintro", "1", "exlimit", "max");
        // The whole question and just its main words find different pages, so take the best of both.
        var a = search(q); var b = search(string.Join(" ", key)); var hits = new List<string[]>(); for (int i = 0; i < 3; i++) foreach (var l in new[] { a, b }) if (i < l.Count && !hits.Any(h => h[0] == l[i][0])) hits.Add(l[i]);
        string first = hits.Count > 0 ? hits[0][0] : null;   // Wikipedia's own top pick for the whole question
        // Read all of the first page, and of the one whose name fits the question best: "2026 World Cup", not "2026 World Cup Group A".
        Func<string, double> fit = t => { var w = Words(t).Distinct().ToList(); int n = w.Count(key.Contains); return n - 0.6 * (w.Count - n); };
        if (hits.Count > 1) { var best = hits.OrderByDescending(h => fit(h[0])).First(); if (fit(best[0]) > fit(hits[0][0])) { hits.Remove(best); hits.Insert(fit(best[0]) >= 1 ? 0 : 1, best); } }
        // "the capital of France", "who wrote Romeo and Juliet": unless a page is about just that, the named thing's own page knows best.
        var place = Regex.Match(q, @"\b(?:of|wrote|painted|invented|discovered|composed|directed|made|created|founded|built|designed) (?:the )?(\p{Lu}[\p{L}'\u2019-]*(?: (?:(?:and|of|the|in|a|for|to) )*\p{Lu}[\p{L}'\u2019-]*)*)[?.! ]*$");
        if (place.Success && (hits.Count == 0 || fit(hits[0][0]) < 2 && hits[0][0] != place.Groups[1].Value)) try { var p = Pages("titles", place.Groups[1].Value, "exintro", "1"); if (p.Count > 0) { hits.RemoveAll(h => h[0] == p[0][0]); hits.Insert(0, p[0]); } } catch (Exception) { }
        for (int i = 0; i < Math.Min(2, hits.Count); i++) try { var full = Pages("titles", hits[i][0]); if (full.Count > 0) hits[i] = full[0]; } catch (Exception) { }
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
