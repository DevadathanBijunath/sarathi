using System;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;

namespace Sarathi {
class HotKey : NativeWindow { // Ctrl+Alt+C anywhere
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mod, uint key);
    readonly Action go; public bool Ok; public HotKey(Action a) { go = a; CreateHandle(new CreateParams()); Ok = RegisterHotKey(Handle, 1, 0x4003, 0x43); }
    protected override void WndProc(ref Message m) { if (m.Msg == 0x312) go(); base.WndProc(ref m); }
}
static class Program {
    [DllImport("user32.dll")] static extern bool SetProcessDPIAware(); [DllImport("kernel32.dll")] static extern bool AttachConsole(int pid); [DllImport("user32.dll")] static extern bool DestroyIcon(IntPtr h);

    [STAThread] static int Main(string[] a) {
        SetProcessDPIAware(); using (var g = Graphics.FromHwnd(IntPtr.Zero)) Ui.K = g.DpiX / 96f; Application.EnableVisualStyles();
        if (a.Length > 1 && a[0] == "--eval") { Brain.Evaluate(a[1]); return 0; }
        if (a.Length > 1 && a[0] == "--selftest") return Check.Run(a[1]);
        if (a.Length > 1 && a[0] == "--ask") { Ai.Folder = a[1]; return Check.Ask(a.Skip(2).ToArray()); }
        bool first; using (var one = new Mutex(true, "Sarathi.app", out first)) { if (!first) return 0;
            Application.ThreadException += (s, e) => Log(e.Exception); AppDomain.CurrentDomain.UnhandledException += (s, e) => Log(e.ExceptionObject as Exception); Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
            var life = new Life(Path.Combine(Life.Folder, "life.json")); Ui.Theme(life.S.Tint); var menu = new ContextMenuStrip(); var pet = new Pet(life, menu, Ui.K); var main = new Main(life, pet);
            menu.Items.Add("Ask Sarathi\u2026   Ctrl+Alt+C", null, delegate { main.Open(); }); menu.Items.Add("Focus for 25 minutes", null, delegate { life.Focus(25, ""); }); menu.Items.Add("Dance", null, delegate { pet.Trick("dance"); }); menu.Items.Add("Show or hide the genie", null, delegate { life.S.Visible = pet.Visible = !pet.Visible; life.Save(); }); menu.Items.Add("-"); menu.Items.Add("Quit", null, delegate { Application.Exit(); });
            pet.WindowOpen = () => main.Visible; pet.Clicked = main.Toggle;
            using (var tray = new NotifyIcon { Text = "Sarathi", Icon = Face(life), ContextMenuStrip = menu, Visible = true }) {
                tray.MouseClick += (s, e) => { if (e.Button == MouseButtons.Left) main.Toggle(); };
                life.Say = (s, m) => { pet.Say(s, m); if (m == Mood.Alert || m == Mood.Dance) { System.Media.SystemSounds.Asterisk.Play(); tray.ShowBalloonTip(8000, "Sarathi", s, ToolTipIcon.None); } };
                var clock = new System.Windows.Forms.Timer { Interval = 1000 }; clock.Tick += delegate { life.Tick(); if (life.Focusing) { string h = Pc.HideDistraction(life.S.Hide); if (h != null) pet.Say(h + " can wait. " + Math.Max(1, life.Left / 60) + " min to go!", Mood.Alert); } }; clock.Start();
                var key = new HotKey(main.Toggle); ThreadPool.QueueUserWorkItem(z => { var b = Brain.Tiny; });
                if (life.S.Visible) pet.Show(); pet.Say(key.Ok ? "Hi! Click me, or press Ctrl+Alt+C." : "Hi! Click me and tell me what you need.", Mood.Happy);
                Application.ApplicationExit += delegate { life.Save(); Ai.Stop(); }; Application.Run(); tray.Visible = false; } }
        return 0;
    }
    static void Log(Exception e) { try { File.AppendAllText(Path.Combine(Life.Folder, "errors.txt"), DateTime.Now + " " + e + Environment.NewLine); } catch (Exception) { } }
    static Icon Face(Life l) { using (var b = new Bitmap(32, 32)) { using (var g = Graphics.FromImage(b)) Sprite.Draw(g, 0, 2, 1.9f, Mood.Stand, 1, 1, Sprite.Palette[l.S.Tint % 6], "none", false); return Icon.FromHandle(b.GetHicon()); } }
}

