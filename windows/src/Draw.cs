using System;
using System.Collections.Generic;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;
using System.Windows.Forms;

namespace Sarathi {
/// "Draw a house": opens Paint and draws it with the real mouse, line by line. What it doesn't know how to draw it looks up once,
/// among the free line icons at iconify.design, and remembers. Move the mouse or press Esc and it stops.
public static class Draw {
    const RegexOptions O = RegexOptions.IgnoreCase;
    /// What to draw, or null when it isn't about drawing.
    public static string Wants(string text) {
        string t = Rules.Tidy(text); var m = Regex.Match(t, @"^(?:open|launch|start)(?: up)? (?:the |ms |microsoft )?paint(?: app)?(?: (?:on|in) (?:the |my )?(?:windows|pc|laptop|dell|computer))?,?(?: and)?(?: then)? (?:draw|sketch|doodle|paint|make) (?:me |us )?(?<x>.+)$", O);
        if (!m.Success) m = Regex.Match(t, @"^(?:draw|sketch|doodle) (?:me |us )?(?<x>.+?)(?:,? (?:in|on|with|using) (?:ms |microsoft )?paint(?: app)?)?$", O); if (!m.Success) return null;
        string x = Regex.Replace(m.Groups["x"].Value, @"^(?:a |an |the |some |my )?(?:(?:picture|drawing|sketch|doodle|image) of )?(?:a |an |the |some )?|(?: for me| please)+$", "", O).Trim().ToLower();
        return x == "" || x.Length > 40 || !Regex.IsMatch(x, @"^[\p{L}][\p{L} '-]*$") || Regex.IsMatch(x, @"^(?:up|out|on|from|attention|it|that|this|conclusions?|blood|money|cash)\b|\b(?:chart|graph|table|diagram|conclusion)$", O) ? null : x;
    }

    /// The usual name for it: "home" is a house.
    public static string Name(string x) { string k; return Same.TryGetValue(x, out k) ? k : x; }
    // --- pictures, as lines on a page 24 wide and 24 high
    static readonly Dictionary<string, string> Known = new Dictionary<string, string> {
        {"house", "M4 10.6V21H20V10.6M2.5 12L12 3.5L21.5 12M4 10.66H20M16 7.2V4H18V9M10 21V15H14V21M6 13H9V16H6ZM6 14.5H9M7.5 13V16M15.5 13H18.5V16H15.5ZM15.5 14.5H18.5M17 13V16M13.1 18.2V18.5"},
        {"smiley face", "M2 12A10 10 0 1 1 22 12A10 10 0 1 1 2 12M8 8V10M16 8V10M7 14C8.5 18 15.5 18 17 14"},
        {"star", "M12 2L15 9L22.5 9.3L16.6 14L18.7 21.3L12 17L5.3 21.3L7.4 14L1.5 9.3L9 9Z"},
        {"sun", "M7.5 12A4.5 4.5 0 1 1 16.5 12A4.5 4.5 0 1 1 7.5 12M12 2V5M12 19V22M2 12H5M19 12H22M5 5L7 7M17 17L19 19M19 5L17 7M7 17L5 19"},
        {"tree", "M10.5 22V15M13.5 22V15M8 22H16M10.5 15H13.5M10.5 15C4 16.5 2.5 10.5 6.5 9C5 4 12 1 14.5 4.5C19 3.5 21 8 18.5 10.5C20.5 14 16.5 16 13.5 15"},
        {"heart", "M12 21C4 15 2 11.5 2 8C2 2.5 9.5 1.5 12 6.5C14.5 1.5 22 2.5 22 8C22 11.5 20 15 12 21"},
        {"flower", "M10 9A2 2 0 1 1 14 9A2 2 0 1 1 10 9M10.5 7.5C8 4 11 1.5 12 2C13 1.5 16 4 13.5 7.5M13.9 8.2C17.5 5.5 20 9 18.5 10.5C17.5 12 15 11.5 13.8 10M13.3 10.6C15 14.5 11 15 10.7 10.6M10.2 10C9 11.5 6.5 12 5.5 10.5C4 9 6.5 5.5 10.1 8.2M12 14V22M12 19C9 19 8 17 7.5 16C10 15.5 12 17 12 19M12 20.5C15 20.5 16 18.5 16.5 17.5C14 17 12 18.5 12 20.5"},
    };
    static readonly Dictionary<string, string> Same = new Dictionary<string, string> { {"home","house"},{"hut","house"},{"smiley","smiley face"},{"happy face","smiley face"},{"face","smiley face"},{"love heart","heart"},{"sunshine","sun"} };
    static string Folder { get { return Path.Combine(Life.Folder, "drawings"); } }
    static string FileFor(string x) { return Path.Combine(Folder, Regex.Replace(x, @"[^\p{L}]+", "-") + ".txt"); }

