using System; using System.Collections.Generic; using System.IO; using System.Linq; using System.Text.RegularExpressions;
namespace Sarathi {
/// Requests in Portuguese or Hindi. Windows has no translator to borrow, so the offline AI turns them into
/// English on this PC. The Mac version is app/Tongue.swift, and tests/languages.txt checks both.
public static class Tongue {
    const RegexOptions O = RegexOptions.IgnoreCase | RegexOptions.CultureInvariant;
    const string Starts = @"^(?:abr[ea]|abrir|adicion[ea]|coloc[ae]|coloque|lembre|me lembr[ea]|toc[ae]|toque|procur[ae]|procure|pesquis[ae]|pesquise|fech[ae]|feche|aument[ae]|diminu[ai]|qual|quais|quanto|quantos|quantas|que horas|o que|como est[\u00e1a]|como vai|quem|onde|quando|por ?que|bom dia|boa (?:tarde|noite)|tir[ae]|mostr[ae]|mostre|cri[ae]|crie|desligue|desliga|ligue|liga)(?=\s|$|\?)";
    public static string Of(string t) { if (t.Count(c => c >= '\u0900' && c <= '\u097f') > 1) return "Hindi"; return Regex.IsMatch(t, Starts, O) && Rules.Parse(t) == null ? "Portuguese" : null; }
    public static string English(string t, string from) {
        string s = ((string)Ai.Fill("Translate the request into short, plain English. Keep names, numbers and times exactly. Start with the action word.\n\n" + (from == "Hindi"
            ? "\u0926\u0930\u0935\u093e\u091c\u093e \u092c\u0902\u0926 \u0915\u0930\u094b\n{\"english\":\"close the door\"}\n\n\u092e\u0941\u091d\u0947 \u0936\u093e\u092e 5 \u092c\u091c\u0947 \u0926\u0935\u093e \u0932\u0947\u0928\u0947 \u0915\u0940 \u092f\u093e\u0926 \u0926\u093f\u0932\u093e\u0928\u093e\n{\"english\":\"remind me at 5pm to take medicine\"}"
            : "feche a porta\n{\"english\":\"close the door\"}\n\nme lembre de tomar o rem\u00e9dio \u00e0s 17h\n{\"english\":\"remind me at 5pm to take the medicine\"}"), t,
            new { type = "object", additionalProperties = false, required = new[] { "english" }, properties = new { english = new { type = "string", maxLength = 200 } } })["english"]).Trim();
        return s == "" || Of(s) != null ? null : Regex.Replace(s, @"^remember to\b", "remind me to", O).TrimEnd('.');
    }
    /// --tongue file: what each request became, and whether that does the right thing.
    public static int Check(string file) {
        int ok = 0, all = 0; long ms = 0;
        foreach (var l in File.ReadAllLines(file).Where(x => x.Contains("=>"))) {
            var p = l.Split(new[] { "=>" }, StringSplitOptions.None); string q = p[0].Trim(), want = p[1].Trim().ToLower(), from = Of(q); var t = System.Diagnostics.Stopwatch.StartNew(); string e = from == null ? q : English(q, from); ms += t.ElapsedMilliseconds;
            var a = e == null ? null : Rules.Parse(e); string got = a == null ? "nothing" : a.Key.ToLower(); bool good = got.StartsWith(want.Split('|')[0] + "|") && want.Split('|')[1].Split(' ').All(w => got.Contains(w)); all++; if (good) ok++; else Console.WriteLine("MISS " + all + " [" + from + "] \"" + e + "\" want " + want + " got " + got);
        }
        Console.WriteLine(ok + "/" + all + " right, " + ms / Math.Max(1, all) + " ms each"); return 0;
    }
}
}
