using System; using System.Collections.Generic; using System.Drawing; using System.IO; using System.Linq; using System.Runtime.InteropServices; using System.Text; using System.Text.RegularExpressions; using System.Threading;

namespace Sarathi {
/// Clicking by sight: when an app doesn't name its buttons, read the words in a picture of that one
/// window and press where the words are. The picture is only ever in memory and never leaves this PC.
/// The Mac version is app/Sight.swift, and tests/sight checks both.
public static class Sight {
    public class Words { public string Text, Line; public RectangleF Box; }   // Box: in the picture's own dots. Line: everything written there
    public static string Plain(string s) { return string.Join(" ", Regex.Split(s.ToLowerInvariant().Normalize(NormalizationForm.FormD).Replace("\u0301", ""), @"[^\p{L}\p{N}]+").Where(x => x != "")); }

    /// Where the words you asked for are. A whole label beats the same words inside a longer line, and
    /// long lines are left out, because a sentence that mentions "save" is not a Save button.
    public static List<Words> Find(string want, List<List<Words>> lines) {
        var w = Plain(want).Split(' '); var whole = new List<Words>(); var part = new List<Words>(); if (w[0] == "") return whole;
        foreach (var l in lines.SelectMany(Runs).Where(x => x.Count <= 6)) {
            var t = l.Select(x => Plain(x.Text)).ToList();
            for (int i = 0; i + w.Length <= t.Count; i++) if (w.SequenceEqual(t.Skip(i).Take(w.Length))) {
                var hit = l.Skip(i).Take(w.Length).ToList(); (w.Length == t.Count ? whole : part).Add(new Words { Text = string.Join(" ", hit.Select(x => x.Text)), Line = string.Join(" ", l.Select(x => x.Text)), Box = hit.Select(x => x.Box).Aggregate(RectangleF.Union) }); break;
            }
        }
        return whole.Count > 0 ? whole : part;
    }
    /// Windows reads a row of buttons as one line, so split it where the gaps are wide.
    static IEnumerable<List<Words>> Runs(List<Words> l) {
        var o = new List<Words>(); foreach (var x in l) { if (o.Count > 0 && x.Box.Left - o.Last().Box.Right > 1.6f * Math.Max(x.Box.Height, o.Last().Box.Height)) { yield return o; o = new List<Words>(); } o.Add(x); } if (o.Count > 0) yield return o;
    }
    /// True if the picture seems to ask for a password, a PIN or a card.
    public static bool Secret(List<List<Words>> lines) { return lines.Any(l => PilotRules.Has(string.Join(" ", l.Select(x => x.Text)), @"\b(?:password|passcode|pin code|enter (?:your )?pin|card number|cvv|cvc|one[- ]time code|otp)\b") || l.Any(x => Nearly(Plain(x.Text)))); }
    /// Reading a picture gets letters wrong ("Passworc"), and this check must not depend on luck.
    public static bool Nearly(string w) { return w.Length > 5 && w.Length < 12 && w != "passport" && new[] { "password", "passcode" }.Any(x => Off(w, x) <= 2); }
    static int Off(string a, string b) { var r = Enumerable.Range(0, b.Length + 1).ToArray(); for (int i = 1; i <= a.Length; i++) { int d = r[0]; r[0] = i; for (int j = 1; j <= b.Length; j++) { int t = r[j]; r[j] = Math.Min(Math.Min(t + 1, r[j - 1] + 1), d + (a[i - 1] == b[j - 1] ? 0 : 1)); d = t; } } return r[b.Length]; }

    [StructLayout(LayoutKind.Sequential)] struct Pt { public int X, Y; } [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Pt p); [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr w, uint how);
    public static bool Locked { get { return System.Diagnostics.Process.GetProcessesByName("LogonUI").Length > 0; } }
    /// The window you would really hit there, so a click never lands on something lying on top.
    public static IntPtr Top(Point p) { return GetAncestor(WindowFromPoint(new Pt { X = p.X, Y = p.Y }), 2); }
    [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y); [DllImport("user32.dll")] static extern void mouse_event(uint f, int x, int y, uint d, UIntPtr e);
    [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr w);
    /// On a second screen with its own zoom, Windows gives positions that don't match the picture.
    public static bool Zoomed(IntPtr w) { try { uint d = GetDpiForWindow(w); return d != 0 && Math.Abs(d - 96f * Ui.K) > 1; } catch (EntryPointNotFoundException) { return false; } }
    /// One real click. Only used when the app gives no other way to press something.
    public static bool Click(Point p, IntPtr w) {
        SetCursorPos(p.X, p.Y); Thread.Sleep(60); if (System.Windows.Forms.Cursor.Position != p || Top(p) != w) return false;   // you moved the mouse, or something came in front
        mouse_event(2, 0, 0, 0, UIntPtr.Zero); Thread.Sleep(60); mouse_event(4, 0, 0, 0, UIntPtr.Zero); Thread.Sleep(60); return true;
    }

    /// --sight folder: finds each label in made-up windows, and checks the words around them don't fool it
    public static int Check(string dir) {
        int ok = 0, all = 0; var t0 = System.Diagnostics.Stopwatch.StartNew(); var seen = new Dictionary<string, List<List<Words>>>();
        Func<string, List<List<Words>>> pic = n => { if (!seen.ContainsKey(n)) seen[n] = Extras.Lines(File.ReadAllBytes(Path.Combine(dir, n + ".png"))); return seen[n]; }; Action<bool, string> say = (g, s) => { all++; if (g) ok++; else Console.WriteLine("MISS " + s); };
        foreach (var l in File.ReadAllLines(Path.Combine(dir, "words.txt")).Where(x => x != "")) { var p = l.Split('|'); var b = p[2].Split(',').Select(float.Parse).ToArray(); var h = Find(p[1], pic(p[0])); float x = h.Count == 0 ? -1 : h[0].Box.X + h[0].Box.Width / 2, y = h.Count == 0 ? -1 : h[0].Box.Y + h[0].Box.Height / 2; say(h.Count == 1 && x > b[0] && x < b[2] && y > b[1] && y < b[3], p[0] + " " + p[1] + " found " + h.Count + " " + x + "," + y + (h.Count == 0 ? " read: " + string.Join(" / ", pic(p[0]).Select(z => string.Join(" ", z.Select(v => v.Text)))) : "")); }
        foreach (var q in new[] { "game|Delete", "editor|Remember", "shop|Buy now", "game|adventure" }) { var p = q.Split('|'); say(Find(p[1], pic(p[0])).Count == 0, "should not find " + p[1] + " in " + p[0]); }
        say(Secret(pic("login")), "password window"); say(!Secret(pic("shop")), "ordinary window"); say(Nearly("passworc") && Nearly("d5sword") == false && !Nearly("passport") && !Nearly("keyboard"), "misread passwords");
        Console.WriteLine(ok + "/" + all + " right, " + t0.ElapsedMilliseconds / Math.Max(1, seen.Count) + " ms a picture"); return ok == all ? 0 : 1;
    }
}
}
