using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Management;
using System.Runtime.InteropServices;
using System.Speech.Recognition;
using System.Speech.Synthesis;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;

namespace Sarathi {
/// Memory, routines, weather, the morning brief, the clipboard, the screen and looking after the PC.
/// The Mac version of this is app/Extras.swift.
public static class Extras {
    const RegexOptions O = RegexOptions.IgnoreCase | RegexOptions.CultureInvariant;
    // --- understanding
    public static Act Parse(string t) {
        Match m; Func<string, bool> f = p => (m = Regex.Match(t, "^(?:" + p + ")$", O)).Success; m = null; Func<int, string> g = i => m.Groups[i].Value;
        if (f("(?:when|whenever|if) i say [\"']?(.+?)[\"']?(?:, ?| then )(?:then |please |you )?(.+)")) return new Act("routine", g(1).ToLower() + ": " + g(2));
        if (f("(?:what are |show |list )?(?:me )?my routines")) return new Act("routines");
        if (f("(?:forget|delete|remove) (?:the |my )?(?:routine (?:called )?(.+)|(.+?) routine)")) return new Act("unroutine", (g(1) + g(2)).ToLower());
        if (f("(?:my (?:home )?(?:city|town) is|i live in|set my (?:home )?(?:city|town) to) (.+)")) return new Act("city", g(1));
        if (f("(?:remember|don't forget) that (.+)|remember (my .+ (?:is|are) .+|i (?:parked|left|put|kept|like|love|hate|prefer|am) .+)")) return new Act("remember", g(1) + g(2));
        if (f("what do you (?:remember|know)(?: about me)?|what have i told you|show (?:me )?(?:your|my) memor(?:y|ies)")) return new Act("recall");
        if (f("forget everything(?: about me)?|clear your memory")) return new Act("forget");
        if (f("forget (?:that |about |what i said about )?(.+)") && !Regex.IsMatch(g(1), "^(?:it|that|this)$", O)) return new Act("forget", g(1));
        if (f("good morning|(?:give me |show me |what's |tell me )?(?:my |the )?(?:(?:morning |daily )(?:update|summary)|(?:morning |daily )?brief(?:ing)?)|brief me|(?:what's|how's|what does|how does) my day(?: look(?:ing)?)?(?: like)?(?: today)?")) return new Act("brief");
        if (f("(?:read|show|what's (?:on|in)|what is (?:on|in))(?: me)? (?:my |the )?clipboard|what did i (?:just )?copy")) return new Act("clip");
        if (f("(summari[sz]e|explain|translate|simplify|fix|rewrite|shorten)(?: what's (?:on|in))? (?:my |the )?(?:clipboard|what i (?:just )?copied|copied text)(.*)")) return new Act("clipsum", g(1).ToLower() + " this" + g(2));
        if (f("what(?:'s| is| am i| do i have)(?: (?:this|that|it))?(?: i'm| am i)? (?:holding|in my hand|in front of (?:the |my )?(?:camera|webcam|you))(?: up)?|(?:look|have a look|take a look) (?:at (?:this|me|what i'm holding)|through (?:the |my )?(?:camera|webcam))|(?:what (?:do|can) you see|read this|what does this say|look|see)(?: (?:with|through|on|in|using)) (?:the |my )?(?:camera|webcam)|(?:use|open) (?:the |my )?(?:camera|webcam) (?:to|and) (?:read|look|see|tell) .+|scan (?:this |a |the )?(?:qr|bar)(?: ?code)?(?: with (?:the |my )?(?:camera|webcam))?|read (?:this |the )?(?:paper|page|label|note|book|card|sign|qr code) (?:i'm holding|with (?:the |my )?(?:camera|webcam)|to the camera)")) return new Act("look", t);
        if (f("(?:what's|what is|read|explain|summari[sz]e|look at|describe)(?: (?:on|what's on))? (?:my |the |this )(?:screen|window|page)(?: say| for me)?|what am i looking at|what does (?:this|my|the) (?:screen|window|page|error) (?:say|mean)")) return new Act("screen", t);
        if (f("(?:how's|how is|check) (?:my |the |this )?(?:mac|pc|computer|laptop)(?:(?:'s|’s)? health)?(?: doing)?|(?:system|computer|mac|pc) (?:status|health)|(?:what's|what is|which apps? (?:is|are)|why is) .*(?:using (?:up )?(?:all )?(?:my |the )?(?:memory|ram|cpu)|(?:computer|mac|pc|laptop) (?:so )?slow)|how much (?:storage|disk space|space|memory|ram) (?:do i have|is|have i got)(?: left| free)?")) return new Act("status");
        if (f("(?:clean up|clear|delete|free up) (?:some |my |the |old )?(?:temp(?:orary)? files|disk space|storage|space|junk(?: files)?|cache)")) return new Act("settings", "storage");
        if (f("(?:show |open |change |what are |list )?(?:me )?(?:my |the )?(?:start ?up|login) (?:apps|items|programs)|(?:what|which) (?:apps|programs) (?:start|open|run) (?:by themselves|at startup|when i (?:log|sign) in|on startup)")) return new Act("settings", "startup apps");
        if (f("(?:show |what's )?(?:me )?my (?:screen|app) time(?: today)?|how (?:long|much time) (?:did|have) i (?:use|used|spend|spent)(?: on| in)? (?:my apps|each app|apps|my (?:mac|computer|pc|laptop))(?: today)?|(?:what|which) apps did i use(?: most)?(?: today)?")) return new Act("usage");
        if (f("stop (?:counting|tracking) (?:my )?(?:app|screen) time")) return new Act("usage", "off");
        if (f("talk to me|(?:answer|reply|speak)(?: to me)? (?:out loud|aloud)|(?:turn on |start )(?:your voice|talking|speaking)")) return new Act("talk", "on");
        if (f("(?:stop|turn off) (?:talking|speaking|your voice|reading)|be quiet|shut up")) return new Act("talk", "off");
        if (f("read (?:that|it|this)(?: out)?(?: loud| aloud| to me| again)*|say (?:that|it) (?:again|out loud)")) return new Act("again");
        if (f("(start|stop) listening(?: (?:for|to) .+)?|turn (on|off) (?:hey sarathi|the wake word)")) return new Act("wake", g(1).ToLower() == "start" || g(2).ToLower() == "on" ? "on" : "off");
        return null;
    }

