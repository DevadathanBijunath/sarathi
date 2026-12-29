using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;

namespace Sarathi {
/// "Show me where to click": the genie circles the real button in light, and never presses it for you. It can walk you through a job one click at a time, number everything you can press, and leave a note on the screen.
/// The Mac version is app/Point.swift, and tests/point.txt checks both.
public class Point0 {
    public string Kind, Text = ""; public bool Here;   // at, how, numbers, write or clear
    const RegexOptions O = RegexOptions.IgnoreCase; const string Ask = "^(?:please |can you |could you |will you )*(?:";
    /// What the first group caught, "" if the words fit but nothing was caught, or null if they don't fit.
    static string M(string s, string p) { var x = Regex.Match(s, Ask + p + ")$", O); if (!x.Success) return null; for (int i = 1; i < x.Groups.Count; i++) if (x.Groups[i].Success) return x.Groups[i].Value.Trim(); return ""; }
    static Point0 Of(string k, string t = "", bool here = false) { return new Point0 { Kind = k, Text = t, Here = here }; }

    public static Point0 Wants(string raw) {
        string t = Regex.Replace(Rules.Tidy(raw), "[?.!]+$", "");
        if (M(t, "(?:clear|clean|wipe|remove|hide|erase|get rid of)(?: up)?(?: the| my| all| your| those| these)*(?: screen| drawings?| circles?| marks?| numbers?| labels?| notes? on (?:the|my) screen| pointers?)(?: (?:off|from) (?:the|my) screen)?") != null) return Of("clear");
        if (M(t, "(?:show|put|give me|display)(?: me)?(?: the| some)? (?:numbers|labels)(?: on (?:everything|the buttons|the screen|my screen|it all|all the buttons))?|number (?:everything|the buttons|all the buttons|the screen)|what can i (?:click|press|tap)(?: on)?(?: here| on (?:this|the|my) (?:screen|page|window))?") != null) return Of("numbers");
        string x = M(t, "(?:write|put|show|display)(?: a note(?: saying| that says)?)? (.+?) (?:on|across|over) (?:my|the) screen") ?? M(t, "(?:put|write|leave|show) a note on (?:my|the) screen(?: saying| that says|:)? (.+)");
        if (!string.IsNullOrEmpty(x) && x.Length < 200 && !Regex.IsMatch(x, "^(?:it|that|this|a note|the .+|my .+)$", O)) return Of("write", x);
        const string mark = @"\s*(?:\bhere|\b(?:on|in) (?:this|the|my) (?:screen|app|window|page|program)|\bin here)\s*"; bool here = Regex.IsMatch(t, mark, O); string bare = Regex.Replace(t, mark, " ", O).Trim();
        const string part = "button|menu|icon|tab|link|setting|settings|option|switch|checkbox|search box|text box|box|field|slider";
        x = M(bare, "(?:circle|highlight|point (?:to|at|out)|point me to|show me where) (?:the |a )?(.+?)(?: is| are)?");
        if (!string.IsNullOrEmpty(x) && !Regex.IsMatch(x, "^(?:it|that|this)$", O)) {
            if (Regex.IsMatch(x, "^(?:i|to) ", O)) { string g = Regex.Replace(x, "^(?:i |to |do i )(?:can |should |need to |have to )?(?:click|press|tap|go)?(?: on)? ?(?:to )?", "", O); if (g != "") return Of("how", g, true); }
            return Of("at", x);
        }
        x = M(bare, "(?:where(?:'s| is| are)|find me|show me) (?:the )?(.+? (?:" + part + "))"); if (!string.IsNullOrEmpty(x)) return Of("at", x);
        if (here) { x = M(bare, "where(?:'s| is| are) (?:the )?(.+)"); if (!string.IsNullOrEmpty(x)) return Of("at", x); }
        x = M(bare, "where (?:do|can|should|would) i (?:click|press|tap|go)(?: on)? (?:to )?(.+)"); if (!string.IsNullOrEmpty(x)) return Of("how", x, true);
        x = M(bare, "(?:show|teach|walk|guide|talk) me (?:how to |how i can |how do i |through how to |through )(.+)") ?? (here ? M(bare, "how (?:do|can|would) i (.+)") : null); return string.IsNullOrEmpty(x) ? null : Of("how", x, here);
    }
    /// "7", "click 7" or "number seven", while the numbers are up. 0 if it isn't one.
    public static int Number(string raw) {
        string t = Regex.Replace(Rules.Tidy(raw).ToLowerInvariant(), "^(?:please |click |press |tap |open |choose |pick |on |number |the )*|[.!]+$", ""); int n; if (int.TryParse(t, out n)) return n;
        string[] ones = "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen".Split(' '), tens = "- - twenty thirty forty fifty sixty seventy eighty ninety".Split(' '); var w = t.Split(' ', '-');
        int a = Array.IndexOf(ones, w[0]), b = Array.IndexOf(tens, w[0]); if (w.Length == 1) return a > 0 ? a : b > 1 ? b * 10 : 0; int c = Array.IndexOf(ones, w[1]); return w.Length == 2 && b > 1 && c > 0 && c < 10 ? b * 10 + c : 0;
    }
    /// SARATHI.exe --point tests\point.txt [folder]: which requests are about pointing, what an AI's lines mean and, with a folder, pictures of the light.
    public static int Check(string[] a) {
        int ok = 0, all = 0; var list = new List<Thing> { new Thing { Kind = "button", Name = "Save" }, new Thing { Kind = "field", Name = "To" }, new Thing { Kind = "field", Name = "Message" }, new Thing { Kind = "button", Name = "Send" } };
        foreach (var l in System.IO.File.ReadAllLines(a[0], Encoding.UTF8)) {
            var p = l.Split(new[] { " => " }, StringSplitOptions.None); if (p.Length < 2 || l[0] == '#') continue; string got = "none"; all++;
            if (p[0].StartsWith("n: ")) { int n = Number(p[0].Substring(3)); if (n > 0) got = n.ToString(); }
            else if (p[0].StartsWith("s: ")) got = PilotRules.Standing(p[0].Substring(3)) ?? "none"; else if (p[0].StartsWith("c: ")) got = PilotRules.More(p[0].Substring(3)) ? "carries on" : "none";
            else if (p[0].StartsWith("q: ")) got = Talk.Pause(p[0].Substring(3)).ToString(System.Globalization.CultureInfo.InvariantCulture);
            else if (p[0].StartsWith("p: ")) got = Cloud.Looks(p[0].Substring(3)) ? "a picture" : "none";
            else if (p[0].StartsWith("m: ")) { var s = PilotRules.Move(p[0].Substring(3), list, "tell Priya I'm late"); if (s != null) got = s.Kind == "look" ? "look" : s.Kind == "done" ? "done|" + s.Text : s.Key; }
            else { var w = Wants(p[0]); if (w != null) got = w.Kind + (w.Here ? " here" : "") + (w.Kind == "numbers" || w.Kind == "clear" ? "" : "|" + w.Text); }
            if (got == p[1]) ok++; else Console.WriteLine("MISS " + p[0] + "\n     want " + p[1] + "\n     got  " + got);
        }
        Console.WriteLine(ok + "/" + all + " right"); if (a.Length > 1) Spot.Pictures(a[1]); return ok == all ? 0 : 1;
    }
}

/// The light itself. It's drawn over everything and never takes a click. Call it from the window's thread.
public static class Spot {
    public static List<Thing> Marks = new List<Thing>(); public static IntPtr Win; static readonly List<Fx.Sheet> sheets = new List<Fx.Sheet>(); static System.Windows.Forms.Timer timer, ender;
    static readonly Color Violet = Color.FromArgb(158, 120, 255), Gold = Color.FromArgb(255, 204, 69); public static volatile bool Busy;
    public static void Clear() { Busy = false; Marks = new List<Thing>(); if (timer != null) { timer.Dispose(); timer = null; } if (ender != null) { ender.Dispose(); ender = null; } foreach (var s in sheets) s.Dispose(); sheets.Clear(); }
    static void Later(double s) { Busy = true; ender = new System.Windows.Forms.Timer { Interval = (int)(s * 1000) }; ender.Tick += delegate { Clear(); }; ender.Start(); }
    static void Put(Rectangle at, Action<Graphics> f) { var s = new Fx.Sheet(at); sheets.Add(s); s.Show(); Draw(s, f); }
    static void Draw(Fx.Sheet s, Action<Graphics> f) { using (var b = new Bitmap(s.At.Width, s.At.Height, PixelFormat.Format32bppPArgb)) { using (var g = Graphics.FromImage(b)) { g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit; f(g); } s.Put(b); if (Keep != null) Keep(b, s.At); } }
    static Action<Bitmap, Rectangle> Keep;
    static GraphicsPath Round(RectangleF r, float c) { var p = new GraphicsPath(); c = Math.Min(c, Math.Min(r.Width, r.Height) / 2) * 2; p.AddArc(r.X, r.Y, c, c, 180, 90); p.AddArc(r.Right - c, r.Y, c, c, 270, 90); p.AddArc(r.Right - c, r.Bottom - c, c, c, 0, 90); p.AddArc(r.X, r.Bottom - c, c, c, 90, 90); p.CloseFigure(); return p; }
    static Size Measure(string t, Font f, int wide) { using (var b = new Bitmap(1, 1)) using (var g = Graphics.FromImage(b)) { var s = g.MeasureString(t, f, wide); return new Size((int)Math.Ceiling(s.Width), (int)Math.Ceiling(s.Height)); } }
    static void Chip(string t, float size, Point at, Color fill, Color ink, int wide, Rectangle inside, bool middle) {
        var f = new Font("Segoe UI", size, FontStyle.Bold); var m = Measure(t, f, wide); int pad = (int)(size * 0.8f * Ui.K); var r = new Rectangle(at.X, at.Y, m.Width + pad * 2, m.Height + pad); if (middle) r.X -= r.Width / 2;
        r.X = Math.Max(inside.X + 4, Math.Min(r.X, inside.Right - r.Width - 4)); r.Y = Math.Max(inside.Y + 4, Math.Min(r.Y, inside.Bottom - r.Height - 4));
        Put(r, g => { using (var p = Round(new RectangleF(0.5f, 0.5f, r.Width - 1, r.Height - 1), size * Ui.K * 1.3f)) using (var b = new SolidBrush(fill)) g.FillPath(b, p); using (var b = new SolidBrush(ink)) using (var c = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center }) g.DrawString(t, f, b, new RectangleF(pad / 2f, 0, r.Width - pad, r.Height), c); }); f.Dispose();
    }
    /// Circles one or more places by hand, with a few words beside the first.
    public static void Ring(List<Rectangle> frames, string words, double stay) {
        Clear(); if (frames.Count == 0) return; var first = frames[0]; var all = Screen.FromRectangle(first).Bounds; var use = frames.Where(f => all.IntersectsWith(f)).Take(8).ToList(); float k = Ui.K;
        Put(all, g => { g.Clear(Color.FromArgb(77, 0, 0, 0)); g.CompositingMode = CompositingMode.SourceCopy; foreach (var f in use) { var q = Rectangle.Inflate(f, (int)(10 * k), (int)(8 * k)); q.Offset(-all.X, -all.Y); using (var p = Round(q, 14 * k)) g.FillPath(Brushes.Transparent, p); } });
        var rings = new List<KeyValuePair<Fx.Sheet, PointF[]>>();
        foreach (var f in use) {
            var q = Rectangle.Inflate(f, (int)(10 * k), (int)(8 * k)); bool round = q.Width < 260 * k && q.Height < 160 * k; var e = round ? RectangleF.Inflate(q, q.Width * 0.14f + 4 * k, q.Height * 0.2f + 4 * k) : RectangleF.Inflate(q, 3 * k, 3 * k); int edge = (int)(26 * k); var at = Rectangle.Inflate(Rectangle.Round(e), edge, edge); PointF[] pts;
            if (round) pts = Enumerable.Range(0, 73).Select(i => { double a = 2.3 + i / 72.0 * 2 * Math.PI * 1.12, w = 1 + 0.035 * Math.Sin(a * 1.5) + 0.03 * i / 72; return new PointF((float)(e.X + e.Width / 2 + Math.Cos(a) * e.Width / 2 * w) - at.X, (float)(e.Y + e.Height / 2 + Math.Sin(a) * e.Height / 2 * w) - at.Y); }).ToArray();   // a little uneven, like a circle drawn by hand
            else using (var p = Round(e, 16 * k)) { p.Flatten(); pts = p.PathPoints.Concat(p.PathPoints.Take(1)).Select(z => new PointF(z.X - at.X, z.Y - at.Y)).ToArray(); }
            var s = new Fx.Sheet(at); sheets.Add(s); s.Show(); rings.Add(new KeyValuePair<Fx.Sheet, PointF[]>(s, pts));
        }
        Action<double, double> paint = (part, glow) => { foreach (var r in rings) { int n = Math.Max(2, (int)Math.Ceiling(r.Value.Length * part)); var pts = r.Value.Take(n).ToArray(); Draw(r.Key, g => { foreach (var w in new[] { 22f, 15f, 9f }) using (var p = Pen0(Color.FromArgb((int)(34 * glow), Violet), w * k)) g.DrawLines(p, pts); using (var p = Pen0(Color.FromArgb((int)(90 * glow), Gold), 7.5f * k)) g.DrawLines(p, pts); using (var p = Pen0(Gold, 4.2f * k)) g.DrawLines(p, pts); }); } };
        if (words != "") { int gap = (int)(first.Height * 0.25 + 30 * k), under = first.Bottom + gap; bool fits = under + 46 * k < all.Bottom; Chip(words, 12.5f, new Point(first.X + first.Width / 2, fits ? under : first.Y - gap - (int)(40 * k)), Violet, Color.White, (int)(420 * k), all, true); }
        if (Fx.Calm || Keep != null) paint(1, 1); else { var t0 = Stopwatch.StartNew(); timer = new System.Windows.Forms.Timer { Interval = 45 }; timer.Tick += delegate { double t = t0.Elapsed.TotalSeconds; paint(Math.Min(1, t / 0.45), t < 0.6 ? 1 : 0.72 + 0.28 * Math.Cos((t - 0.6) * 4.5)); }; timer.Start(); paint(0.03, 1); }
        Later(stay);
    }
    static Pen Pen0(Color c, float w) { return new Pen(c, w) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round }; }
    /// A number on everything that can be pressed.
    public static int Number(List<Thing> things, IntPtr w) {
        Clear(); var o = new List<Thing>(); foreach (var t in things) { if (t.Kind == "text" || !t.Enabled || !t.Visible || t.Box.Width < 7 || t.Box.Height < 7 || o.Count >= 150 || o.Any(x => Math.Abs(Mid(x).X - Mid(t).X) < 8 && Math.Abs(Mid(x).Y - Mid(t).Y) < 8)) continue; o.Add(t); }
        if (o.Count == 0) return 0; var all = Screen.FromRectangle(o[0].Box).Bounds; float k = Ui.K;
        using (var f = new Font("Segoe UI", 8.5f, FontStyle.Bold)) using (var c = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center }) Put(all, g => {   // all on one sheet, which is far quicker than one each
            for (int i = 0; i < o.Count; i++) { string n = (i + 1).ToString(); float wd = (10 + 7.5f * n.Length) * k, h = 17 * k; var r = new RectangleF(Math.Max(2, Math.Min(o[i].Box.X - all.X - 6 * k, all.Width - wd - 2)), Math.Max(2, Math.Min(o[i].Box.Y - all.Y - 5 * k, all.Height - h - 2)), wd, h); using (var p = Round(r, 8 * k)) { g.FillPath(new SolidBrush(Gold), p); using (var e = new Pen(Color.FromArgb(120, 0, 0, 0), k)) g.DrawPath(e, p); } g.DrawString(n, f, Brushes.Black, r, c); } });
        Marks = o; Win = w; Later(45); return o.Count;
    }
    static Point Mid(Thing t) { return new Point(t.Box.X + t.Box.Width / 2, t.Box.Y + t.Box.Height / 2); }
    public static void Note(string t) { Clear(); var all = Screen.FromPoint(Cursor.Position).Bounds; Chip(t, t.Length < 40 ? 40 : 22, new Point(all.X + all.Width / 2, all.Y + (int)(all.Height * 0.25)), Color.FromArgb(240, Violet), Color.White, (int)(all.Width * 0.7), all, true); Later(600); }
    /// For the tests: the light on a plain background, saved as pictures.
    public static void Pictures(string dir) {
        System.IO.Directory.CreateDirectory(dir); var all = Screen.PrimaryScreen.Bounds; Bitmap page = null; Keep = (b, at) => { using (var g = Graphics.FromImage(page)) g.DrawImage(b, at.X - all.X, at.Y - all.Y); };
        Action<string, Action> shot = (n, f) => { page = new Bitmap(all.Width, all.Height); using (var g = Graphics.FromImage(page)) g.Clear(Color.Gainsboro); f(); page.Save(System.IO.Path.Combine(dir, n + ".png")); page.Dispose(); Clear(); };
        var things = Enumerable.Range(0, 14).Select(i => new Thing { Kind = "button", Name = "b" + i, Box = new Rectangle(all.X + 200 + i % 7 * 130, all.Y + 200 + i / 7 * 60, 110, 30) }).ToList();
        shot("ring", () => Ring(new List<Rectangle> { things[2].Box }, "1. Click \u201cInsert chart\u201d", 5)); shot("numbers", () => Console.WriteLine("numbers " + Number(things, IntPtr.Zero))); shot("note", () => Note("Back in 5 minutes")); Keep = null; Console.WriteLine("pictures saved");
    }
}

