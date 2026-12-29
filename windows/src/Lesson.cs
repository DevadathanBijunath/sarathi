using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Automation;
using System.Windows.Forms;

namespace Sarathi {
/// "Watch me start a backup": you do a job once, and it's kept as steps for Pilot mode. The Mac version is app/Lesson.swift.
/// It notes the names of what you click and what you put in a box. It never reads key presses, password boxes or blocked apps.
public class Lesson {
    public readonly string Name; public readonly List<string> Steps = new List<string>(); string app = ""; public int Odd;
    public Lesson(string n) { Name = n; }
    static string M(string t, string p) { var x = Regex.Match(t.Trim(), "^(?:" + p + ")[.!]?$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant); return x.Success ? x.Groups[1].Value : null; }
    /// The job's name in "watch me start a backup", empty for a bare "watch me", null for anything else.
    public static string Wants(string t) { return M(t, "(?:please )?(?:watch (?:me|how i)|learn how (?:to|i)|let me (?:teach|show) you(?: how (?:to|i))?|i'll (?:teach|show) you(?: how (?:to|i))?)(?: (?:do this|do it|this))?(?:[:,]? (.+?))?"); }
    public static bool Ended(string t) { return M(t, @"(?:ok(?:ay)?,? )?(?:done|i'm done|that's it|that's all|finished|i'm finished|stop watching|save it|got it\??|the end)") != null; }
    public static bool Dropped(string t) { return M(t, "(?:cancel|forget it|never ?mind|stop|don't save (?:it|that))") != null; }

    static string Clean(string s, int most) { s = Regex.Replace(s ?? "", "[\"\u201c\u201d\\s]+", " ").Trim(); return s.Length > most ? s.Substring(0, most) : s; }
    bool Full { get { return Steps.Count >= 20; } }
    void Go(string a) { if (a != app && a != "") { app = a; Steps.Add("open " + Clean(a, 80)); } }
    public void Click(string what, string a) { string w = Clean(what, 80); if (Full) return; if (w == "") { Odd++; return; } Go(a); Steps.Add("click \"" + w + "\""); }
    /// What you put in a box. The click on the box itself isn't needed any more.
    public void Typed(string text, string box, bool search, string a) {
        string x = Clean(text, 300), b = Clean(box, 40); if (x == "" || Full) return; if (Extras.IsSecret(x) || Extras.IsSecret(b) || PilotRules.Hide(x) != x) { Odd++; return; }
        Go(a); Steps.Add("type \"" + x + "\"" + (search ? " in the search box" : b == "" || b == "text" || b == "text box" || Regex.IsMatch(b, @"[^\w ]") ? "" : " in the " + b + " field")); if (search) Steps.Add("press enter");
    }
    /// The job in words that Pilot mode reads.
    public string Text { get { return "pilot: " + string.Join(" then ", Steps); } }
    public string List { get { return string.Join("\n", Steps.Select((s, i) => i + 1 + ". " + s)); } }

    /// SARATHI.exe --lesson tests\lesson.txt
    public static int Check(string f) {
        int ok = 0, n = 0;
        foreach (string l in File.ReadAllLines(f, Encoding.UTF8)) {
            if (l.StartsWith("#") || !l.Contains(" => ")) continue; var p = l.Split(new[] { " => " }, 2, StringSplitOptions.None); string x = p[0].Substring(3), got;
            if (p[0].StartsWith("w: ")) { got = Wants(x); got = got == null ? Ended(x) ? "ended" : Dropped(x) ? "dropped" : "none" : got == "" ? "unnamed" : got; }
            else { var o = new Lesson("x"); foreach (string s in x.Split(new[] { " ; " }, StringSplitOptions.None)) { var b = s.Split('|'); if (b[1] == "click") o.Click(b[2], b[0]); else o.Typed(b[3], b[2], b[2] == "search", b[0]); } got = string.Join(" ; ", PilotRules.Steps(o.Text).Select(s => s.Key)) + (o.Odd > 0 ? " ; left out " + o.Odd : ""); }
            n++; if (got == p[1]) ok++; else Console.WriteLine("MISS " + p[0] + "\n     want " + p[1] + "\n     got  " + got);
        }
        Console.WriteLine(ok + "/" + n + " right"); return ok == n ? 0 : 1;
    }
}

public partial class Pilot {
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint p); [DllImport("user32.dll")] static extern bool GetCursorPos(out Point p);
    Lesson lesson; int watch; AutomationElement box; string boxName, boxWas, boxApp; bool boxSearch; readonly object desk = new object();
    public bool Learning { get { return lesson != null; } } public string LearningName { get { var l = lesson; return l == null ? "" : l.Name; } }
    /// Starts watching. Clicks in Sarathi's own windows don't count.
    public string Learn(string name) {
        Forget(); lesson = new Lesson(name); int mine = ++watch; Status("Watching you\u2026"); GetAsyncKeyState(1);
        var t = new Thread(() => { bool down = false; while (watch == mine) { bool d = (GetAsyncKeyState(1) & 0x8000) != 0; if (d && !down) { Point p; GetCursorPos(out p); lock (desk) if (watch == mine) try { Clicked(p); } catch (ElementNotAvailableException) { } catch (COMException) { } catch (InvalidOperationException) { } } down = d; Thread.Sleep(15); } }) { IsBackground = true };
        t.SetApartmentState(ApartmentState.MTA); t.Start(); return "I'm watching. Do it once, slowly, then tell me: done. I'll remember what you click and what you type in boxes, but never passwords.";
    }
    static string App(int pid) { try { using (var p = System.Diagnostics.Process.GetProcessById(pid)) { if (p.ProcessName.ToLower() == "applicationframehost") return Name(p.MainWindowHandle); string d = null; try { d = p.MainModule.FileVersionInfo.FileDescription; } catch (Exception) { } return string.IsNullOrWhiteSpace(d) ? p.ProcessName : d.Trim(); } } catch (ArgumentException) { return ""; } }
    /// What's under the mouse: the nearest thing that can be pressed, and the app it's in.
    internal void Clicked(Point p) {
        Filled(); var l = lesson; if (l == null) return; Saw = "";
        // For a moment Windows may only know the bare window there, so it looks again. A click it can't name is counted, never lost in silence.
        for (int i = 0; i < 4; i++) { if (i > 0) Thread.Sleep(80); try { if (Under(p, l)) return; } catch (ElementNotAvailableException) { Saw += "gone; "; } catch (COMException) { Saw += "no answer; "; } catch (InvalidOperationException) { Saw += "no answer; "; } }
        l.Odd++;
    }
    internal string Saw = "";   // for the tests
    [DllImport("user32.dll", EntryPoint = "WindowFromPoint")] static extern IntPtr WindowBelow(Point p);   // the window that really gets the click
    /// The smallest thing at that spot in a window.
    static AutomationElement Inside(AutomationElement e, Point p) {
        for (int depth = 0; depth < 25; depth++) {
            AutomationElement best = null; double size = double.MaxValue;
            foreach (AutomationElement k in e.FindAll(TreeScope.Children, Condition.TrueCondition)) { var r = k.Current.BoundingRectangle; if (!r.IsEmpty && !k.Current.IsOffscreen && r.Contains(p.X, p.Y) && r.Width * r.Height < size) { size = r.Width * r.Height; best = k; } }
            if (best == null) break; e = best;
        }
        return e;
    }
    /// True when it's dealt with: noted, or not something to note.
    bool Under(Point p, Lesson l) {
        var e = AutomationElement.FromPoint(new System.Windows.Point(p.X, p.Y)); int pid = e.Current.ProcessId; Saw += e.Current.ControlType.ProgrammaticName + " \"" + e.Current.Name + "\"; "; int self = System.Diagnostics.Process.GetCurrentProcess().Id;
        if (pid == self) {   // the genie may be floating over it. Clicks go through the genie, so this looks through it too.
            var w = WindowBelow(p); uint o; GetWindowThreadProcessId(w, out o); if (w == IntPtr.Zero || o == self) return true;
            e = Inside(AutomationElement.FromHandle(w), p); pid = (int)o; Saw += "under the genie: " + e.Current.ControlType.ProgrammaticName + " \"" + e.Current.Name + "\"; ";
        }
        string app = App(pid), words = ""; if (PilotRules.Blocked(new Scr { App = app }) != null) { Forget(); return true; }
        for (int i = 0; i < 7 && e != null; i++, e = TreeWalker.ControlViewWalker.GetParent(e)) {
            var c = e.Current; var k = c.ControlType; string n = Regex.Replace(c.Name ?? "", "[\u200b-\u200f\u202a-\u202e]", "").Trim(); if (n == "") n = (c.HelpText ?? "").Trim();
            if (c.IsPassword) return true; if (k == ControlType.Window || k == ControlType.Pane && c.NativeWindowHandle != 0 && i > 0) break;
            if (k == ControlType.Edit || k == ControlType.Document && Regex.IsMatch(c.ClassName ?? "", "edit|_WwG", RegexOptions.IgnoreCase)) { box = e; boxName = n; boxApp = app; boxSearch = Regex.IsMatch(n + " " + c.AutomationId, "search|find", RegexOptions.IgnoreCase); boxWas = Words(e); return true; }
            if (k == ControlType.Button || k == ControlType.SplitButton || k == ControlType.MenuItem || k == ControlType.TabItem || k == ControlType.ComboBox || k == ControlType.CheckBox || k == ControlType.RadioButton || k == ControlType.Hyperlink || k == ControlType.ListItem || k == ControlType.TreeItem || k == ControlType.DataItem) { l.Click(n == "" ? words : n, app); Status("Watching you\u2026 " + l.Steps.Count + " steps"); return true; }
            if (words == "") words = n.Length > 80 ? n.Substring(0, 80) : n;
        }
        if (words == "") return false; l.Click(words, app); return true;
    }
    static string Words(AutomationElement e) { object p; if (e.Current.IsPassword) return null; if (e.TryGetCurrentPattern(ValuePattern.Pattern, out p)) return ((ValuePattern)p).Current.Value ?? ""; if (e.TryGetCurrentPattern(TextPattern.Pattern, out p)) return ((TextPattern)p).DocumentRange.GetText(2000).TrimEnd('\r', '\n'); return null; }
    /// Reads the box you were in, now that you've moved on.
    void Filled() {
        var e = box; box = null; var l = lesson; if (e == null || l == null) return; string x; try { x = Words(e); } catch (ElementNotAvailableException) { return; } if (x == null || x == boxWas) return;
        if (!string.IsNullOrEmpty(boxWas) && x.StartsWith(boxWas)) x = x.Substring(boxWas.Length); l.Typed(x, boxName, boxSearch, boxApp);
    }
    /// What it learned, or null when there's nothing.
    public Lesson Learned() { lock (desk) { try { Filled(); } catch (Exception) { } var l = lesson; Forget(); return l == null || l.Steps.Count == 0 ? null : l; } }
    public void Forget() { watch++; lesson = null; box = null; Status(""); }
}
}