    // --- memory
    public static bool IsSecret(string s) { return Regex.IsMatch(s, @"\b(?:password|passcode|passphrase|pin|otp|cvv|(?:secret|api|private|recovery) (?:key|phrase|code)|(?:card|aadhaar|passport|account|social security) (?:number|no))\b|(?:\d[ -]?){12,}", O); }
    const string Small = "^(?:remember|tell|again|name|keep|thing|should|would|called|about|most|my|me|we|our|you|your|it|that|this|she|he|her|his)$";
    public static HashSet<string> Keys(string t) { return new HashSet<string>(Web.Words(t.Replace("\u2019", "'")).Where(w => w.Length > 1 && !Regex.IsMatch(w, Small)).Select(w => { foreach (var e in new[] { "ing", "ed", "s" }) if (w.Length > e.Length + 2 && w.EndsWith(e)) return w.Substring(0, w.Length - e.Length); return w; })); }
    /// The thing you told me that answers this question, or null.
    public static string Recall(string q, List<string> all) {
        q = q.Replace("\u2019", "'"); if (!Regex.IsMatch(q, @"^(?:hey |sarathi,? |do you (?:remember|know) |tell me |can you tell me )*(?:what|what's|whats|where|where's|when|when's|who|who's|which|how|do i|did i|am i|is my|are my)\b", O) || !Regex.IsMatch(q, @"\b(?:i|my|me|mine|we|our)\b|'s \w+", O)) return null;
        var k = Keys(q); if (k.Count == 0) return null; var b = all.Select(x => new { x, n = Keys(x).Count(k.Contains) / (double)k.Count }).OrderByDescending(x => x.n).FirstOrDefault(); return b != null && b.n >= 0.6 ? b.x : null;
    }
    static List<string> Matching(string x, List<string> all) { var k = Keys(x); return k.Count == 0 ? new List<string>() : all.Where(a => k.IsSubsetOf(Keys(a))).ToList(); }