    /// The lines of a picture: from memory, from what it learned before, or looked up now. Null if there's no such picture.
    public static List<List<PointF>> Lines(string x, Action<string> say) {
        string k, d; if (Same.TryGetValue(x, out k)) x = k; if (Known.TryGetValue(x, out d)) return Svg.Path(d);
        try { if (File.Exists(FileFor(x))) return Svg.Read(File.ReadAllText(FileFor(x))); } catch (IOException) { }
        say("I don't know how to draw " + A(x) + " yet. Looking it up\u2026"); string s = Learn(x); if (s == null) return null; var l = Svg.Read(s); if (l.Count == 0) return null;
        try { Directory.CreateDirectory(Folder); File.WriteAllText(FileFor(x), s); } catch (IOException) { } return l;
    }
    static string A(string x) { return (Regex.IsMatch(x, @"s$|^(?:some|two|three)\b") && !x.EndsWith("ss") ? "" : Regex.IsMatch(x, "^[aeiou]") ? "an " : "a ") + x; }
    static string Get(string u) { ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12; var q = (HttpWebRequest)WebRequest.Create(u); q.UserAgent = "Sarathi"; q.Timeout = q.ReadWriteTimeout = 9000; using (var r = q.GetResponse()) using (var s = new StreamReader(r.GetResponseStream(), Encoding.UTF8)) { var b = new char[400000]; int n = s.ReadBlock(b, 0, b.Length); return new string(b, 0, n); } }
    static readonly string[] Best = { "lucide", "tabler", "iconoir", "hugeicons", "ph", "streamline", "solar", "fluent", "mdi", "fluent-emoji-high-contrast", "game-icons" };
    /// Only the name of the thing is sent. What comes back is read as lines and nothing else.
    static string Learn(string x) {
        foreach (string word in new[] { x, x.Split(' ').Last() }.Distinct()) foreach (string y in new[] { word, word.EndsWith("s") ? word.Substring(0, word.Length - 1) : word }.Distinct()) {
            Dictionary<string, object> o; try { o = new JavaScriptSerializer().Deserialize<Dictionary<string, object>>(Get("https://api.iconify.design/search?limit=200&query=" + Uri.EscapeDataString(y))); } catch (WebException) { throw new Exception("I couldn't look that up. Check your internet connection."); } catch (ArgumentException) { return null; }
            var all = ((System.Collections.ArrayList)o["icons"]).Cast<string>().Where(i => Regex.IsMatch(i, @"^[a-z0-9-]+:[a-z0-9-]+$") && !Regex.IsMatch(i, "-(?:bold|fill|filled|duotone|twotone|off|slash|plus|x|minus|sharp|line-duotone)$")).ToList();
            string slug = y.Replace(' ', '-'); Func<string, int> rank = i => { var p = i.Split(':'); int b = Array.IndexOf(Best, p[0]); return (p[1] == slug ? 0 : p[1].StartsWith(slug + "-") || p[1].EndsWith("-" + slug) ? 40 : 90) + (b < 0 ? 30 : b); };
            foreach (var i in all.OrderBy(rank).Take(4)) { try { string s = Get("https://api.iconify.design/" + i.Replace(':', '/') + ".svg"); if (!s.Contains("transform=") && Svg.Read(s).Count > 0) return s; } catch (WebException) { } }
        }
        return null;
    }

