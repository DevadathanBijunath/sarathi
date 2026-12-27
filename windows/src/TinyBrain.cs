using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text.RegularExpressions;

namespace Sarathi {
/// Sarathi's own little brain. Learns which skill a request means from plain example sentences,
/// in a moment, when the app opens. It is ordinary logistic regression over words and word pairs.
public class TinyBrain {
    readonly Dictionary<string, int> words = new Dictionary<string, int>();
    readonly List<string> skills = new List<string>();
    float[][] w;   // one row per skill
    public int Examples;

    static IEnumerable<string> Features(string s) {
        var t = Regex.Matches(s.ToLowerInvariant().Replace("\u2019", "'"), @"[a-z']+|\d+").Cast<Match>().Select(m => char.IsDigit(m.Value[0]) ? "#" : m.Value).ToList();
        yield return "*";
        string last = "^";
        foreach (var x in t) { yield return x; if (x.Length > 5) yield return x.Substring(0, 5) + "~"; yield return last + " " + x; last = x; }
        yield return last + " $";
    }

    public static string Resource(string name) {
        using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream(name)) { if (s == null) return ""; using (var r = new StreamReader(s)) return r.ReadToEnd(); }
    }

    public static TinyBrain Learn(params string[] files) {
        var b = new TinyBrain(); var data = new Dictionary<string, string>();
        foreach (var f in files) foreach (var line in f.Split('\n')) {
            int c = line.IndexOf(':'); if (c < 1 || line[0] == '#') continue;
            foreach (var e in line.Substring(c + 1).Split('|')) if (e.Trim() != "") data[e.Trim().ToLowerInvariant()] = line.Substring(0, c).Trim();
        }
        b.Examples = data.Count; b.skills.AddRange(data.Values.Distinct().OrderBy(x => x, StringComparer.Ordinal));
        var rows = data.OrderBy(x => x.Key, StringComparer.Ordinal).Select(kv => new { f = Features(kv.Key).Distinct().Select(x => { int i; if (!b.words.TryGetValue(x, out i)) { i = b.words.Count; b.words[x] = i; } return i; }).ToArray(), y = b.skills.IndexOf(kv.Value) }).ToArray();
        b.w = b.skills.Select(x => new float[b.words.Count]).ToArray();
        var rnd = new Random(7); var order = Enumerable.Range(0, rows.Length).ToArray(); var p = new float[b.skills.Count];
        for (int epoch = 0; epoch < 40; epoch++) {
            for (int i = order.Length - 1; i > 0; i--) { int j = rnd.Next(i + 1), x = order[i]; order[i] = order[j]; order[j] = x; }
            float rate = 0.35f / (1 + epoch * 0.08f);
            foreach (int r in order) {
                b.Score(rows[r].f, p); float n = rate / (float)Math.Sqrt(rows[r].f.Length);
                for (int k = 0; k < p.Length; k++) { float g = ((k == rows[r].y ? 1f : 0f) - p[k]) * n; if (Math.Abs(g) > 1e-5f) foreach (int i in rows[r].f) b.w[k][i] += g; }
            }
        }
        return b;
    }

    void Score(int[] f, float[] p) {
        float max = float.MinValue, sum = 0, z = 1 / (float)Math.Sqrt(f.Length);
        for (int k = 0; k < p.Length; k++) { float s = 0; foreach (int i in f) s += w[k][i]; p[k] = s * z * 2.2f; if (p[k] > max) max = p[k]; }
        for (int k = 0; k < p.Length; k++) { p[k] = (float)Math.Exp(p[k] - max); sum += p[k]; }
        for (int k = 0; k < p.Length; k++) p[k] /= sum;
    }

    public string Guess(string text, out double sure) {
        var f = Features(text).Distinct().Where(words.ContainsKey).Select(x => words[x]).ToArray(); var p = new float[skills.Count];
        if (f.Length == 0) { sure = 0; return "question"; }
        Score(f, p); int best = 0; for (int k = 1; k < p.Length; k++) if (p[k] > p[best]) best = k;
        sure = p[best]; return skills[best];
    }
}
}