    // --- the quick ones
    /// Carries out a step from this file. Null means it belongs somewhere else.
    public static string Do(Act a, Life life) {
        var S = life.S; string x = a.Text;
        switch (a.Skill) {
            case "remember": if (IsSecret(x)) return "I don't keep passwords, codes or card numbers. A password app is safer."; S.Memories.RemoveAll(m => m.ToLower() == x.ToLower()); S.Memories.Add(x); if (S.Memories.Count > 200) S.Memories.RemoveAt(0); life.Save(); return "I'll remember: " + x + ".";
            case "recall": return S.Memories.Count == 0 ? "Nothing yet. Tell me something, like: remember that I parked on level 3" : string.Join("\n", S.Memories.Skip(Math.Max(0, S.Memories.Count - 20)).Select(m => "\u2022 " + m));
            case "forget": { if (x == "") { S.Memories.Clear(); life.Save(); return "Forgotten. I remember nothing you told me."; } var m = Matching(x, S.Memories); if (m.Count == 0) return "I don't remember anything about " + x + "."; S.Memories.RemoveAll(m.Contains); life.Save(); return "Forgotten: " + string.Join("; ", m) + "."; }
            case "routine": { int i = x.IndexOf(": "); string n = x.Substring(0, i), steps = x.Substring(i + 2); if (Rules.Parse(n) != null) return "\"" + n + "\" already means something to me. Pick another name."; S.Routines[n] = steps; life.Save(); return "Got it. When you say \"" + n + "\", I'll do this: " + steps + "."; }
            case "routines": return S.Routines.Count == 0 ? "None yet. Try: when I say movie time, volume 40 and open Netflix" : string.Join("\n", S.Routines.OrderBy(r => r.Key).Select(r => "\u2022 " + r.Key + ": " + r.Value));
            case "unroutine": if (!S.Routines.Remove(x)) return "You don't have a routine called \"" + x + "\"."; life.Save(); return "Removed the \"" + x + "\" routine.";
            case "diaryadd": Process.Start(new ProcessStartInfo(Post.NewEvent(x)) { UseShellExecute = true }); return "I filled it in on Google Calendar. Check it, then press Save there.";
            case "city": S.City = x; life.Save(); return "Got it, you live in " + x + ".";
            case "usage": if (x == "off") { S.CountApps = false; S.Apps.Clear(); life.Save(); return "Stopped, and cleared what I had counted."; } if (!S.CountApps) { S.CountApps = true; life.Save(); return "I've started counting now. Ask again later. It stays on this PC, and \"stop tracking app time\" turns it off."; }
                { Dictionary<string, int> d; string r = S.Apps.TryGetValue(Today, out d) ? ShowTime(d) : ""; return r == "" ? "Nothing over a minute yet today." : r; }
            case "talk": S.Talks = x == "on"; life.Save(); if (!S.Talks) Voice.Stop(); return S.Talks ? "I'll answer out loud. Say stop talking to end it." : "OK, I'll be quiet.";
            default: return null;
        }
    }