public partial class Pilot {
    /// Runs something on the window's thread and waits for it. The light is drawn there.
    public Action<Action> Ui0 = f => f();
    /// Points things out in the app you're using. Null when there's nothing like that there and it may be an ordinary question.
    public string Show(Point0 w) {
        if (w.Kind == "clear") { Ui0(Spot.Clear); return "All clear."; }
        if (w.Kind == "write") { Ui0(() => Spot.Note(w.Text)); return "It's on your screen. Say \u201cclear the screen\u201d to take it away."; }
        if (Running) return "I'm already busy with something. Press Esc twice to stop me."; IntPtr h0 = Windows().FirstOrDefault(); bool maybe = w.Kind == "how" && !w.Here;
        if (h0 == IntPtr.Zero) return maybe ? null : "Click on the app you mean first, then ask me again.";
        try {
            var h = new Hands(Top(h0)); var s = h.S;
            if (w.Kind == "numbers") { int n = 0; Ui0(() => n = Spot.Number(s.Things, h0)); return n == 0 ? "I can't see any buttons in " + s.App + "." : "Here are " + n + " things you can press in " + s.App + ". Say a number, like \u201c7\u201d."; }
            if (w.Kind == "at") { var f = Spots(w.Text, h); if (f.Count == 0) return "I can't see \u201c" + w.Text + "\u201d in " + s.App + "."; Ui0(() => Spot.Ring(f, "", 12)); Fly(f[0]); new Thread(() => { Thread.Sleep(5000); if (!Running) Fly(null); }) { IsBackground = true }.Start(); return f.Count > 1 ? "I can see " + f.Count + " of those, so I circled them." : "There it is."; }
            return Teach(w.Text, w.Here, h0);
        }
        catch (Halt e) { return maybe ? null : e.Message; }
        catch (System.Windows.Automation.ElementNotAvailableException) { return "That window changed while I was looking. Ask me again."; }
    }
    static IntPtr Top(IntPtr w) { var p = GetLastActivePopup(w); return p != IntPtr.Zero && IsWindowVisible(p) ? p : w; }
    /// Looks among the buttons, then at the words in a picture of the window.
    List<Rectangle> Spots(string name, Hands h) {
        var use = h.S.Things.Where(t => t.Visible && t.Box.Width > 1).Select(t => new Thing { Kind = t.Kind, Name = t.Name, Box = t.Box }).ToList(); var k = PilotRules.Find(name, use); if (k.One >= 0) return new List<Rectangle> { use[k.One].Box };
        if (k.Many != null) return use.Where(t => t.Kind != "text" && k.Many.Contains(t.Name)).Select(t => t.Box).ToList(); if (Sight.Zoomed(h.Win)) return new List<Rectangle>();
        try { var r = Where(h.Win); using (var b = Extras.Picture(h.Win)) return Sight.Find(name, Extras.Lines(b)).Take(6).Select(x => new Rectangle(r.X + (int)x.Box.X, r.Y + (int)x.Box.Y, (int)x.Box.Width, (int)x.Box.Height)).ToList(); } catch (Exception) { return new List<Rectangle>(); }   // no text reader on this PC
    }
    /// One click at a time. You do the clicking; when you've done it, it shows the next one.
    string Teach(string goal, bool here, IntPtr w) {
        Running = true; why = null; GetAsyncKeyState(0x1B); var did = new List<string>(); int n = 0; string lastName = null; Func<string, string> over = s => n == 0 && !here ? null : s;
        try {
            while (n < 8) {
                var now = Windows().FirstOrDefault(); if (now != IntPtr.Zero) w = now; var s = new Hands(Top(w)).S; string no = PilotRules.Blocked(s); if (no != null) return over(no); Step step = null;
                var k = did.Count == 0 ? PilotRules.Find(goal, s.Things) : new PilotRules.Hit(); if (k.One >= 0) step = new Step("click", s.Things[k.One].Name); else step = PilotRules.Obvious(goal, PilotRules.Ahead(goal, s, did));
                if (step == null && (here || did.Count > 0)) { Status("Working out the next step\u2026"); var past = did.ToList(); Step got = null; var t = new Thread(() => { try { got = Think(goal, s, past).Key; } catch (Exception) { } }) { IsBackground = true }; t.Start(); while (t.IsAlive && why == null) { Escape(); Thread.Sleep(50); } step = got; }
                if (why != null) return over(why); if (step == null) return over(n == 0 ? "I couldn't see how to do that in " + s.App + ". Try naming the button, like: where is the Bold button." : "That should be it. Check it's what you wanted.");
                string name = step.Kind == "type" ? step.Field : step.Text, words = step.Kind == "type" ? "Type \u201c" + step.Text + "\u201d here" : step.Kind.StartsWith("turn") ? "Turn " + step.Kind.Substring(5) + " \u201c" + name + "\u201d" : "Click \u201c" + name + "\u201d";
                if (step.Kind == "press") return over("Now press " + (step.Text == "enter" ? "Enter" : step.Text) + ", and that should be it."); if (step.Kind != "click" && step.Kind != "type" && !step.Kind.StartsWith("turn")) return over("That should be it. Check it's what you wanted.");
                if (lastName == name) return over("I'm not sure what comes next, so I stopped there."); var i = PilotRules.Find(name, s.Things); if (i.One < 0) return over("I can't see \u201c" + name + "\u201d in " + s.App + "."); n++; lastName = name;
                if (!Shown(s.Things[i.One].Box, n + ". " + (words.Length > 70 ? words.Substring(0, 70) + "\u2026" : words), step.Kind == "type")) return over(why ?? "I'll leave it there. Ask me again if you get stuck.");
                did.Add("pressed " + name); Thread.Sleep(700); if (did.Count == 1 && PilotRules.Plain(goal) == PilotRules.Plain(name)) return "That's it, you did it.";
            }
            return "That was a lot of steps, so I'll let you take it from here.";
        } finally { Running = false; Fly(null); Status(""); Ui0(Spot.Clear); }
    }
    void Escape() { if ((GetAsyncKeyState(0x1B) & 0x8000) != 0) Stop("OK, I stopped."); }
    /// Circles it and waits for your click there. False if you didn't.
    bool Shown(Rectangle f, string words, bool typing) {
        Ui0(() => Spot.Ring(new List<Rectangle> { f }, words, 45)); Fly(f); Status(words); var near = Rectangle.Inflate(f, 8, 8); GetAsyncKeyState(1); bool down = false, hit = false; var t = Stopwatch.StartNew();
        while (t.Elapsed.TotalSeconds < 45 && !hit && why == null && Spot.Busy) { bool d = (GetAsyncKeyState(1) & 0x8000) != 0; if (down && !d && near.Contains(Cursor.Position)) hit = true; down = d; Escape(); Thread.Sleep(20); }
        if (hit && typing) Thread.Sleep(6000); Ui0(Spot.Clear); return hit;
    }
    /// Presses the thing with that number on it.
    public string Mark(int n, bool on) {
        if (n < 1 || n > Spot.Marks.Count) return "There's no number " + n + "."; if (!on) return "I can press it for you in Pilot mode. To turn it on, type: pilot mode on"; if (Running) return "I'm already busy with something. Press Esc twice to stop me.";
        var t = Spot.Marks[n - 1]; IntPtr w = Spot.Win; Ui0(Spot.Clear); Running = true; why = null; mouse = Cursor.Position;
        try { Press(t, Look(w)); return "I pressed " + t.Name + "."; } catch (Halt e) { return e.Message; } catch (System.Windows.Automation.ElementNotAvailableException) { return "That button is gone now."; } finally { Running = false; Fly(null); Status(""); }
    }

