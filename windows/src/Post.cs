using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Security.Authentication;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace Sarathi {
/// Your calendar and Gmail. Both are read only, and off until you add them. Passwords and links are kept encrypted for your Windows account.
/// The Mac version of this is app/Post.swift, and tests/calendar.txt checks that both give the same answers.
public static class Post {
    const RegexOptions O = RegexOptions.IgnoreCase | RegexOptions.CultureInvariant;
    static readonly CultureInfo En = CultureInfo.InvariantCulture;
    static readonly string[] Days = { "sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday" };

    // --- understanding
    public static Act Parse(string raw) {
        string t = raw.Replace("\u2019", "'"), day = "(?: ?(?:on|for|this)? ?(today|tonight|tomorrow|week|monday|tuesday|wednesday|thursday|friday|saturday|sunday))?", thing = "(?:meetings?|events?|class(?:es)?|appointments?|calls?|lessons?|lectures?)", mail = "(?:e-?mails?|gmails?)";
        Match m = null; Func<string, bool> f = p => (m = Regex.Match(t, "^(?:" + p + ")$", O)).Success; Func<int, string> g = i => m.Groups[i].Value; Func<string, string> d = s => { s = s.ToLower(); return s == "" || s == "tonight" ? "today" : s; };
        if (f("(?:when(?:'s| is)|what(?:'s| is)|what time(?:'s| is)) (?:my |the )?first " + thing + day)) return new Act("diary", "first " + d(g(1)));
        if (f("(?:when(?:'s| is)|what(?:'s| is)|what time(?:'s| is)) (?:my |the )?next (?:" + thing + "|thing)(?: on my calendar)?|what(?:'s| is) next on my (?:calendar|schedule)")) return new Act("diary", "next");
        if (f("am i (free|busy)" + day + @"(?: at (\d{1,2})(?::(\d\d))? ?(am|pm)?)?")) {
            int h; if (!int.TryParse(g(3), out h)) return new Act("diary", "list " + d(g(2))); if (h > 23) return null; string z = g(5).ToLower(); if (z == "pm" && h < 12) h += 12; else if (z == "am" && h == 12) h = 0; else if (z == "" && h < 7) h += 12;
            return new Act("diary", "free " + d(g(2)) + " " + h + ":" + (g(4) == "" ? "00" : g(4)));
        }
        if (f("(?:what(?:'s| is)|show(?: me)?|check|read)(?: (?:on|in))? (?:my )?(?:calendar|schedule|agenda|meetings)" + day + "|(?:what|which) " + thing + " do i have(?: on)?" + day + "|(?:what|do) (?:do )?i have (?:any(?:thing)?|a|an)? ?(?:" + thing + ")?(?: ?(?:on|in) my (?:calendar|schedule|agenda))?(?: on)?" + day)) {
            string w = g(1) + g(2) + g(3); if (w == "" && !Regex.IsMatch(t, "calendar|schedule|agenda|" + thing, O)) return null; return new Act("diary", "list " + d(w));
        }
        if (f(@"(?:add|put|schedule|create)(?: an?| the)? (?:event |new event )?(.+?) (?:to|on|in|into) my (?:google )?(?:calendar|schedule)\b ?(.*)")) return new Act("diaryadd", (g(1) + " " + g(2)).Trim());
        if (f(@"schedule (?:an? )?((?:meeting|call|class|appointment|event|lesson)\b.*)")) return new Act("diaryadd", g(1));
        if (!Regex.IsMatch(t, "^(?:read|show) .*latest " + mail + "$", O) && f("(?:do i have |have i got |are there |check (?:for )?|show (?:me )?|read (?:me )?|how many )?(?:any |my |the )?(?:new |unread |latest )(?:" + mail + "|mail)(?: do i have)?|(?:do i have |any )(?:any )?(?:" + mail + "|mail)|check my (?:" + mail + "|mail|inbox)|what(?:'s| is) in my (?:inbox|" + mail + "|mail)")) return new Act("mail", "unread");
        if (f("(?:read|open|show|summari[sz]e)(?: me)? (?:my |the )?(?:latest|last|newest|most recent) (?:e-?mail|mail)(?: from (.+))?|what did (.+) (?:e-?mail|mail)(?: me)?(?: about)?|what does (.+?)'s (?:e-?mail|mail) say")) return new Act("mail", ("read " + g(1) + g(2) + g(3)).Trim());
        if (f("(?:do i have |have i got |did i get |is there |are there |show (?:me )?|find (?:me )?|check for )?(?:any |an? |the |my )?(?:new |unread |recent )?(?:" + mail + "|mail) (from|about) (.+)")) return new Act("mail", g(1).ToLower() + " " + Regex.Replace(g(2), "^(?:the|my|an?) ", ""));
        return null;
    }

    // --- the calendar
    public class Event { public string Title, Place; public DateTime Start, End; public bool AllDay; }   // in UTC
    class Raw { public Dictionary<string, KeyValuePair<string, string>> One = new Dictionary<string, KeyValuePair<string, string>>(); public List<KeyValuePair<string, string>> Skip = new List<KeyValuePair<string, string>>(); public string Get(string k) { KeyValuePair<string, string> v; return One.TryGetValue(k, out v) ? v.Value : null; } }
    class Shift { public DateTime Start; public TimeSpan To; public int Month, Nth, Day; }
    class When { public DateTime Local; public string Zone; public bool Day; }

    /// Windows doesn't know names like Asia/Kolkata, but the calendar file describes each one it uses.
    class Zones {
        public Dictionary<string, List<Shift>> All = new Dictionary<string, List<Shift>>(StringComparer.OrdinalIgnoreCase); public TimeZoneInfo Here;
        static DateTime? In(Shift s, int y) {
            if (s.Month == 0) return s.Start.Year <= y ? s.Start : (DateTime?)null; if (y < s.Start.Year) return null; var a = new DateTime(y, s.Month, 1); int n = DateTime.DaysInMonth(y, s.Month), one = 1 + (s.Day - (int)a.DayOfWeek + 7) % 7, d;
            if (s.Nth > 0) d = one + (s.Nth - 1) * 7; else { d = one; while (d + 7 <= n) d += 7; d += (s.Nth + 1) * 7; } return d < 1 || d > n ? (DateTime?)null : a.AddDays(d - 1).Add(s.Start.TimeOfDay);
        }
        public DateTime Utc(DateTime local, string zone) {
            if (zone == "UTC") return DateTime.SpecifyKind(local, DateTimeKind.Utc); List<Shift> l;
            if (zone == null || !All.TryGetValue(zone, out l) || l.Count == 0) { local = DateTime.SpecifyKind(local, DateTimeKind.Unspecified); if (Here.IsInvalidTime(local)) local = local.AddHours(1); return TimeZoneInfo.ConvertTimeToUtc(local, Here); }
            Shift best = null; DateTime at = DateTime.MinValue; foreach (var s in l) foreach (int y in new[] { local.Year, local.Year - 1 }) { var x = In(s, y); if (x != null && x <= local && x >= at) { at = x.Value; best = s; } }
            return DateTime.SpecifyKind(local - (best ?? l[0]).To, DateTimeKind.Utc);
        }
    }
    static readonly string[] Codes = { "SU", "MO", "TU", "WE", "TH", "FR", "SA" };
    static When Read(string tag, string v) {
        string n = new string(v.Where(c => c >= '0' && c <= '9').ToArray()); if (n.Length < 8) return null; bool day = n.Length < 14; DateTime d; if (!DateTime.TryParseExact(day ? n.Substring(0, 8) : n.Substring(0, 12), day ? "yyyyMMdd" : "yyyyMMddHHmm", En, DateTimeStyles.None, out d)) return null;
        var z = Regex.Match(tag, "TZID=\"?([^;\"]+)", O); return new When { Local = d, Day = day, Zone = v.EndsWith("Z") ? "UTC" : day || !z.Success ? null : z.Groups[1].Value };
    }
    static string Text(string s) { return (s ?? "").Replace("\\n", " ").Replace("\\N", " ").Replace("\\,", ",").Replace("\\;", ";").Replace("\\\\", "\\").Trim(); }
    static Dictionary<string, string> Rule(string r) { var o = new Dictionary<string, string>(); foreach (var x in r.ToUpper().Split(';')) { int i = x.IndexOf('='); if (i > 0) o[x.Substring(0, i)] = x.Substring(i + 1); } return o; }

    /// Reads a calendar file and works out what happens between two moments (in UTC), repeats included.
    public static List<Event> Events(string ics, DateTime from, DateTime to, TimeZoneInfo here) {
        var all = new List<Raw>(); Raw now = null; int deep = 0; var zones = new Zones { Here = here }; string tz = null; Shift sh = null;
        foreach (var l in ics.Replace("\r\n", "\n").Replace("\n ", "").Replace("\n\t", "").Split('\n')) {
            if (l == "BEGIN:VEVENT") { now = new Raw(); deep = 0; continue; } if (l == "END:VEVENT") { if (now != null) all.Add(now); now = null; continue; }
            if (now == null) {
                if (l.StartsWith("TZID:")) zones.All[tz = l.Substring(5)] = new List<Shift>(); else if (l == "BEGIN:STANDARD" || l == "BEGIN:DAYLIGHT") sh = new Shift(); else if (l == "END:STANDARD" || l == "END:DAYLIGHT") { if (tz != null && sh != null) zones.All[tz].Add(sh); sh = null; }
                else if (sh != null && l.StartsWith("DTSTART")) { var w = Read("", l.Substring(l.IndexOf(':') + 1)); if (w != null) sh.Start = w.Local; } else if (sh != null && l.StartsWith("TZOFFSETTO:")) { var x = Regex.Match(l, @"([+-])(\d\d)(\d\d)"); if (x.Success) sh.To = TimeSpan.FromMinutes((x.Groups[1].Value == "-" ? -1 : 1) * (int.Parse(x.Groups[2].Value) * 60 + int.Parse(x.Groups[3].Value))); }
                else if (sh != null && l.StartsWith("RRULE:")) { var p = Rule(l.Substring(6)); string b, mo; if (p.TryGetValue("BYDAY", out b) && p.TryGetValue("BYMONTH", out mo)) { var x = Regex.Match(b, @"^(-?\d)?([A-Z]{2})"); sh.Month = int.Parse(mo.Split(',')[0]); sh.Nth = x.Groups[1].Success ? int.Parse(x.Groups[1].Value) : 1; sh.Day = Math.Max(0, Array.IndexOf(Codes, x.Groups[2].Value)); } }
                continue;
            }
            if (l.StartsWith("BEGIN:")) { deep++; continue; } if (l.StartsWith("END:")) { deep--; continue; } if (deep > 0) continue;   // alarms inside an event
            int c = -1; bool q = false; for (int i = 0; i < l.Length; i++) { if (l[i] == '"') q = !q; else if (l[i] == ':' && !q) { c = i; break; } } if (c < 0) continue;
            string head = l.Substring(0, c), v = l.Substring(c + 1), k = head.Split(';')[0].ToUpper(), tag = head.Substring(k.Length);
            if (k == "EXDATE") foreach (var d in v.Split(',')) now.Skip.Add(new KeyValuePair<string, string>(tag, d)); else if (!now.One.ContainsKey(k)) now.One[k] = new KeyValuePair<string, string>(tag, v);
        }
        Func<string, string, DateTime?> utc = (a, b) => { var w = Read(a, b); return w == null ? (DateTime?)null : zones.Utc(w.Local, w.Zone); };
        var moved = new HashSet<string>(); foreach (var r in all) if (r.Get("RECURRENCE-ID") != null) { var x = r.One["RECURRENCE-ID"]; var d = utc(x.Key, x.Value); if (d != null) moved.Add(r.Get("UID") + "|" + d.Value.Ticks); }
        var res = new List<Event>();
        foreach (var r in all) {
            if (r.Get("DTSTART") == null || r.Get("STATUS") == "CANCELLED") continue; var ds = r.One["DTSTART"]; var s = Read(ds.Key, ds.Value); if (s == null) continue; var su = zones.Utc(s.Local, s.Zone);
            var lng = s.Day ? TimeSpan.FromDays(1) : TimeSpan.Zero; if (r.Get("DTEND") != null) { var e = utc(r.One["DTEND"].Key, r.One["DTEND"].Value); if (e != null && e > su) lng = e.Value - su; }
            else if (r.Get("DURATION") != null) { var p = Regex.Match(r.Get("DURATION"), @"^P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?)?"); Func<int, double> n = i => p.Groups[i].Success ? double.Parse(p.Groups[i].Value, En) : 0; lng = TimeSpan.FromMinutes(n(1) * 10080 + n(2) * 1440 + n(3) * 60 + n(4)); }
            string title = Text(r.Get("SUMMARY")), place = Text(r.Get("LOCATION"));
            Action<DateTime> put = d => { if (d < to && (d + lng > from || d >= from)) res.Add(new Event { Title = title == "" ? "Busy" : title, Start = d, End = d + lng, AllDay = s.Day, Place = place }); };
            if (r.Get("RRULE") == null || r.Get("RECURRENCE-ID") != null) { put(su); continue; }
            var off = new HashSet<DateTime>(r.Skip.Select(x => utc(x.Key, x.Value)).Where(x => x != null).Select(x => x.Value));
            foreach (var d in Repeats(Rule(r.Get("RRULE")), s, zones, from - lng, to)) if (!off.Contains(d) && !moved.Contains(r.Get("UID") + "|" + d.Ticks)) put(d);
        }
        return res.OrderBy(e => e.AllDay).ThenBy(e => e.Start).ThenBy(e => e.Title, StringComparer.Ordinal).ToList();
    }
    /// The moments a repeating event falls on, from its rule.
    static IEnumerable<DateTime> Repeats(Dictionary<string, string> p, When s, Zones zones, DateTime from, DateTime to) {
        Func<string, string> get = k => { string v; return p.TryGetValue(k, out v) ? v : null; }; int n; if (!int.TryParse(get("INTERVAL") ?? "1", out n) || n < 1) n = 1; int most; if (!int.TryParse(get("COUNT") ?? "", out most)) most = -1;
        var last = to; if (get("UNTIL") != null) { var u = Read("", get("UNTIL")); if (u != null) { var x = zones.Utc(u.Day ? u.Local.AddSeconds(86399) : u.Local, u.Zone); if (x < last) last = x; } }
        var by = (get("BYDAY") ?? "").Split(new[] { ',' }, StringSplitOptions.RemoveEmptyEntries).Select(x => { int a; int.TryParse(x.Substring(0, Math.Max(0, x.Length - 2)), out a); return new KeyValuePair<int, int>(a, Array.IndexOf(Codes, x.Length < 2 ? "" : x.Substring(x.Length - 2))); }).Where(x => x.Value >= 0).ToList();
        var first = s.Local.Date; var time = s.Local.TimeOfDay; int count = 0; string freq = get("FREQ");
        Func<int, int, List<DateTime>> month = (y, mo) => {
            if (mo < 1 || mo > 12) return new List<DateTime>(); int size = DateTime.DaysInMonth(y, mo), w = (int)new DateTime(y, mo, 1).DayOfWeek; var l = new List<int>();
            if (get("BYMONTHDAY") != null) foreach (var x in get("BYMONTHDAY").Split(',')) { int a; if (int.TryParse(x, out a)) l.Add(a < 0 ? size + 1 + a : a); } else { }
            if (get("BYMONTHDAY") == null && by.Count > 0) foreach (var b in by) { var same = new List<int>(); for (int i = 1 + (b.Value - w + 7) % 7; i <= size; i += 7) same.Add(i); if (b.Key == 0) l.AddRange(same); else { int i = b.Key > 0 ? b.Key - 1 : same.Count + b.Key; if (i >= 0 && i < same.Count) l.Add(same[i]); } }
            if (get("BYMONTHDAY") == null && by.Count == 0) l.Add(first.Day);
            l = l.Where(x => x >= 1 && x <= size).Distinct().OrderBy(x => x).ToList(); int sp; if (int.TryParse(get("BYSETPOS") ?? "", out sp) && l.Count > 0) { int i = sp > 0 ? sp - 1 : l.Count + sp; l = i >= 0 && i < l.Count ? new List<int> { l[i] } : new List<int>(); }
            return l.Select(x => new DateTime(y, mo, x)).ToList();
        };
        int far = most < 0 ? (int)Math.Max(0, (from - zones.Utc(s.Local, s.Zone)).TotalDays) : 0, k0 = freq == "DAILY" ? Math.Max(0, far / n - 1) : freq == "WEEKLY" ? Math.Max(0, far / 7 / n - 1) : 0;   // no need to walk through years of old repeats
        for (int k = k0; k < k0 + 4000; k++) {
            List<DateTime> set;
            if (freq == "DAILY") { var d = first.AddDays((double)k * n); set = by.Count == 0 || by.Any(b => b.Value == (int)d.DayOfWeek) ? new List<DateTime> { d } : new List<DateTime>(); }
            else if (freq == "WEEKLY") { int st = Array.IndexOf(Codes, get("WKST") ?? "MO"); if (st < 0) st = 1; var a = first.AddDays((double)k * n * 7 - ((int)first.DayOfWeek - st + 7) % 7); set = (by.Count == 0 ? new[] { (int)first.DayOfWeek } : by.Select(b => b.Value)).Select(b => (b - st + 7) % 7).OrderBy(b => b).Select(b => a.AddDays(b)).ToList(); }
            else if (freq == "MONTHLY") { int mo = first.Month - 1 + k * n; set = month(first.Year + mo / 12, mo % 12 + 1); if (first.AddMonths(Math.Max(0, k * n - 1)) > to.AddDays(1)) yield break; }
            else if (freq == "YEARLY") { int y = first.Year + k * n; if (y > to.Year + 1) yield break; set = (get("BYMONTH") ?? first.Month.ToString()).Split(',').Select(int.Parse).OrderBy(x => x).SelectMany(x => month(y, x)).ToList(); }
            else { yield return zones.Utc(s.Local, s.Zone); yield break; }
            foreach (var d in set) { if (d < first) continue; var at = zones.Utc(d + time, s.Zone); count++; if (at > last || most >= 0 && count > most) yield break; if (at >= from) yield return at; }
        }
    }

    public static string Answer(string q, DateTime nowUtc, TimeZoneInfo zone, Func<DateTime, DateTime, List<Event>> get) {
        Func<DateTime, DateTime> local = d => TimeZoneInfo.ConvertTimeFromUtc(d, zone); Func<DateTime, DateTime> utc = d => TimeZoneInfo.ConvertTimeToUtc(DateTime.SpecifyKind(d, DateTimeKind.Unspecified), zone); var now = local(nowUtc); var today = now.Date; int dow = (int)now.DayOfWeek; var w = q.Split(' ');
        Func<DateTime, string> clock = d => local(d).ToString("h:mm tt", En); Func<int, DateTime> add = n => utc(today.AddDays(n)); Func<string, string> big = s => char.ToUpper(s[0]) + s.Substring(1);
        Func<int, string> name = n => n == 0 ? "today" : n == 1 ? "tomorrow" : big(Days[(dow + n) % 7]); Func<Event, string> line = e => (e.AllDay ? e.Title : clock(e.Start) + " " + e.Title) + (e.Place == "" ? "" : " (" + (e.Place.Length > 60 ? e.Place.Substring(0, 60) : e.Place) + ")") + (e.AllDay ? " (all day)" : "");
        if (w[0] == "next") { var e = get(nowUtc, add(30)).Where(x => !x.AllDay && x.Start > nowUtc).OrderBy(x => x.Start).FirstOrDefault(); if (e == null) return "Nothing in the next 30 days."; int n = (local(e.Start).Date - today).Days; return "Next is " + e.Title + ", " + (n < 7 ? (n > 1 ? "on " : "") + name(n) : "on " + local(e.Start).ToString("dddd d MMMM", En)) + " at " + clock(e.Start) + "."; }
        string d1 = w.Length > 1 ? w[1] : "today"; if (d1 == "week") { var o = new List<string>(); for (int n = 0; n < 7; n++) { var e = get(n == 0 ? nowUtc : add(n), add(n + 1)); if (e.Count > 0) o.Add(big(name(n)) + ": " + string.Join("; ", e.Select(line))); } return o.Count == 0 ? "The next 7 days are clear." : string.Join("\n", o); }
        int day = d1 == "tomorrow" ? 1 : Array.IndexOf(Days, d1) < 0 ? 0 : (Array.IndexOf(Days, d1) - dow + 7) % 7; var l = get(day == 0 ? nowUtc : add(day), add(day + 1)); string on = day > 1 ? "on " + name(day) : name(day);
        if (w[0] == "first") { var e = l.FirstOrDefault(x => !x.AllDay); if (e != null) return "Your first one " + on + " is " + e.Title + " at " + clock(e.Start) + "."; return day == 0 ? "Nothing more today. " + Answer("next", nowUtc, zone, get) : "You have nothing " + on + "."; }
        if (w[0] == "free") { var p = (w.Length > 2 ? w[2] : "9:00").Split(':'); var at = utc(today.AddDays(day).AddHours(int.Parse(p[0])).AddMinutes(int.Parse(p[1]))); var e = get(at, at.AddMinutes(30)).FirstOrDefault(x => !x.AllDay); return e != null ? "No, you have " + e.Title + " from " + clock(e.Start) + " to " + clock(e.End) + "." : "Yes, " + name(day) + " at " + clock(at) + " is free."; }
        return l.Count == 0 ? (day == 0 && now.Hour > 11 ? "Nothing more today." : big(name(day)) + " is clear.") : big(name(day)) + ": " + string.Join("; ", l.Select(line)) + ".";
    }

    static string CalendarFile { get { return Path.Combine(Life.Folder, "calendar.bin"); } } static string GmailFile { get { return Path.Combine(Life.Folder, "gmail.bin"); } }
    public static bool HasCalendar { get { return File.Exists(CalendarFile); } } public static bool HasGmail { get { return TestPort > 0 || File.Exists(GmailFile); } }
    static void Keep(string f, string s) { if (s == "") { File.Delete(f); return; } Directory.CreateDirectory(Path.GetDirectoryName(f)); File.WriteAllBytes(f, ProtectedData.Protect(Encoding.UTF8.GetBytes(s), null, DataProtectionScope.CurrentUser)); }
    static string Kept(string f) { return Encoding.UTF8.GetString(ProtectedData.Unprotect(File.ReadAllBytes(f), null, DataProtectionScope.CurrentUser)); }
    static string cache; static DateTime cached;
    /// Why a calendar link won't do, or null once it's saved.
    public static string SaveCalendar(string s) {
        cache = null; s = s.Trim().Replace("webcal://", "https://"); Uri u; if (s != "" && !(Uri.TryCreate(s, UriKind.Absolute, out u) && u.Scheme == "https" && u.AbsolutePath.EndsWith(".ics"))) return "That isn't a calendar link. It starts with https and ends with .ics."; Keep(CalendarFile, s); return null;
    }
    static string Diary(string q) {
        if (!HasCalendar) return "I can't see your calendar yet. Open the Setup tab and add its link under Calendar and Gmail.";
        if (cache == null || (DateTime.UtcNow - cached).TotalMinutes > 10) try {
            ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12; var r = (HttpWebRequest)WebRequest.Create(Kept(CalendarFile)); r.UserAgent = "sarathi"; r.Timeout = r.ReadWriteTimeout = 30000; r.AllowAutoRedirect = false; r.AutomaticDecompression = DecompressionMethods.GZip; string t;
            using (var a = (HttpWebResponse)r.GetResponse()) using (var s = new StreamReader(a.GetResponseStream(), Encoding.UTF8)) t = s.ReadToEnd(); if (!t.Contains("BEGIN:VCALENDAR")) throw new IOException(); cache = t; cached = DateTime.UtcNow;
        } catch (Exception) { return "I couldn't get your calendar. Check your internet connection, or add its link again."; }
        string ics = cache; return Answer(q, DateTime.UtcNow, TimeZoneInfo.Local, (a, b) => Events(ics, a, b, TimeZoneInfo.Local));
    }
    /// Google Calendar's own page with the event filled in. You press Save there.
    public static string NewEvent(string s) {
        string rest; var at = Rules.Time(s, out rest); if (at == null) rest = s; if (rest != "") rest = char.ToUpper(rest[0]) + rest.Substring(1);
        return "https://calendar.google.com/calendar/render?action=TEMPLATE&text=" + Uri.EscapeDataString(rest) + (at == null ? "" : "&dates=" + at.Value.ToString("yyyyMMdd'T'HHmmss", En) + "/" + at.Value.AddHours(1).ToString("yyyyMMdd'T'HHmmss", En));
    }

    // --- Gmail
    public static int TestPort; public class No : Exception { public No(string s) : base(s) { } }
    public class Mail { public string From = "", Subject = "", Text = ""; }
    public static string SaveGmail(string user, string pass) {
        user = user.Trim(); pass = Regex.Replace(pass, @"\s", ""); if (user == "" && pass == "") { Keep(GmailFile, ""); return null; } if (!user.Contains("@")) return "Type your whole Gmail address."; if (pass.Length != 16) return "That isn't an app password. Google's app passwords have 16 letters. Never use your normal password here."; Keep(GmailFile, user + "\n" + pass); return null;
    }
    static string Quote(string s) { return "\"" + new string(s.Where(c => c >= 32 && c < 127).ToArray()).Replace("\\", "\\\\").Replace("\"", "\\\"") + "\""; }
    /// Asks Gmail a question over its mail protocol. The inbox is opened read only, so nothing gets marked, moved or deleted.
    static List<Mail> Mails(string q, bool body, out int count) {
        var who = TestPort > 0 ? new[] { "me@example.org", "abcdabcdabcdabcd" } : Kept(GmailFile).Split('\n'); var res = new List<Mail>();
        using (var c = new TcpClient()) {
            c.ReceiveTimeout = c.SendTimeout = 20000; c.Connect(TestPort > 0 ? "127.0.0.1" : "imap.gmail.com", TestPort > 0 ? TestPort : 993); Stream s = c.GetStream(); if (TestPort == 0) { var z = new SslStream(s); z.AuthenticateAsClient("imap.gmail.com", null, SslProtocols.Tls12, true); s = z; }
            using (var w = new Wire(s)) {
                w.Line(); try { w.Ask("LOGIN " + Quote(who[0]) + " " + Quote(who[1])); } catch (No) { throw new No("Gmail didn't accept that app password. Make a new one and add it again."); }
                w.Ask("EXAMINE INBOX"); var ids = w.Ask("UID SEARCH X-GM-RAW " + Quote(q)).Where(x => x.StartsWith("* SEARCH")).SelectMany(x => x.Split(' ')).Select(x => { int i; return int.TryParse(x, out i) ? i : 0; }).Where(i => i > 0).OrderByDescending(i => i).ToList(); count = ids.Count;
                foreach (int id in ids.Take(body ? 1 : 5)) { var d = w.Ask("UID FETCH " + id + " (BODY.PEEK[" + (body ? "]<0.60000>)" : "HEADER.FIELDS (FROM SUBJECT DATE)])")).FirstOrDefault(x => x.StartsWith("* ") && x.Contains("FETCH")); int n = d == null ? -1 : d.IndexOf("\r\n"); if (n > 0) res.Add(Open(d.Substring(n + 2))); }
                try { w.Ask("LOGOUT"); } catch (Exception) { }
            }
        }
        return res;
    }
    static string Letters(string q, Func<string, string, string> help) {
        if (!HasGmail) return "I can't see your Gmail yet. Open the Setup tab and add it under Calendar and Gmail."; int i = q.IndexOf(' '), n; string k = i < 0 ? q : q.Substring(0, i), x = i < 0 ? "" : q.Substring(i + 1), plain = Regex.Replace(x, "[\"()]", "");
        try {
            if (k == "read") { var l = Mails(x == "" ? "in:inbox" : "from:(" + plain + ")", true, out n); if (l.Count == 0) return x == "" ? "Your inbox is empty." : "I found no email from " + x + "."; var m = l[0]; return "From " + m.From + ": " + m.Subject + "\n" + (m.Text == "" ? "There are no words in it I can read." : help("What does this email say, and what does it ask for?", m.Text) ?? (m.Text.Length > 600 ? m.Text.Substring(0, 600) + "\u2026" : m.Text)); }
            var a = Mails(k == "unread" ? "in:inbox is:unread" : k == "from" ? "from:(" + plain + ") newer_than:1y" : plain + " newer_than:1y", false, out n); if (n == 0) return k == "unread" ? "No unread emails." : "I found no email " + k + " " + x + ".";
            return (k == "unread" ? n + " unread. " : n + " found. ") + (n > a.Count ? "The newest:" : "") + "\n" + string.Join("\n", a.Select(m => "\u2022 " + m.From + ": " + m.Subject));
        } catch (No e) { return e.Message; } catch (Exception) { return "I couldn't reach Gmail. Check your internet connection."; }
    }
    public static string Work(Act a, Func<string, string, string> help) { return a.Skill == "diary" ? Diary(a.Text) : Letters(a.Text, help); }

    /// One connection to Gmail. Each byte is kept as one character until the email's own encoding is known.
    class Wire : IDisposable {
        readonly BufferedStream s; int n, total; static readonly Encoding Raw = Encoding.GetEncoding(28591); public Wire(Stream x) { s = new BufferedStream(x); } public void Dispose() { s.Dispose(); }
        public string Line() {
            var o = new StringBuilder(); while (true) {
                var l = new List<byte>(); int b; while ((b = s.ReadByte()) != 10) { if (b < 0) throw new IOException(); l.Add((byte)b); if (++total > 4000000) throw new No("That email is too big for me to read."); }
                string t = Raw.GetString(l.ToArray()).TrimEnd('\r'); o.Append(t); var m = Regex.Match(t, @"\{(\d{1,7})\}$"); if (!m.Success) return o.ToString(); int size = int.Parse(m.Groups[1].Value), got = 0, k; if (size > 2000000) throw new No("That email is too big for me to read."); var d = new byte[size]; while (got < size) { if ((k = s.Read(d, got, size - got)) == 0) throw new IOException(); got += k; } o.Append("\r\n").Append(Raw.GetString(d));
            }
        }
        public List<string> Ask(string q) { string tag = "a" + ++n + " "; var b = Encoding.ASCII.GetBytes(tag + q + "\r\n"); s.Write(b, 0, b.Length); s.Flush(); var o = new List<string>(); while (true) { string l = Line(); if (l.StartsWith(tag)) { if (l.Substring(tag.Length).StartsWith("OK")) return o; throw new No("Gmail couldn't do that just now."); } o.Add(l); } }
    }

    // --- turning a raw email into the words a person would read
    static byte[] Bytes(string s) { return Encoding.GetEncoding(28591).GetBytes(s); }
    static string As(byte[] b, string set) { try { return Encoding.GetEncoding(set.Trim()).GetString(b); } catch (ArgumentException) { return Encoding.UTF8.GetString(b); } }
    static byte[] B64(string s) { s = Regex.Replace(s, "[^A-Za-z0-9+/=]", ""); try { return Convert.FromBase64String(s.Substring(0, s.Length / 4 * 4)); } catch (FormatException) { return new byte[0]; } }
    static byte[] Quoted(string s, bool header) { return Bytes(Regex.Replace(Regex.Replace(header ? s.Replace('_', ' ') : s, "=\r?\n", ""), "=([0-9A-Fa-f]{2})", m => ((char)Convert.ToInt32(m.Groups[1].Value, 16)).ToString())); }
    static string Word(string s) { return Regex.Replace(Regex.Replace(As(Bytes(s), "utf-8"), @"\?=\s+=\?", "?==?"), @"=\?([^?]+)\?([bBqQ])\?([^?]*)\?=", m => As(m.Groups[2].Value.ToLower() == "b" ? B64(m.Groups[3].Value) : Quoted(m.Groups[3].Value, true), m.Groups[1].Value)); }
    static Dictionary<string, string> Split(string d, out string body) {
        int e = d.IndexOf("\r\n\r\n"); body = e < 0 ? "" : d.Substring(e + 4); var h = new Dictionary<string, string>(); foreach (var l in Regex.Replace(e < 0 ? d : d.Substring(0, e), "\r\n[ \t]+", " ").Split(new[] { "\r\n" }, StringSplitOptions.None)) { int c = l.IndexOf(':'); if (c > 0 && !h.ContainsKey(l.Substring(0, c).ToLower())) h[l.Substring(0, c).ToLower()] = l.Substring(c + 1).Trim(); } return h;
    }
    static string Of(Dictionary<string, string> h, string k) { string v; return h.TryGetValue(k, out v) ? v : ""; }
    public static Mail Open(string d) {
        string b; var h = Split(d, out b); string f = Word(Of(h, "from")), s = Word(Of(h, "subject")), t = Part(h, b, 0, "text/plain") ?? Part(h, b, 0, "text/html") ?? ""; var m = Regex.Match(f, "^\"?([^\"<]+?)\"? *<"); return new Mail { From = (m.Success ? m.Groups[1].Value : f).Trim(' ', '<', '>'), Subject = s == "" ? "(no subject)" : s, Text = (t.Length > 6000 ? t.Substring(0, 6000) : t).Trim() };
    }
    static string Part(Dictionary<string, string> h, string b, int deep, string want) {
        string t = Of(h, "content-type"); if (t == "") t = "text/plain"; if (deep > 5) return null; var k = Regex.Match(t, "boundary=\"?([^\";]+)", O);
        if (t.StartsWith("multipart/", StringComparison.OrdinalIgnoreCase) && k.Success) { foreach (var p in b.Split(new[] { "--" + k.Groups[1].Value }, StringSplitOptions.None).Skip(1)) { string pb; var ph = Split(p.StartsWith("\r\n") ? p.Substring(2) : p, out pb); string r = Part(ph, pb, deep + 1, want); if (!string.IsNullOrWhiteSpace(r)) return r; } return null; }
        if (!t.StartsWith(want, StringComparison.OrdinalIgnoreCase) || Of(h, "content-disposition").StartsWith("attachment", StringComparison.OrdinalIgnoreCase)) return null; string enc = Of(h, "content-transfer-encoding").ToLower(); var set = Regex.Match(t, "charset=\"?([^\";]+)", O);
        string s = As(enc == "base64" ? B64(b) : enc == "quoted-printable" ? Quoted(b, false) : Bytes(b), set.Success ? set.Groups[1].Value : "utf-8"); return want == "text/html" ? Bare(s) : s;
    }
    static string Bare(string s) { s = Regex.Replace(s, @"<(style|script|head)\b.*?</\1>", " ", O | RegexOptions.Singleline); s = Regex.Replace(s, "<(?:br|/p|/div|/tr|/li)[^>]*>", "\n", O); s = WebUtility.HtmlDecode(Regex.Replace(s, "<[^>]*>", "")); return Regex.Replace(Regex.Replace(s, "[ \\t\u00a0]+", " "), @"\s*\n\s*", "\n"); }

    // --- `SARATHI --post tests\calendar.txt tests\calendar.ics`, or `--post --mail port question...` against a stand-in on this PC
    public static int Test(string[] a) {
        if (a[0] == "--mail") { TestPort = int.Parse(a[1]); foreach (var q in a.Skip(2)) Console.WriteLine("== " + q + "\n" + Letters(q, (x, y) => null)); return 0; }
        var z = TimeZoneInfo.FindSystemTimeZoneById("India Standard Time"); var now = new DateTime(2026, 12, 28, 2, 30, 0, DateTimeKind.Utc); string ics = File.ReadAllText(a[1], Encoding.UTF8); int ok = 0, all = 0;
        foreach (var l in File.ReadAllLines(a[0], Encoding.UTF8)) { int i = l.IndexOf(" => "); if (i < 0 || l[0] == '#') continue; all++; string want = l.Substring(i + 4), got = "not understood"; var p = Parse(l.Substring(0, i)); if (p != null && p.Skill == "diary") got = Answer(p.Text, now, z, (x, y) => Events(ics, x, y, z)); if (got == want) ok++; else Console.WriteLine("MISS " + l.Substring(0, i) + "\n  want " + want + "\n  got  " + got); }
        Console.WriteLine(ok + "/" + all + " right"); return ok == all ? 0 : 1;
    }
}
}
