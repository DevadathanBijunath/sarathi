using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Web.Script.Serialization;

namespace Sarathi {
public class Todo { public string Text { get; set; } public bool Done { get; set; } }
public class Reminder { public string Text { get; set; } public DateTime At { get; set; } }
/// Everything that is remembered. One small file on this PC: %LOCALAPPDATA%\Sarathi\life.json
public class Saved {
    public string Phase { get; set; } public DateTime Ends { get; set; } public int Length { get; set; } public string Task { get; set; }
    public List<Todo> Todos { get; set; } public List<Reminder> Reminders { get; set; } public Dictionary<string, int> Log { get; set; }
    public string Hide { get; set; } public string Outfit { get; set; } public int Tint { get; set; } public bool Walks { get; set; } public bool Web { get; set; } public bool Pilot { get; set; } public string PilotModel { get; set; } public bool Cloud { get; set; } public bool CloudKeepers { get; set; } public string CloudOwn { get; set; } public bool Visible { get; set; } public int Size { get; set; }
    public List<string> Memories { get; set; } public Dictionary<string, string> Routines { get; set; } public string City { get; set; } public List<Daily> Daily { get; set; } public long TelegramChat { get; set; } public bool Talks { get; set; } public bool KeepsChats { get; set; } public int VoiceWho { get; set; } public bool Listens { get; set; } public bool CountApps { get; set; } public Dictionary<string, Dictionary<string, int>> Apps { get; set; }
    public Saved() { KeepsChats = true; Daily = new List<Daily>(); Memories = new List<string>(); Routines = new Dictionary<string, string>(); City = ""; Apps = new Dictionary<string, Dictionary<string, int>>(); Phase = "off"; Length = 25; Task = ""; Todos = new List<Todo>(); Reminders = new List<Reminder>(); Log = new Dictionary<string, int>(); Hide = "Roblox, Discord, Steam, Instagram, Netflix"; Outfit = "auto"; Walks = true; Web = true; PilotModel = ""; Visible = true; Size = 1; }
}

/// Focus timer, to-dos and reminders.
public class Life {
    public static readonly string Folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Sarathi");
    readonly string file; public Saved S; public Action<string, Mood> Say = (a, b) => { }; public Action Changed = () => { }; public Func<string, bool> Run = j => false;   // does a daily job, or says false when it has to wait
    public Life(string path) {
        file = path; S = new Saved();
        try { if (file != null && File.Exists(file)) S = new JavaScriptSerializer().Deserialize<Saved>(File.ReadAllText(file)) ?? S; }
        catch (Exception) { try { File.Copy(file, file + ".broken", true); } catch (IOException) { } }  // keep what was there
        S.Ends = S.Ends.ToLocalTime(); foreach (var r in S.Reminders) r.At = r.At.ToLocalTime();
    }
    public void Save() {
        if (file != null) try { Directory.CreateDirectory(Path.GetDirectoryName(file)); File.WriteAllText(file + ".new", new JavaScriptSerializer().Serialize(S)); if (File.Exists(file)) File.Replace(file + ".new", file, null); else File.Move(file + ".new", file); } catch (IOException) { } catch (UnauthorizedAccessException) { }
        Changed();
    }
    public bool Focusing { get { return S.Phase == "focus"; } }
    public int Left { get { return Math.Max(0, (int)Math.Ceiling((S.Ends - DateTime.Now).TotalSeconds)); } }
    public string Clock { get { return Left / 60 + ":" + (Left % 60).ToString("00"); } }
    int Elapsed { get { return Math.Max(0, S.Length - (int)Math.Ceiling((S.Ends - DateTime.Now).TotalMinutes)); } }
    static string Day(DateTime d) { return d.ToString("yyyy-MM-dd"); }
    public int Minutes(DateTime d) { int n; return S.Log.TryGetValue(Day(d), out n) ? n : 0; }
    void Count(int m) { if (m > 0) S.Log[Day(DateTime.Now)] = Minutes(DateTime.Now) + m; }
    public int Streak { get { int n = 0; var d = DateTime.Now; if (Minutes(d) == 0) d = d.AddDays(-1); while (Minutes(d) > 0) { n++; d = d.AddDays(-1); } return n; } }

    public void Focus(int m, string task) { if (Focusing) Count(Elapsed); S.Length = Math.Min(240, Math.Max(1, m)); S.Task = task ?? ""; S.Ends = DateTime.Now.AddMinutes(S.Length); S.Phase = "focus"; Save(); }
    public void Rest(int m) { if (Focusing) Count(Elapsed); S.Length = Math.Min(60, Math.Max(1, m)); S.Ends = DateTime.Now.AddMinutes(S.Length); S.Phase = "rest"; Save(); }
    public void Extend(int m) { if (S.Phase == "off") return; S.Length += m; S.Ends = S.Ends.AddMinutes(m); Save(); }
    public void Stop() { if (Focusing) Count(Elapsed); S.Phase = "off"; S.Length = 25; Save(); }
    public void Tick() {
        var due = S.Reminders.Where(r => r.At <= DateTime.Now).ToList();
        if (due.Count > 0) { S.Reminders.RemoveAll(due.Contains); Save(); foreach (var r in due) Say("Reminder: " + r.Text, Mood.Alert); }
        foreach (var j in S.Daily.Where(j => j.Due(DateTime.Now)).ToList()) {
            var x = System.Text.RegularExpressions.Regex.Match(j.Job, "^remind me (?:to |about )?(.+)$", System.Text.RegularExpressions.RegexOptions.IgnoreCase);
            if (x.Success) Say("Reminder: " + x.Groups[1].Value, Mood.Alert); else if (!Run(j.Job)) continue;
            j.Last = global::Sarathi.Daily.Stamp(DateTime.Now); Save(); break;
        }
        if (S.Phase == "off" || DateTime.Now < S.Ends) return;
        if (Focusing) {
            Count(S.Length); int rest = S.Length >= 45 ? 10 : 5; bool late = (DateTime.Now - S.Ends).TotalMinutes > 10;
            if (late) { S.Phase = "off"; Save(); return; }
            Say(S.Length + " minutes done! Take " + rest + ".", Mood.Dance); S.Phase = "rest"; S.Length = rest; S.Ends = DateTime.Now.AddMinutes(rest);
        } else { S.Phase = "off"; S.Length = 25; Say("Break's over. Ready for another round?", Mood.Happy); }
        Save();
    }
    /// Ticks off the to-do that shares the most words. Null when none does.
    public Todo Finish(string words) {
        var w = words.ToLower().Split(' ').Where(x => x.Length > 2).ToArray();
        var t = S.Todos.Where(x => !x.Done).Select(x => new { x, n = w.Count(k => x.Text.ToLower().Contains(k)) }).Where(x => x.n > 0).OrderByDescending(x => x.n).Select(x => x.x).FirstOrDefault();
        if (t != null) { t.Done = true; Save(); } return t;
    }
}
}