/// Checks that touch nothing outside a scratch folder.
static class Check {
    static int bad; static void Is(string what, bool ok) { Console.WriteLine((ok ? "ok   " : "FAIL ") + what); if (!ok) bad++; }
    static void Save(Control c, string f) { using (var b = new Bitmap(c.Width, c.Height)) { c.DrawToBitmap(b, new Rectangle(Point.Empty, c.Size)); b.Save(f); } }
    static void Wait(double s) { var e = DateTime.Now.AddSeconds(s); while (DateTime.Now < e) { Application.DoEvents(); Thread.Sleep(10); } }
    public static int Run(string dir) {
        Directory.CreateDirectory(dir); string file = Path.Combine(dir, "life.json"); File.Delete(file); var said = ""; Func<string, bool> no = q => false; Action<string> none = q => { };
        var l = new Life(file); l.Say = (s, m) => said = s; Func<string, string> run = q => string.Join(" | ", Brain.Plan(q).Select(x => Pc.Do(x, l, no, none)));
        run("we're out of milk"); run("add call the dentist to my list"); Is("adds to-dos", l.S.Todos.Count == 2 && l.S.Todos[0].Text == "milk"); run("i bought the milk"); Is("ticks off", l.S.Todos[0].Done);
        run("start a 20 minute maths timer"); Is("starts a timer", l.Focusing && l.S.Length == 20 && l.S.Task == "maths"); l.S.Ends = DateTime.Now.AddSeconds(-1); l.Tick(); Is("timer ends in a break and counts", l.S.Phase == "rest" && l.Minutes(DateTime.Now) == 20 && said.StartsWith("20 minutes done")); run("stop"); Is("stops", l.S.Phase == "off");
        run("remind me in 5 minutes to stretch"); Is("sets a reminder", l.S.Reminders.Count == 1); var at = l.S.Reminders[0].At; var again = new Life(file); Is("remembers after a restart", again.S.Todos.Count == 2 && Math.Abs((again.S.Reminders[0].At - at).TotalSeconds) < 1); l.S.Reminders[0].At = DateTime.Now.AddSeconds(-1); l.Tick(); Is("reminds", said == "Reminder: stretch" && l.S.Reminders.Count == 0);
        Is("sums", run("what's 15% of 240") == "36" && run("100 cm in m") == "1 m"); Is("asks before shutting down", run("shut down my computer") == "OK, I left it on."); Is("won't call or pay", run("call my grandmother").StartsWith("I can't")); Is("tells the time", run("what time is it").StartsWith("It's"));
        string id; Is("finds an app: " + Pc.FindApp("notepad", out id), id != null); Console.WriteLine("     files found: " + Pc.FindFiles("sarathi").Count); File.WriteAllText(file, "{broken"); Is("survives a damaged file", new Life(file).S.Todos.Count == 0 && File.Exists(file + ".broken"));
        l = new Life(null); l.S.Walks = true; foreach (var t in new[] { "Finish science project", "Buy milk", "Call the dentist" }) l.S.Todos.Add(new Todo { Text = t, Done = t == "Buy milk" }); l.S.Reminders.Add(new Reminder { Text = "water the plants", At = DateTime.Today.AddHours(42) });
        Ui.Theme(0); var menu = new ContextMenuStrip(); var pet = new Pet(l, menu, Ui.K); pet.Say("x", Mood.Happy); var w = new Main(l, pet) { Pinned = true, Location = new Point(-3000, 0) }; pet.WindowOpen = () => false; w.Show(); w.Location = new Point(-3000, 0); Wait(0.3);
        w.Submit("what's 18% of 1250"); w.Submit("what time is it"); Wait(0.2); Save(w, Path.Combine(dir, "today.png")); foreach (var t in new[] { "Style", "AI" }) { w.Controls.OfType<Panel>().SelectMany(p => p.Controls.OfType<Pill>()).First(b => b.Text == t).PerformClick(); Wait(0.2); Save(w, Path.Combine(dir, t.ToLower() + ".png")); }
        pet.Show(); Wait(0.4); pet.Say("20 minutes done! Take 5.", Mood.Dance); using (var b = pet.Render()) b.Save(Path.Combine(dir, "pet.png")); Wait(6.5); pet.WalkNow(); Is("floats around", pet.Mood == Mood.Walk); pet.Stay(); Is("stops when pressed", pet.Mood == Mood.Stand); Wait(8); Is("stays put after a press", pet.Mood != Mood.Walk);
        var p2 = System.Diagnostics.Process.GetCurrentProcess(); Console.WriteLine("memory " + p2.PrivateMemorySize64 / 1048576 + " MB"); Console.WriteLine("failures: " + bad); return bad;
    }
    public static int Ask(string[] q) {
        foreach (var x in q) { var t = System.Diagnostics.Stopwatch.StartNew(); double first = 0; string a; try { a = Ai.Ask(x, s => { if (first == 0) first = t.Elapsed.TotalSeconds; }); } catch (Exception e) { a = "ERROR " + e.Message; } Console.WriteLine("Q " + x + "\nA " + a.Replace("\n", " ") + "\n  first word " + first.ToString("0.0") + "s, done " + t.Elapsed.TotalSeconds.ToString("0.0") + "s, AI memory " + Math.Round(Ai.ServerMb) + " MB"); }
        Ai.Stop(); return 0;
    }
}
}