    // --- the hand
    [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y); [DllImport("user32.dll")] static extern void mouse_event(uint f, int x, int y, uint d, UIntPtr e); [DllImport("user32.dll")] static extern short GetAsyncKeyState(int k); [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr w, out Edge r); [StructLayout(LayoutKind.Sequential)] struct Edge { public int L, T, R, B; }
    /// Keeps the genie off the page while it draws, and shows how far it is. Set by the window.
    public static Action<bool> Hide = h => { }; public static Action<string> Say = s => { }; /// Where the pen is, so the genie can fly along with it. Null when it is done.
    public static Action<Point?> Pen = p => { };
    [DllImport("winmm.dll")] static extern uint timeBeginPeriod(uint ms); [DllImport("winmm.dll")] static extern uint timeEndPeriod(uint ms);
    /// The way a real mouse reports itself, so Paint gets every point.
    static void Move(int x, int y) { var b = Screen.PrimaryScreen.Bounds; mouse_event(0x8001, (int)((x * 65536L + 32768) / b.Width), (int)((y * 65536L + 32768) / b.Height), 0, UIntPtr.Zero); }
    static int told; static void Tap(Point p) { Move(p.X, p.Y); Thread.Sleep(22); mouse_event(2, 0, 0, 0, UIntPtr.Zero); Thread.Sleep(20); mouse_event(4, 0, 0, 0, UIntPtr.Zero); Thread.Sleep(22); }
    static bool Turn(Point a, Point b, Point c) { double t = Math.Abs(Math.Atan2(b.Y - a.Y, b.X - a.X) - Math.Atan2(c.Y - b.Y, c.X - b.X)); if (t > Math.PI) t = 2 * Math.PI - t; return t > .5; }
    public static volatile bool Stop; public static volatile bool Busy;
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr w, IntPtr after, int x, int y, int cx, int cy, uint f);
    /// Windows won't let an app in the background put another window in front. So it lifts Paint above the rest and clicks its title bar, as you would.
    static void Raise(IntPtr w) {
        for (int i = 0; i < 4 && Pc.GetForegroundWindow() != w; i++) { Places.Front(w); Thread.Sleep(120); }
        for (int i = 0; i < 3 && Pc.GetForegroundWindow() != w; i++) {
            Edge e; SetWindowPos(w, (IntPtr)(-1), 0, 0, 0, 0, 0x13); Thread.Sleep(200); if (GetWindowRect(w, out e)) { Move((e.L + e.R) / 2, Math.Max(e.T, Screen.FromHandle(w).Bounds.Top) + 12); Thread.Sleep(40); mouse_event(2, 0, 0, 0, UIntPtr.Zero); Thread.Sleep(40); mouse_event(4, 0, 0, 0, UIntPtr.Zero); Thread.Sleep(300); } SetWindowPos(w, (IntPtr)(-2), 0, 0, 0, 0, 0x13);
        }
    }
    static bool Paint(IntPtr w) { uint p; Pc.GetWindowThreadProcessId(w, out p); try { using (var q = System.Diagnostics.Process.GetProcessById((int)p)) if (q.ProcessName.ToLower() == "mspaint") return true; } catch (ArgumentException) { } return Pilot.Class(w) == "MSPaintApp"; }
    /// Opens Paint, draws, and says how it went. Call it away from the window's thread.
    public static string Do(string x, Action<string> say) {
        if (Busy) return "I'm still drawing. Press Esc to stop me."; Busy = true; Stop = false; timeBeginPeriod(1);
        try {
            var lines = Lines(x, say); if (lines == null) return "I couldn't find out how to draw " + A(x) + ". Try something else, like a cat or a rocket."; say("Drawing " + A(x) + "\u2026");
            var old = Pilot.Windows().Where(Paint).ToList(); Pc.Go("ms-paint:"); IntPtr w = IntPtr.Zero; for (int i = 0; i < 60 && w == IntPtr.Zero; i++) { Thread.Sleep(200); w = Pilot.Windows().FirstOrDefault(y => Paint(y) && (!old.Contains(y) || i > 20)); } if (w == IntPtr.Zero) return "Paint didn't open.";
            Pc.ShowWindow(w, 3); Thread.Sleep(900); Raise(w); if (Pc.GetForegroundWindow() != w) return "Paint opened, but Windows kept it behind another window. Click Paint, then ask me again."; Thread.Sleep(250); Edge e; if (!GetWindowRect(w, out e)) return "Paint closed.";
            Rectangle page = Page(new Rectangle(e.L, e.T, e.R - e.L, e.B - e.T)); if (page.Width < 120 || page.Height < 120) return "I couldn't find the page to draw on in Paint.";
            float x0 = lines.Min(l => l.Min(p => p.X)), x1 = lines.Max(l => l.Max(p => p.X)), y0 = lines.Min(l => l.Min(p => p.Y)), y1 = lines.Max(l => l.Max(p => p.Y)), s = Math.Min(page.Width * .8f / Math.Max(1, x1 - x0), page.Height * .8f / Math.Max(1, y1 - y0)), dx = page.X + page.Width / 2f - (x0 + x1) / 2 * s, dy = page.Y + page.Height / 2f - (y0 + y1) / 2 * s; GetAsyncKeyState(0x1B);
            Func<float, float, Point> spot = (a, b) => new Point((int)(dx + a * s), (int)(dy + b * s)); string name = Name(x); var strokes = lines.Select(l => l.Select(p => spot(p.X, p.Y)).ToList()).ToList(); int floor = Colour.Stands(name) ? spot(0, y1).Y : -1;
            var plan = Colour.Of(name, strokes.Select(l => l.Select(p => new Point(p.X - page.X, p.Y - page.Y)).ToArray()).ToList(), page.Size, (a, b) => { var p = spot(a, b); return new Point(p.X - page.X, p.Y - page.Y); }, floor < 0 ? -1 : floor - page.Y);
            Colour.Tools tools = null; var look = new Thread(() => tools = Colour.Find(w)) { IsBackground = true }; look.Start(); if (plan.Ink != 0) { look.Join(8000); if (tools != null) Tap(tools.Inks[plan.Ink]); }
            if (floor > 0) { int mid = page.X + page.Width / 2; strokes.Add(new List<Point> { new Point(mid, floor), new Point(page.Right + 24, floor) }); strokes.Add(new List<Point> { new Point(mid, floor), new Point(page.X - 24, floor) }); }
            Hide(false);
            foreach (var q in strokes) {
                Pen(q[0]); if (Stop || Pc.GetForegroundWindow() != w || (GetAsyncKeyState(0x1B) & 0x8001) != 0) return Stopped; Move(q[0].X, q[0].Y); Thread.Sleep(20); mouse_event(2, 0, 0, 0, UIntPtr.Zero); Thread.Sleep(20);
                try { Point at = q[0]; for (int i = 1; i < Math.Max(2, q.Count); i++) { Point to = i < q.Count ? q[i] : new Point(q[0].X + 1, q[0].Y); double far = Math.Sqrt((to.X - at.X) * (to.X - at.X) + (to.Y - at.Y) * (to.Y - at.Y)); int n = Math.Max(1, (int)(far / 16)); bool corner = i + 1 >= q.Count || Turn(at, to, q[i + 1]); for (int k = 1; k <= n; k++) {
                    int u = at.X + (to.X - at.X) * k / n, v = at.Y + (to.Y - at.Y) * k / n; Move(u, v); if (Environment.TickCount - told > 60) { told = Environment.TickCount; Pen(new Point(u, v)); } Thread.Sleep(k == n && corner ? 20 : 5); var c = Cursor.Position; if (Stop || Math.Abs(c.X - u) + Math.Abs(c.Y - v) > 25 || Pc.GetForegroundWindow() != w || (GetAsyncKeyState(0x1B) & 0x8001) != 0) return Stopped; } at = to; } }
                finally { mouse_event(4, 0, 0, 0, UIntPtr.Zero); } Thread.Sleep(18);
            }
            if (plan.Spots.Count > 0) { look.Join(8000); if (tools != null) { say("Now the colours\u2026"); Tap(tools.Fill); Thread.Sleep(120); int ink = -1; foreach (var c in plan.Spots) { if (Stop || Pc.GetForegroundWindow() != w || (GetAsyncKeyState(0x1B) & 0x8001) != 0) return Stopped; if (c.Ink != ink) { ink = c.Ink; Tap(tools.Inks[ink]); Thread.Sleep(50); } var p = new Point(page.X + c.At.X, page.Y + c.At.Y); Pen(p); Tap(p); Thread.Sleep(45); var now = Cursor.Position; if (Math.Abs(now.X - p.X) + Math.Abs(now.Y - p.Y) > 25) return Stopped; } } }
            return "There's your " + x + ". It isn't saved yet.";
        } finally { Pen(null); timeEndPeriod(1); Busy = false; }
    }
    const string Stopped = "I stopped drawing.";
    /// The biggest white part of Paint's window: that's the page.
    static Rectangle Page(Rectangle w) {
        w.Intersect(Screen.FromRectangle(w).Bounds); using (var b = new Bitmap(w.Width, w.Height)) { using (var g = Graphics.FromImage(b)) g.CopyFromScreen(w.Location, Point.Empty, w.Size);
            const int step = 6; int cw = w.Width / step, ch = w.Height / step; var h = new int[cw]; int best = 0; Rectangle r = Rectangle.Empty;
            for (int y = 0; y < ch; y++) { for (int x = 0; x < cw; x++) { var c = b.GetPixel(x * step, y * step); h[x] = c.R > 253 && c.G > 253 && c.B > 253 ? h[x] + 1 : 0; } for (int x = 0; x < cw; x++) { int low = h[x]; for (int k = x; k < cw && low > 0; k++) { low = Math.Min(low, h[k]); int a = low * (k - x + 1); if (a > best) { best = a; r = new Rectangle(x, y - low + 1, k - x + 1, low); } } } }
            return new Rectangle(w.X + r.X * step + 6, w.Y + r.Y * step + 6, r.Width * step - 12, r.Height * step - 12); }
    }
}