    // --- carrying on after you've stopped it
    /// What was still to do when it was last stopped.
    List<Step> left; List<string> leftDid; IntPtr leftWin; DateTime leftAt;
    public bool CanCarryOn { get { return !Running && left != null && (DateTime.Now - leftAt).TotalMinutes < 20; } }
    /// What you've told it to always or never do.
    public Func<List<string>> Always = () => new List<string>();
    public string CarryOn() { return CanCarryOn ? Run(left, leftWin, leftDid) : "There's nothing to carry on with."; }
    string Keep(string s, List<Step> steps, List<string> did, IntPtr w) { if (steps.Count == 0 || !Regex.IsMatch(s, "^(?:You moved the mouse|You pressed Esc twice|I stopped)|online")) return s; left = steps; leftDid = did; leftWin = w; leftAt = DateTime.Now; return s + " Say \u201ccarry on\u201d when you're ready."; }

    // --- many steps from one answer
    /// Writes many steps at once. Null means the online brain, if there is one. The tests put their own here, so they never go online.
    public Func<string, Action<string>, string> Scribe; public bool Strides = true;
    /// The quick way, with the online brain: one answer holds many steps, and each is done as soon as it's written. Every one still goes through Act, with all its checks. Null when no AI answered, so the slower way can have a go.
    string Stride(string goal, ref IntPtr w, List<string> did, List<string> before0) {
        if (!Strides || Scribe == null && !Cloud.Ready) return null; var past = before0.Concat(did).ToList(); int idle = 0; var always = Always();
        for (int turn = 0; turn < 20; turn++) {
            var s = Look(w).S; var list = PilotRules.Shortlist(goal, s, 120); string q = PilotRules.Brief(goal, s, list, past, always), all = "", start = ""; int state = 0; var key = new object(); Status(turn == 0 ? "Working it out\u2026" : "Looking again\u2026"); int mine = Ai.Turn;
            Action<string> add = x => { lock (key) { if (state != 0) return; if (!x.StartsWith(start)) { state = 1; return; } start = all = x; } };   // a different start means another AI took over, so look again
            new Thread(() => { string r = null; try { r = Scribe != null ? Scribe(q, add) : Cloud.Ask(PilotRules.Many, new List<string[]> { new[] { "user", q } }, 900, null, false, add); } catch (Exception) { } if (r != null) add(r + "\n"); lock (key) if (state == 0 || r == null) state = r == null ? 2 : 1; }) { IsBackground = true }.Start();
            int i = 0, n = 0; bool ended = false;
            try {
                while (true) {
                    string l = null; int now; lock (key) { now = state; var ls = all.Split('\n'); if (i < ls.Length - 1) l = ls[i]; }
                    if (l == null) { if (now == 0) { Pause(50); continue; } ended = true; if (now == 2 && turn == 0 && n == 0) return null; break; }
                    i++; var m = PilotRules.Move(l, list, goal); if (m == null) continue; if (m.Kind == "look") break; if (m.Kind == "done") return m.Text == "" ? "That should be it. Please check it." : m.Text.TrimEnd('.') + ".";
                    if (past.Count >= 40) return "That was a lot of steps, so I stopped to let you check.";
                    var before = Windows(); string d;
                    try {
                        if (m.Kind == "open") { string r = OpenApp(m.Text); if (!r.StartsWith("Opening")) { past.Add("couldn't open " + m.Text); break; } w = Opened(m.Text, before); did.Add("opened " + m.Text); past.Add("opened " + m.Text); n++; break; }
                        d = Act(m, w, 1.2); past.Add(d); did.Add(d); n++; Pause(150);
                    } catch (Halt e) { if (!e.Soft || why != null) throw; past.Add("couldn't do \"" + (l.Length > 60 ? l.Substring(0, 60) : l) + "\": " + e.Message); break; }
                    if (past.Count > 3 && past.Skip(past.Count - 4).Distinct().Count() == 1) return "Then I wasn't getting any further, so please check it.";
                    var opened = Windows().FirstOrDefault(x => !before.Contains(x)); if (opened != IntPtr.Zero) { w = opened; break; }   // the step opened another window
                }
            } finally { if (!ended && Scribe == null && Ai.Turn == mine) Ai.Interrupt(); }   // it may still be writing
            idle = n == 0 ? idle + 1 : 0; if (idle > 1) return past.Count == 0 ? "I couldn't see how to do that here. Try naming the button, like: click New." : "Then I wasn't sure what to do next, so please check it."; Pause(400);
        }
        return "That was a lot of steps, so I stopped to let you check.";
    }
}
}