    // --- app time: off until you ask, kept only on this PC, and only for a week
    static string Today { get { return DateTime.Now.ToString("yyyy-MM-dd"); } } static int ticks;
    [StructLayout(LayoutKind.Sequential)] struct Last { public uint Size, Time; } [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref Last l);
    public static void Tick(Life life) {
        if (!life.S.CountApps) return; var l = new Last { Size = 8 }; if (GetLastInputInfo(ref l) && unchecked((uint)Environment.TickCount - l.Time) > 120000) return;
        var w = Pc.GetForegroundWindow(); string n = App(w); if (n == "") return; Dictionary<string, int> d; if (!life.S.Apps.TryGetValue(Today, out d)) { life.S.Apps[Today] = d = new Dictionary<string, int>(); foreach (var k in life.S.Apps.Keys.OrderBy(k => k).Take(Math.Max(0, life.S.Apps.Count - 7)).ToList()) life.S.Apps.Remove(k); }
        int s; d.TryGetValue(n, out s); d[n] = s + 1; if (++ticks % 60 == 0) life.Save();
    }
    public static string App(IntPtr w) { if (w == IntPtr.Zero) return ""; uint pid; Pc.GetWindowThreadProcessId(w, out pid); try { using (var p = Process.GetProcessById((int)pid)) { string n = p.ProcessName; if (n == "ApplicationFrameHost") return Pilot.Name(w); if (n == "LockApp") return ""; try { string d = p.MainModule.FileVersionInfo.FileDescription; return string.IsNullOrWhiteSpace(d) ? n : d; } catch (Exception) { return n; } } } catch (Exception) { return ""; } }
    public static string ShowTime(Dictionary<string, int> d) {
        Func<int, string> t = s => s >= 3600 ? s / 3600 + " h " + s % 3600 / 60 + " min" : s / 60 + " min"; var l = d.Where(x => x.Value >= 60).OrderByDescending(x => x.Value).ToList();
        return l.Count == 0 ? "" : "Today: " + t(l.Sum(x => x.Value)) + " in all.\n" + string.Join("\n", l.Take(6).Select(x => "\u2022 " + x.Key + ": " + t(x.Value)));
    }

    // --- the ones that take a moment. Run away from the window's own thread.
    public static bool Slow(Act a, Life life) { return a.Skill == "draw" || a.Skill == "knack" || a.Skill == "diary" || a.Skill == "mail" || a.Skill == "brief" || a.Skill == "clip" || a.Skill == "clipsum" || a.Skill == "screen" || a.Skill == "look" || a.Skill == "status" || a.Skill == "weather" && life.S.Web; }
    /// What's needed from the window's own thread, before the work starts.
    public static string Clip() {
        try { var d = Clipboard.GetDataObject(); if (d != null && (d.GetDataPresent("ExcludeClipboardContentFromMonitorProcessing") || d.GetDataPresent("Clipboard Viewer Ignore"))) return null; return Clipboard.ContainsText() ? Clipboard.GetText().Trim() : ""; } catch (ExternalException) { return ""; }
    }
    static string Cut(string s, int n) { return s.Length > n ? s.Substring(0, n) + "\u2026" : s; }
    static string Help(string job, string title, string words) { if (!Ai.Ready) return null; try { return Ai.Ask(job, s => { }, new List<Note> { new Note { Title = title, Text = Cut(words, 3500) } }); } catch (Exception) { return null; } }
    public static string Work(Act a, Life life, string clip) {
        if (a.Skill == "knack") return Knack.Do(a.Text);
        if (a.Skill == "draw") { Desk.Aside(true); Draw.Hide(true); try { return Draw.Do(a.Text, Draw.Say); } finally { Draw.Hide(false); } }
        string x = a.Text; var S = life.S;
        switch (a.Skill) {
            case "weather": { string p = x == "" ? S.City : x; return p == "" ? "Which city? Tell me once, like: I live in Kochi" : Sky(p); }
            case "diary": case "mail": return Post.Work(a, (job, words) => Help(job, "Email", words));
            case "brief": {
                var o = new List<string> { "It's " + DateTime.Now.ToString("dddd, d MMMM", CultureInfo.InvariantCulture) + "." }; if (S.Web) o.Add(S.City == "" ? "For the weather, tell me your city once, like: I live in Kochi" : Sky(S.City));
                if (Post.HasCalendar) o.Add(Post.Work(new Act("diary", "list today"), null)); if (Post.HasGmail) o.Add(Post.Work(new Act("mail", "unread"), null).Split('\n')[0]);
                o.AddRange(S.Reminders.ToArray().Where(r => r.At.Date == DateTime.Today).OrderBy(r => r.At).Select(r => "\u23F0 " + r.Text + ", at " + r.At.ToString("h:mm tt"))); var t = S.Todos.ToArray().Where(k => !k.Done).Select(k => k.Text).ToList();
                o.Add(t.Count == 0 ? "Nothing on your to-do list." : "To do: " + string.Join(", ", t.Take(5)) + (t.Count > 5 ? ", and " + (t.Count - 5) + " more" : "") + ".");
                if (S.Web) try { var n = Web.Headlines(new List<string>()); if (n.Count > 0) o.Add("In the news:\n" + string.Join("\n", n.Take(3).Select(k => "\u2022 " + k.Text))); } catch (Exception) { }
                return string.Join("\n", o); }
            case "clip": case "clipsum":
                if (clip == null) return "That was copied from a password app, so I won't read it."; if (clip == "") return "There are no words on your clipboard."; if (a.Skill == "clip") return "You copied: " + Cut(clip, 600);
                return Help(x, "Clipboard", clip) ?? (Ai.Ready ? "My AI couldn't do that one. Try again in a moment." : "I need my offline AI for that. Open the AI tab to get it.");
            case "screen": {
                var w = Pilot.Windows().FirstOrDefault(); if (w == IntPtr.Zero) return "I can't see a window to read."; string app = App(w), title = Pilot.Name(w); var why = PilotRules.Blocked(new Scr { App = app + " " + title, Title = title, Things = new List<Thing>() }); if (why != null && why.Contains("password")) return why;
                string words; try { using (var b = Picture(w)) words = Read(b); } catch (Exception e) { return "I couldn't read that window. " + e.Message; }
                if (words == "") return "I'm looking at " + title + ", but there are no words in it I can read. With the online brain on, say: look at my screen";
                return Help("What is this window, and what matters in it?", title, words) ?? "In " + title + " I can read:\n" + Cut(words, 500); }
            case "look": {
                byte[] shot; try { shot = Photo(); } catch (UnauthorizedAccessException) { return "Windows doesn't let me use the camera. Open Settings, Privacy & security, Camera, and switch on desktop apps, then ask me again."; } catch (Exception) { return "I couldn't use a camera on this PC."; }
                string said; try { said = Ocr(shot); } catch (Exception e) { return "I couldn't read the photo. " + e.Message; }
                return said == "" ? "I took a look, but there were no words I could read. On Windows I can only read with the camera, not recognise things." : "I can read:\n" + Cut(said, 700); }
            default: return Status();
        }
    }

