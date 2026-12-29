using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text;
using System.Text.RegularExpressions;

namespace Sarathi {
/// Jobs that run by themselves: "every morning at 8 give me my brief". The Mac version is app/Daily.swift.
public class Daily {
    public int Time { get; set; } public List<int> Days { get; set; } public string Job { get; set; } public string Last { get; set; }   // minutes after midnight; 1 is Sunday; the last day it ran

    static string[] M(string t, string p) { var x = Regex.Match(t, "^(?:" + p + ")$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant); return x.Success ? x.Groups.Cast<Group>().Select(g => g.Value).ToArray() : null; }
    static readonly string[] Names = { "sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday" };
    const string When = "(?:every|each) (day|morning|afternoon|evening|night|weekday|weekend|sunday|monday|tuesday|wednesday|thursday|friday|saturday)s?", Clock0 = @"(?:at|around) (noon|midnight|\d{1,2}(?:[:.]\d{2})?(?: ?[ap]\.?m\.?)?))", At = "(?: ?,? ?" + Clock0;

    /// The job in a request, or null when it isn't one or the job isn't something Sarathi does.
    public static Daily Said(string raw, Func<string, bool> known) {
        string t = raw.Trim(' ', '.', '!', '?'), day, hour, job; string[] x;
        if ((x = M(t, When + At + "?,? (.+)")) != null) { day = x[1]; hour = x[2]; job = x[3]; }
        else if ((x = M(t, "(?:" + Clock0 + " " + When + ",? (.+)")) != null) { hour = x[1]; day = x[2]; job = x[3]; }
        else if ((x = M(t, "(.+?)" + At + " " + When)) != null) { job = x[1]; hour = x[2]; day = x[3]; }
        else if ((x = M(t, "(.+?) " + When + At + "?")) != null) { job = x[1]; day = x[2]; hour = x[3]; } else return null;
        x = M(job, "(?:please |then |can you |could you )*(.+)"); if (x != null) job = x[1]; day = day.ToLowerInvariant();
        int time = Minutes(hour.ToLowerInvariant(), day); if (time < 0 || !known(job) && M(job, "remind me (?:to |about )?.+") == null) return null;
        int n = Array.IndexOf(Names, day); var days = day == "weekday" ? Enumerable.Range(2, 5) : day == "weekend" ? new[] { 1, 7 } : n >= 0 ? new[] { n + 1 } : Enumerable.Range(1, 7);
        return new Daily { Time = time, Days = days.ToList(), Job = job };
    }
    static int Minutes(string h, string day) {
        if (h == "noon") return 720; if (h == "midnight") return 0;
        if (h == "") return day == "afternoon" ? 14 * 60 : day == "evening" ? 18 * 60 : day == "night" ? 21 * 60 : 8 * 60;
        var x = M(h, @"(\d{1,2})(?:[:.](\d{2}))? ?([ap])?\.?m?\.?"); if (x == null) return -1; int n = int.Parse(x[1]), q = x[2] == "" ? 0 : int.Parse(x[2]);
        if (n > 23 || q > 59 || x[3] != "" && (n < 1 || n > 12)) return -1;
        if (x[3] == "p" || x[3] == "" && n < 12 && (day == "afternoon" || day == "evening" || day == "night")) { if (n < 12) n += 12; } else if (x[3] == "a" && n == 12) n = 0;
        return n * 60 + q;
    }
    public string Text() {
        string d = Days.Count == 7 ? "Every day" : Days.SequenceEqual(Enumerable.Range(2, 5)) ? "Every weekday" : Days.SequenceEqual(new[] { 1, 7 }) ? "Every weekend day" : "Every " + string.Join(" and ", Days.Select(i => char.ToUpper(Names[i - 1][0]) + Names[i - 1].Substring(1)));
        return d + " at " + ((Time / 60 + 11) % 12 + 1) + ":" + (Time % 60).ToString("00") + (Time < 720 ? " am: " : " pm: ") + Job;
    }
    public static string Stamp(DateTime d) { return d.Year + "-" + d.Month + "-" + d.Day; }
    /// Is it time? If the computer was asleep, it still counts for three hours.
    public bool Due(DateTime d) { int n = d.Hour * 60 + d.Minute; return Days.Contains((int)d.DayOfWeek + 1) && n >= Time && n < Time + 180 && Last != Stamp(d); }
    /// A job made after its time today starts tomorrow.
    public Daily Made(DateTime d) { if (d.Hour * 60 + d.Minute >= Time) Last = Stamp(d); return this; }
    /// "What do you do every day" and "stop the 8 am brief". Null for anything else.
    public static string Manage(string raw, List<Daily> all) {
        string t = raw.Trim(' ', '.', '!', '?');
        if (M(t, "(?:what do you do|what happens|what's planned) every day|(?:what are |show |list )?(?:me )?my (?:daily|repeating|scheduled) (?:jobs|tasks|routines)") != null) return all.Count == 0 ? "None yet. Try: every morning at 8 give me my brief" : string.Join("\n", all.Select(a => "\u2022 " + a.Text()));
        if (M(t, "(?:stop|cancel|delete|remove) (?:all )?my (?:daily|repeating|scheduled) (?:jobs|tasks|routines)") != null) { all.Clear(); return "Done. Nothing runs by itself any more."; }
        var x = M(t, "(?:stop|cancel|delete|remove)(?: doing| the| my| giving me)* (.+?)(?: every (?:day|morning|evening|night|week|weekday))|(?:stop|cancel|delete|remove) (?:the |my )?(?:daily|repeating|scheduled|every ?day) (.+)"); if (x == null) return null;
        var k = (x[1] + x[2]).ToLowerInvariant().Split(' ').Where(w => w.Length > 2 && w != "the" && w != "job" && w != "task").ToList(); var gone = all.Where(a => k.Count > 0 && k.All(a.Text().ToLowerInvariant().Contains)).ToList();
        if (gone.Count == 0) return "I don't have a daily job like that. Say \u201cmy daily jobs\u201d to see them."; all.RemoveAll(gone.Contains); return "Stopped: " + string.Join("; ", gone.Select(a => a.Text())) + ".";
    }
    /// SARATHI.exe --daily tests\daily.txt
    public static int Check(string f) {
        int ok = 0, n = 0; Action<string, string, string> t = (name, got, want) => { n++; if (got == want) ok++; else Console.WriteLine("MISS " + name + "\n     want " + want + "\n     got  " + got); };
        foreach (string l in File.ReadAllLines(f, Encoding.UTF8)) { if (l.StartsWith("#") || !l.Contains(" => ")) continue; var p = l.Split(new[] { " => " }, 2, StringSplitOptions.None); var a = Said(p[0], s => Rules.Parse(s) != null); t(p[0], a == null ? "none" : a.Text(), p[1]); }
        var d = new DateTime(2026, 3, 2, 8, 0, 0); Func<Daily> j = () => new Daily { Time = 480, Days = Enumerable.Range(2, 5).ToList(), Job = "battery" };   // a Monday
        t("runs on time", "" + j().Due(d), "True"); t("not before", "" + j().Due(d.AddMinutes(-1)), "False"); t("late after a sleep", "" + j().Due(d.AddHours(2)), "True"); t("too late", "" + j().Due(d.AddHours(4)), "False"); t("not on Sunday", "" + j().Due(d.AddDays(-1)), "False");
        t("once a day", "" + j().Made(d).Due(d.AddMinutes(1)), "False"); t("again the next day", "" + j().Made(d).Due(d.AddDays(1)), "True"); var all = new List<Daily> { j() }; t("lists", Manage("my daily jobs", all), "\u2022 Every weekday at 8:00 am: battery"); Manage("stop the daily brief", all); t("keeps others", "" + all.Count, "1"); t("leaves other words alone", "" + (Manage("stop the music", all) == null), "True"); Manage("stop the daily battery", all); t("stops one", "" + all.Count, "0");
        Console.WriteLine(ok + "/" + n + " right"); return ok == n ? 0 : 1;
    }
}
}