/// Turns the shapes in a simple SVG picture into lists of points. Everything else in the file is ignored.
public static class Svg {
    static float N(string s, string name) { var m = Regex.Match(s, "(?<![\\w-])" + name + "=\"(-?[0-9.]+)\""); return m.Success ? float.Parse(m.Groups[1].Value, CultureInfo.InvariantCulture) : 0; }
    public static List<List<PointF>> Read(string s) {
        var o = new List<List<PointF>>(); foreach (Match m in Regex.Matches(s, "<(path|circle|ellipse|rect|line|polyline|polygon)\\b([^>]*)>")) { string k = m.Groups[1].Value, a = m.Groups[2].Value; if (Regex.IsMatch(a, "fill=\"none\"") && Regex.IsMatch(a, "stroke=\"none\"")) continue;
            if (k == "path") { var d = Regex.Match(a, "(?<![\\w-])d=\"([^\"]*)\""); if (d.Success) o.AddRange(Path(d.Groups[1].Value)); }
            else if (k == "circle" || k == "ellipse") { float x = N(a, "cx"), y = N(a, "cy"), u = N(a, k == "circle" ? "r" : "rx"), v = N(a, k == "circle" ? "r" : "ry"); o.Add(Enumerable.Range(0, 37).Select(i => new PointF(x + u * (float)Math.Cos(i * Math.PI / 18), y + v * (float)Math.Sin(i * Math.PI / 18))).ToList()); }
            else if (k == "rect") { float x = N(a, "x"), y = N(a, "y"), w = N(a, "width"), h = N(a, "height"); o.Add(new List<PointF> { new PointF(x, y), new PointF(x + w, y), new PointF(x + w, y + h), new PointF(x, y + h), new PointF(x, y) }); }
            else if (k == "line") o.Add(new List<PointF> { new PointF(N(a, "x1"), N(a, "y1")), new PointF(N(a, "x2"), N(a, "y2")) });
            else { var d = Regex.Match(a, "points=\"([^\"]*)\""); var n = Regex.Matches(d.Groups[1].Value, @"-?[0-9.]+").Cast<Match>().Select(z => float.Parse(z.Value, CultureInfo.InvariantCulture)).ToList(); var l = new List<PointF>(); for (int i = 0; i + 1 < n.Count; i += 2) l.Add(new PointF(n[i], n[i + 1])); if (l.Count > 1) { if (k == "polygon") l.Add(l[0]); o.Add(l); } }
            if (o.Count > 400) break; } return o;
    }
    public static List<List<PointF>> Path(string d) {
        var o = new List<List<PointF>>(); List<PointF> cur = null; int i = 0; double x = 0, y = 0, sx = 0, sy = 0, px = 0, py = 0; char c = ' ', was = ' ';
        Action skip = () => { while (i < d.Length && (char.IsWhiteSpace(d[i]) || d[i] == ',')) i++; };
        Func<double> num = () => { skip(); int s = i; if (i < d.Length && (d[i] == '-' || d[i] == '+')) i++; bool dot = false; while (i < d.Length && (char.IsDigit(d[i]) || d[i] == '.' && !dot)) { if (d[i] == '.') dot = true; i++; } if (i < d.Length && (d[i] == 'e' || d[i] == 'E')) { i++; if (i < d.Length && (d[i] == '-' || d[i] == '+')) i++; while (i < d.Length && char.IsDigit(d[i])) i++; } double v; if (i == s || !double.TryParse(d.Substring(s, i - s), NumberStyles.Float, CultureInfo.InvariantCulture, out v)) throw new FormatException(); return v; };
        Func<double> flag = () => { skip(); if (i >= d.Length || d[i] != '0' && d[i] != '1') throw new FormatException(); return d[i++] - '0'; };
        Action<double, double> to = (u, v) => { if (cur == null) { cur = new List<PointF> { new PointF((float)x, (float)y) }; o.Add(cur); } cur.Add(new PointF((float)u, (float)v)); x = u; y = v; };
        Action<double, double, double, double, double, double> cubic = (a, b, e, f, u, v) => { double x0 = x, y0 = y; for (int k = 1; k <= 12; k++) { double t = k / 12.0, r = 1 - t; to(r * r * r * x0 + 3 * r * r * t * a + 3 * r * t * t * e + t * t * t * u, r * r * r * y0 + 3 * r * r * t * b + 3 * r * t * t * f + t * t * t * v); } };
        try { while (true) { skip(); if (i >= d.Length) break; if (char.IsLetter(d[i])) c = d[i++]; else if (c == ' ' || c == 'Z' || c == 'z') break; bool rel = char.IsLower(c); double ox = rel ? x : 0, oy = rel ? y : 0;
            switch (char.ToUpper(c)) {
                case 'M': x = ox + num(); y = oy + num(); sx = x; sy = y; cur = null; c = rel ? 'l' : 'L'; break;
                case 'L': { double u = ox + num(), v = oy + num(); to(u, v); break; } case 'H': to(ox + num(), y); break; case 'V': to(x, oy + num()); break;
                case 'C': { double a = ox + num(), b = oy + num(), e = ox + num(), f = oy + num(), u = ox + num(), v = oy + num(); cubic(a, b, e, f, u, v); px = e; py = f; break; }
                case 'S': { bool z = "CS".IndexOf(was) >= 0; double a = z ? 2 * x - px : x, b = z ? 2 * y - py : y, e = ox + num(), f = oy + num(), u = ox + num(), v = oy + num(); cubic(a, b, e, f, u, v); px = e; py = f; break; }
                case 'Q': case 'T': { double a, b; if (char.ToUpper(c) == 'Q') { a = ox + num(); b = oy + num(); } else { bool z = "QT".IndexOf(was) >= 0; a = z ? 2 * x - px : x; b = z ? 2 * y - py : y; } double u = ox + num(), v = oy + num(); cubic(x + 2 * (a - x) / 3, y + 2 * (b - y) / 3, u + 2 * (a - u) / 3, v + 2 * (b - v) / 3, u, v); px = a; py = b; break; }
                case 'A': { double rx = Math.Abs(num()), ry = Math.Abs(num()), g = num() * Math.PI / 180, big = flag(), sw = flag(), u = ox + num(), v = oy + num(); Arc(x, y, rx, ry, g, big > 0, sw > 0, u, v, to); break; }
                case 'Z': if (cur != null) to(sx, sy); x = sx; y = sy; cur = null; break; default: throw new FormatException();
            } was = char.ToUpper(c); } } catch (FormatException) { } return o.Where(l => l.Count > 1).ToList();
    }
    static void Arc(double x, double y, double rx, double ry, double g, bool big, bool sweep, double u, double v, Action<double, double> to) {
        if (rx == 0 || ry == 0 || x == u && y == v) { to(u, v); return; } double cg = Math.Cos(g), sg = Math.Sin(g), dx = (x - u) / 2, dy = (y - v) / 2, a = cg * dx + sg * dy, b = -sg * dx + cg * dy, l = a * a / (rx * rx) + b * b / (ry * ry); if (l > 1) { rx *= Math.Sqrt(l); ry *= Math.Sqrt(l); }
        double q = rx * rx * ry * ry - rx * rx * b * b - ry * ry * a * a, k = Math.Sqrt(Math.Max(0, q / (rx * rx * b * b + ry * ry * a * a))) * (big == sweep ? -1 : 1), e = k * rx * b / ry, f = -k * ry * a / rx, cx = cg * e - sg * f + (x + u) / 2, cy = sg * e + cg * f + (y + v) / 2, t0 = Math.Atan2((b - f) / ry, (a - e) / rx), t1 = Math.Atan2((-b - f) / ry, (-a - e) / rx), dt = t1 - t0;
        if (sweep && dt < 0) dt += 2 * Math.PI; if (!sweep && dt > 0) dt -= 2 * Math.PI; int n = Math.Max(3, (int)(Math.Abs(dt) / .2)); for (int i = 1; i <= n; i++) { double t = t0 + dt * i / n, p = rx * Math.Cos(t), r = ry * Math.Sin(t); if (i == n) to(u, v); else to(cg * p - sg * r + cx, sg * p + cg * r + cy); }
    }
}
}