    // --- weather, from Open-Meteo. Only the place's name is sent.
    static object In(object d, string k) { object v; return d is Dictionary<string, object> && ((Dictionary<string, object>)d).TryGetValue(k, out v) ? v : null; }
    static double Num(object o) { return o == null ? 0 : Convert.ToDouble(o, CultureInfo.InvariantCulture); }
    static object At(object l, int i) { var a = l as System.Collections.ArrayList; return a != null && a.Count > i ? a[i] : null; }
    static string Cloud(int c) { return c == 0 ? "clear" : c <= 2 && c > 0 ? "partly cloudy" : c == 3 ? "cloudy" : c == 45 || c == 48 ? "foggy" : c >= 51 && c <= 57 ? "drizzle" : c == 61 || c == 80 ? "light rain" : c == 63 || c == 66 || c == 81 ? "rain" : c == 65 || c == 67 || c == 82 ? "heavy rain" : c >= 71 && c <= 77 || c == 85 || c == 86 ? "snow" : c >= 95 ? "thunderstorms" : "mixed"; }
    /// The place you most likely mean: in your own country first, then the biggest.
    public static Dictionary<string, object> Pick(System.Collections.IEnumerable all, string hint, string home) {
        var r = all.Cast<Dictionary<string, object>>().ToList(); var near = r.Where(x => hint != "" && new[] { "country", "admin1", "country_code" }.Any(k => ((In(x, k) as string) ?? "").ToLower() == hint.ToLower())).ToList();
        return (near.Count > 0 ? near : r).OrderByDescending(x => (Num(In(x, "population")) + 1) * ((In(x, "country_code") as string) == home ? 20 : 1)).FirstOrDefault();
    }
    public static string Forecast(string place, object d) {
        object c = In(d, "current"), y = In(d, "daily"); if (c == null || At(In(y, "weather_code"), 1) == null) return "The weather service sent something I couldn't read."; Func<double, int> r = n => (int)Math.Round(n, MidpointRounding.AwayFromZero);
        Func<int, string> day = i => r(Num(At(In(y, "temperature_2m_min"), i))) + "\u2013" + r(Num(At(In(y, "temperature_2m_max"), i))) + "\u00b0, " + Cloud((int)Num(At(In(y, "weather_code"), i))) + ", " + Num(At(In(y, "precipitation_probability_max"), i)) + "% chance of rain";
        return place + ": " + r(Num(In(c, "temperature_2m"))) + "\u00b0 and " + Cloud((int)Num(In(c, "weather_code"))) + " now. Today " + day(0) + ". Tomorrow " + day(1) + ".";
    }
    static string Sky(string place) {
        try {
            var p = place.Split(',').Select(k => k.Trim()).ToArray(); var g = Web.Json("https://geocoding-api.open-meteo.com/v1/search", new Dictionary<string, string> { { "name", p[0] }, { "count", "10" }, { "language", "en" } }, null);
            string home = ""; try { home = RegionInfo.CurrentRegion.TwoLetterISORegionName; } catch (ArgumentException) { } var x = In(g, "results") == null ? null : Pick((System.Collections.IEnumerable)In(g, "results"), p.Length > 1 ? p[1] : "", home); if (x == null) return "I couldn't find a place called \"" + place + "\".";
            var d = Web.Json("https://api.open-meteo.com/v1/forecast", new Dictionary<string, string> { { "latitude", Num(In(x, "latitude")).ToString(CultureInfo.InvariantCulture) }, { "longitude", Num(In(x, "longitude")).ToString(CultureInfo.InvariantCulture) }, { "current", "temperature_2m,weather_code" }, { "daily", "temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code" }, { "timezone", "auto" }, { "forecast_days", "2" } }, null);
            return Forecast(In(x, "name") + ", " + In(x, "country"), d);
        } catch (Exception) { return "I couldn't get the weather just now. Check your internet connection."; }
    }

    // --- the screen. The picture is only ever in memory and never leaves this PC.
    [StructLayout(LayoutKind.Sequential)] struct Box { public int L, T, R, B; } [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr w, out Box b); [DllImport("user32.dll")] static extern bool PrintWindow(IntPtr w, IntPtr dc, uint how);
    public static Bitmap Picture(IntPtr w) { Box r; GetWindowRect(w, out r); var b = new Bitmap(Math.Max(40, Math.Min(5000, r.R - r.L)), Math.Max(40, Math.Min(5000, r.B - r.T))); using (var g = Graphics.FromImage(b)) { var dc = g.GetHdc(); try { PrintWindow(w, dc, 2); } finally { g.ReleaseHdc(dc); } } return b; }
    /// A picture of a window, small enough to send. Kept in memory only.
    public static byte[] Shrunk(IntPtr w) {
        using (var b = Picture(w)) { float k = Math.Min(1f, 1400f / Math.Max(b.Width, b.Height)); using (var c = new Bitmap(Math.Max(1, (int)(b.Width * k)), Math.Max(1, (int)(b.Height * k)))) { using (var g = Graphics.FromImage(c)) { g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic; g.DrawImage(b, 0, 0, c.Width, c.Height); } using (var s = new MemoryStream()) { c.Save(s, ImageFormat.Jpeg); return s.ToArray(); } } }
    }
    public static string Read(Bitmap b) { using (var s = new MemoryStream()) { b.Save(s, ImageFormat.Png); return Ocr(s.ToArray()); } }
    /// Waits for one of Windows' own background jobs.
    static T Done<T>(Windows.Foundation.IAsyncOperation<T> o) { var t = Stopwatch.StartNew(); while (o.Status == Windows.Foundation.AsyncStatus.Started) { if (t.ElapsedMilliseconds > 15000) { o.Cancel(); throw new Exception("It took too long."); } Thread.Sleep(5); } return o.GetResults(); }
    static void Done(Windows.Foundation.IAsyncAction o) { var t = Stopwatch.StartNew(); while (o.Status == Windows.Foundation.AsyncStatus.Started) { if (t.ElapsedMilliseconds > 15000) { o.Cancel(); throw new Exception("It took too long."); } Thread.Sleep(5); } o.GetResults(); }
    /// One photo from the camera, only ever in memory. The camera needs about a second to get used to the light.
    static byte[] Photo() {
        using (var c = new Windows.Media.Capture.MediaCapture()) {
            Done(c.InitializeAsync(new Windows.Media.Capture.MediaCaptureInitializationSettings { StreamingCaptureMode = Windows.Media.Capture.StreamingCaptureMode.Video })); Thread.Sleep(1200);
            using (var s = new Windows.Storage.Streams.InMemoryRandomAccessStream()) {
                Done(c.CapturePhotoToStreamAsync(Windows.Media.MediaProperties.ImageEncodingProperties.CreateJpeg(), s)); var b = new byte[s.Size];
                using (var r = new Windows.Storage.Streams.DataReader(s.GetInputStreamAt(0))) { Done((Windows.Foundation.IAsyncOperation<uint>)r.LoadAsync((uint)s.Size)); r.ReadBytes(b); } return b;
            }
        }
    }
    static string Ocr(byte[] png) { return string.Join("\n", Lines(png).Select(l => string.Join(" ", l.Select(w => w.Text)))); }
    public static List<List<Sight.Words>> Lines(Bitmap b) { using (var s = new MemoryStream()) { b.Save(s, ImageFormat.Png); return Lines(s.ToArray()); } }
    public static List<List<Sight.Words>> Lines(byte[] png) {
        var e = Windows.Media.Ocr.OcrEngine.TryCreateFromUserProfileLanguages(); if (e == null) throw new Exception("Windows has no text reader for your language.");
        using (var s = new Windows.Storage.Streams.InMemoryRandomAccessStream()) {
            using (var w = new Windows.Storage.Streams.DataWriter(s.GetOutputStreamAt(0))) { w.WriteBytes(png); Done((Windows.Foundation.IAsyncOperation<uint>)w.StoreAsync()); }
            var d = Done(Windows.Graphics.Imaging.BitmapDecoder.CreateAsync(s));
            using (var b = Done(d.GetSoftwareBitmapAsync(Windows.Graphics.Imaging.BitmapPixelFormat.Bgra8, Windows.Graphics.Imaging.BitmapAlphaMode.Premultiplied))) return Done(e.RecognizeAsync(b)).Lines.Select(l => l.Words.Select(w => new Sight.Words { Text = w.Text, Box = new RectangleF((float)w.BoundingRect.X, (float)w.BoundingRect.Y, (float)w.BoundingRect.Width, (float)w.BoundingRect.Height) }).ToList()).ToList();
        }
    }

    // --- this PC
    public static string Status() {
        double free = 0, all = 1; int cpu = -1; try { using (var q = new ManagementObjectSearcher("SELECT FreePhysicalMemory,TotalVisibleMemorySize FROM Win32_OperatingSystem")) foreach (ManagementObject m in q.Get()) { free = Convert.ToDouble(m["FreePhysicalMemory"]); all = Convert.ToDouble(m["TotalVisibleMemorySize"]); } using (var q = new ManagementObjectSearcher("SELECT LoadPercentage FROM Win32_Processor")) foreach (ManagementObject m in q.Get()) cpu = Convert.ToInt32(m["LoadPercentage"] ?? 0); } catch (ManagementException) { }
        var apps = new Dictionary<string, double>(); foreach (var p in Process.GetProcesses()) using (p) { if (Regex.IsMatch(p.ProcessName, "^(?:svchost|System|Memory Compression|Registry|Idle)$")) continue; double v; apps.TryGetValue(p.ProcessName, out v); try { apps[p.ProcessName] = v + p.WorkingSet64 / 1073741824.0; } catch (Exception) { } }
        var c = new DriveInfo(Path.GetPathRoot(Environment.SystemDirectory)); long gb = c.AvailableFreeSpace / 1000000000;
        return "Memory " + Math.Round((1 - free / all) * 100) + "% used, " + (cpu < 0 ? "" : "processor " + cpu + "% busy, ") + gb + " GB of disk space free" + (gb < 15 ? ", which is getting low" : "") + ".\nUsing the most memory: " + string.Join(", ", apps.OrderByDescending(k => k.Value).Take(4).Select(k => k.Key + " " + k.Value.ToString("0.0", CultureInfo.InvariantCulture) + " GB")) + ".";
    }
}

/// The simpler listener, for when the voice hasn't been downloaded. It knows the name and nothing else, and it works without the internet.
public class Ear : IDisposable {
    readonly SpeechRecognitionEngine e; public Action Woke = () => { }; public Action<string> Heard = x => { };
    const double Sure = 0.66, Alone = 0.65;
    public Ear(string wave = null) {
        var i = SpeechRecognitionEngine.InstalledRecognizers().FirstOrDefault(r => r.Culture.TwoLetterISOLanguageName == "en"); if (i == null) throw new Exception("Windows has no English speech reader. Add English under Settings, Time & language, Speech.");
        e = new SpeechRecognitionEngine(i); var b = new GrammarBuilder(new Choices("hey", "hi", "okay")) { Culture = i.Culture }; b.Append(new Choices("sarathi", "sah ruh thee", "sa rathy")); e.LoadGrammar(new Grammar(b));
        // The name on its own has to be heard more clearly, and nothing else may be said just before it.
        e.LoadGrammar(new Grammar(new GrammarBuilder(new Choices("sarathi", "sah ruh thee")) { Culture = i.Culture }) { Name = "bare" });
        e.LoadGrammar(new Grammar(new GrammarBuilder(new Choices("sarah", "saturday", "sorry", "strategy", "surely", "so are they", "sir", "certainly", "sarcastic", "there are three", "sir are the", "sorry the")) { Culture = i.Culture }) { Name = "other" });
        // Things that sound a little like it, so those don't wake me.
        var other = new GrammarBuilder(new Choices("hey", "hi", "okay")) { Culture = i.Culture }; other.Append(new Choices("sarah", "siri", "sorry", "there", "everybody", "sir", "so", "are you there", "sarah thinks", "saturday")); other.Append(new GrammarBuilder(new Choices("how", "play", "about", "what", "is", "that")) , 0, 1); other.AppendWildcard(); e.LoadGrammar(new Grammar(other) { Name = "other" });
        e.SpeechRecognized += (s, a) => { Heard(a.Result.Grammar.Name + " " + a.Result.Text + " " + a.Result.Confidence.ToString("0.00")); if (a.Result.Grammar.Name != "other" && a.Result.Confidence >= (a.Result.Grammar.Name == "bare" ? Alone : Sure) && !Voice.Talking) Woke(); };
        if (wave != null) e.SetInputToWaveFile(wave); else e.SetInputToDefaultAudioDevice();
    }
    public void Start() { e.RecognizeAsync(RecognizeMode.Multiple); }
    /// For the tests: listens to a sound file until it ends.
    public void Finish() { var done = new ManualResetEvent(false); e.RecognizeCompleted += delegate { done.Set(); }; Start(); done.WaitOne(20000); }
    public void Dispose() { try { e.RecognizeAsyncCancel(); } catch (Exception) { } e.Dispose(); }
    [DllImport("user32.dll")] static extern void keybd_event(byte k, byte s, uint f, UIntPtr x);
    /// Windows' own voice typing, the same as pressing Windows and H.
    public static void VoiceTyping() { keybd_event(0x5B, 0, 0, UIntPtr.Zero); keybd_event(0x48, 0, 0, UIntPtr.Zero); keybd_event(0x48, 0, 2, UIntPtr.Zero); keybd_event(0x5B, 0, 2, UIntPtr.Zero); }
}
}
