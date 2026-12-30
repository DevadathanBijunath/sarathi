using System.Collections.Generic;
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
        if (a.Length > 1 && a[0] == "--eval") { Rules.Clock = DateTime.Today.AddHours(10); Brain.Evaluate(a[1]); return 0; }
        if (a.Length > 1 && a[0] == "--cloud") return Cloud.Check(a.Skip(1).ToArray());
        if (a.Length > 1 && a[0] == "--cloud-ask") return Cloud.Try(a.Skip(1).ToArray());
        if (a.Length > 1 && a[0] == "--lesson") return Lesson.Check(a[1]);
        if (a.Length > 1 && a[0] == "--daily") return Daily.Check(a[1]);
        if (a.Length > 1 && a[0] == "--point") return Point0.Check(a.Skip(1).ToArray());
        if (a.Length > 1 && a[0] == "--pilot") { if (a.Length > 3) Ai.Folder = a[3]; return PilotCheck.File(a[1], a.Length > 2 ? int.Parse(a[2]) : -1); }
        if (a.Length > 1 && a[0] == "--record") { Console.WriteLine(Desk.Record(int.Parse(a[2]), Path.GetFullPath(a[1]))); while (Desk.Recording) Thread.Sleep(100); Console.WriteLine(Desk.Failed ?? "saved " + new FileInfo(a[1]).Length + " bytes"); return 0; }
        if (a.Length > 1 && a[0] == "--where") {   // --where tests/devices.txt: which device each sentence means
            var ds = new[] { "m MacBook mac", "d Dell windows", "p M31 android" }.Select(x => x.Split(' ')).Select(x => new Member { id = x[0], name = x[1], kind = x[2], added = 1 }).ToList(); int good = 0, all = 0;
            foreach (var l in File.ReadAllLines(a[1])) { var p = l.Split(new[] { " => " }, StringSplitOptions.None); if (p.Length < 2) continue; all++; Where.Last = ""; Where.Job j = null; foreach (var s0 in p[0].Split(new[] { " >> " }, StringSplitOptions.None)) j = Where.Said(s0, ds, "m"); string got = j == null ? "none" : j.Kind == "send" ? "send " + (j.A ?? "-") + " " + j.B + " " + j.Text : j.Kind == "here" ? "here " + j.Text : (j.Kind + " " + j.A + " " + j.Text).Replace("  ", " ").Trim(); if (got.ToLower() == p[1]) good++; else Console.WriteLine("MISS " + p[0] + "\n  want " + p[1] + "\n  got  " + got); }
            Console.WriteLine(good + "/" + all + " right"); Environment.Exit(good == all ? 0 : 1);
        }
        if (a.Length > 3 && a[0] == "--link") {   // --link folder address:port (new | join CODE:port | -): a device for the tests, which repeats what it's asked instead of doing it
            var l = Link.One; l.Folder = Link.TestFolder = Path.GetFullPath(a[1]); l.Address = a[2].Split(':')[0]; l.At = int.Parse(a[2].Split(':')[1]); var life3 = new Life(null); var o = new StreamWriter(Console.OpenStandardOutput(), new System.Text.UTF8Encoding(false)) { AutoFlush = true }; Console.SetOut(o);
            l.Say = s => Console.WriteLine("SAID " + s); l.Arrived = (f, d, show) => Console.WriteLine("FILE " + Path.GetFileName(f) + " " + new FileInfo(f).Length + " from " + d.name + " " + show); l.SetClip = s => Console.WriteLine("CLIP " + s); l.GetClip = () => "copied on the Dell"; l.Handle = (t, sure) => t.Contains("restart") && !sure ? new KeyValuePair<string, bool>("Restart Dell?", true) : new KeyValuePair<string, bool>("Dell did: " + t, false);
            l.Load(); if (a[3] == "new") l.Create("Test", "Dell"); else if (a[3] == "join") { l.JoinPort = int.Parse(a[4].Split(':')[1]); Console.WriteLine("JOIN " + (l.Join(a[4].Split(':')[0], "Dell") ?? "ok")); } else l.Start();
            for (string s; (s = Console.ReadLine()) != null;) { if (s == "invite") { l.Invite(); Console.WriteLine("CODE " + l.Code); } else if (s == "leave") { l.Leave(); Console.WriteLine("LEFT"); } else if (s.StartsWith("wait ")) Thread.Sleep(int.Parse(s.Substring(5)) * 1000); else if (s.StartsWith("give ")) { var p = s.Split(' '); Console.WriteLine(l.Give(p[1], l.Others.First(x => x.name.StartsWith(p[2])), false)); }
                else { var j = Where.Parse(s, l.Here, l.Me); if (j == null) { Console.WriteLine(s + " -> not for another device"); continue; } Func<string> sure; Console.WriteLine(s + " -> " + l.Far(j, out sure)); if (sure != null) Console.WriteLine("  yes -> " + sure()); } }
            Environment.Exit(0);
        }
        if (a.Length > 1 && a[0] == "--do") { var l2 = new Life(null); foreach (var q in a.Skip(1)) { Console.WriteLine(q + " -> " + string.Join(" | ", Brain.Plan(q).Select(x => Pc.Do(x, l2, z => false, k => { })))); Thread.Sleep(2500); } return 0; }   // really does it
        if (a.Length > 1 && a[0] == "--knack") {   // what each request leads to: "w request => page or other page". Nothing is opened.
            int good = 0, all = 0; var c = System.Diagnostics.Stopwatch.StartNew(); long early = 0; foreach (var l in File.ReadAllLines(a[1])) { if (!l.StartsWith("w ") || !l.Contains(" => ")) continue; int i = l.IndexOf(" => "); string q = l.Substring(2, i - 2), w = l.Substring(i + 4), g; var p = Brain.Plan(q); bool wonder = p.Count == 1 && Knack.Wonders(q, p[0]); g = wonder ? Knack.Find(q) ?? "none" : p.Count == 1 && p[0].Skill == "knack" ? p[0].Text : "sure: " + string.Join(" ; ", p.Select(x => x.Key)); if (all++ == 0) early = c.ElapsedMilliseconds; if (w.Split('/').Any(x => g == x)) good++; else Console.WriteLine("MISS " + q + " -> " + g + "   want " + w); }
            Console.WriteLine(good + "/" + all + " right; the first took " + early / 1000.0 + "s, the rest " + (c.ElapsedMilliseconds - early) / Math.Max(1, all - 1) + " ms each"); return 0;
        }
        if (a.Length > 0 && a[0] == "--fx") {   // shows the light and the genie's flight for a few seconds
            Ui.Theme(0); var pt = new Pet(new Life(null), new ContextMenuStrip(), Ui.K); pt.Show(); Fx.Glow(true); var c0 = System.Diagnostics.Stopwatch.StartNew(); bool out1 = false, in1 = false; int frames = 0; var cpu = System.Diagnostics.Process.GetCurrentProcess(); double cpu0 = cpu.TotalProcessorTime.TotalSeconds;
            while (c0.ElapsedMilliseconds < 7000) { Fx.Loud = (float)Math.Abs(Math.Sin(c0.ElapsedMilliseconds / 400.0)); Application.DoEvents(); System.Threading.Thread.Sleep(10); frames++; if (!out1 && c0.ElapsedMilliseconds > 3500) { out1 = true; Fx.Glow(false); pt.Leave(); } if (!in1 && c0.ElapsedMilliseconds > 5000) { in1 = true; Console.WriteLine("gone to " + pt.At); pt.Arrive(); } }
            cpu.Refresh(); Console.WriteLine("back at " + pt.At + ", " + Math.Round(100 * (cpu.TotalProcessorTime.TotalSeconds - cpu0) / 7 / Environment.ProcessorCount, 1) + "% of the processor"); return 0;
        }
        if (a.Length > 1 && a[0] == "--show") {   // the same, with the genie beside the pen
            Ui.Theme(0); var pt = new Pet(new Life(null), new ContextMenuStrip(), Ui.K); pt.Show(); Draw.Pen = p => pt.BeginInvoke(new Action(() => { if (p != null) pt.FlyOver(new Rectangle(p.Value.X + (int)(34 * Ui.K), p.Value.Y, 2, 2)); else { pt.FlyOver(null); pt.Burst(); } })); string said = null;
            var th = new Thread(() => { said = Draw.Do(Draw.Wants(a[1]), z => { }); }); th.Start(); while (th.IsAlive) { Application.DoEvents(); Thread.Sleep(8); } for (int i = 0; i < 150; i++) { Application.DoEvents(); Thread.Sleep(10); } Console.WriteLine(said); return 0;
        }
        if (a.Length > 1 && a[0] == "--draw") { foreach (var x in a.Skip(1)) { var c = System.Diagnostics.Stopwatch.StartNew(); Console.WriteLine(x + " -> " + (Draw.Wants(x) ?? "not a drawing")); if (Draw.Wants(x) != null) Console.WriteLine(Draw.Do(Draw.Wants(x), s => Console.WriteLine("  " + s)) + " " + c.ElapsedMilliseconds / 1000.0 + "s"); } return 0; }   // really draws it in Paint
        if (a.Length > 1 && a[0] == "--sight") return Sight.Check(a[1]);
        if (a.Length > 0 && a[0] == "--pilotwindow") return PilotCheck.Target();
        if (a.Length > 1 && a[0] == "--pilotform") return PilotCheck.Form0(a[1]);
        if (a.Length > 1 && a[0] == "--pilotreal") return PilotCheck.Real(a.Skip(1).ToArray());
        if (a.Length > 1 && a[0] == "--telegram" && a[1].StartsWith("http://127.0.0.1:")) { var l = new Life(null); var r = new Remote { TestToken = "1", Base = a[1] + "/bot", Ask = t => Sarathi.Main.FromPhone(t, l, x => Pc.Do(x, l, q => false, k => { })) }; r.Start(); Thread.Sleep(8000); r.Stop(); return 0; }
        if (a.Length > 2 && a[0] == "--post") return Post.Test(a.Skip(1).ToArray());
        if (a.Length > 1 && a[0] == "--get-voice") { Pack.Dir = Path.GetFullPath(a[1]); Pack.Install(s => { }); Console.WriteLine(Pack.Ready ? "The voice is ready." : "Something is missing."); return Pack.Ready ? 0 : 1; }
        if (a.Length > 1 && a[0] == "--follow") { Pack.Dir = Path.GetFullPath(a[1]); return Voice.FollowTest(); }
        if (a.Length > 3 && a[0] == "--say") { Pack.Dir = Path.GetFullPath(a[1]); return Voice.Test(a[2], string.Join(" ", a.Skip(3))); }
        if (a.Length > 2 && a[0] == "--talk") { Pack.Dir = Path.GetFullPath(a[1]); return Talk.Test(a.Skip(2).ToArray()); }
        if (a.Length > 1 && a[0] == "--hears") { Directory.CreateDirectory(a[1]); return Check.Hearing(a[1]); }
        if (a.Length > 2 && a[0] == "--more") { Ai.Folder = a[1]; var l = new Life(null); l.S.City = "Kochi"; Console.WriteLine(Extras.Work(new Act(a[2], string.Join(" ", a.Skip(3))), l, "The meeting moved to Friday at 3. Bring the blue folder and tell Anu.")); Ai.Stop(); return 0; }   // does one of the slower jobs for real
        if (a.Length > 0 && a[0] == "--pop") { Voice.Quiet = true; Past.On = false; Ui.Theme(0); var l1 = new Life(null); var p1 = new Pet(l1, new ContextMenuStrip(), Ui.K); var w1 = new Main(l1, p1); var h1 = w1.Handle; w1.PopTest(() => Application.Exit()); Application.Run(); return 0; }
        if (a.Length > 1 && a[0] == "--selftest") { if (a.Length > 2) Pack.Dir = Path.GetFullPath(a[2]); } if (a.Length > 1 && a[0] == "--selftest") return Check.Run(a[1]);
        if (a.Length > 2 && a[0] == "--web") { Ai.Folder = a[1]; return Check.OnWeb(a.Skip(2).ToArray()); }
        if (a.Length > 2 && a[0] == "--chat") { Ai.Folder = a[2]; return Past.Test(a[1]); }
        if (a.Length > 2 && a[0] == "--quick") { Ai.Folder = a[1]; return Check.Quick(a.Skip(2).ToArray()); }
        if (a.Length > 1 && a[0] == "--ask") { Ai.Folder = a[1]; return Check.Ask(a.Skip(2).ToArray()); }
        if (a.Length > 0 && a[0].StartsWith("--")) { Console.WriteLine("I don't know " + a[0]); return 2; }
        bool first; using (var one = new Mutex(true, "Sarathi.app", out first)) { if (!first) return 0;
            Application.ThreadException += (s, e) => Log(e.Exception); AppDomain.CurrentDomain.UnhandledException += (s, e) => Log(e.ExceptionObject as Exception); Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
            var life = new Life(Path.Combine(Life.Folder, "life.json")); Past.On = life.S.KeepsChats; Past.Memories = life.S.Memories; Past.Open(Path.Combine(Life.Folder, "chats.json")); Ui.Theme(life.S.Tint); var menu = new ContextMenuStrip(); Voice.Who = life.S.VoiceWho; var pet = new Pet(life, menu, Ui.K); var main = new Main(life, pet);
            menu.Items.Add("Ask Sarathi\u2026   Ctrl+Alt+C", null, delegate { main.Open(); }); menu.Items.Add("Focus for 25 minutes", null, delegate { life.Focus(25, ""); }); menu.Items.Add("Dance", null, delegate { pet.Trick("dance"); }); menu.Items.Add("Show or hide the genie", null, delegate { life.S.Visible = pet.Visible = !pet.Visible; life.Save(); }); menu.Items.Add("-"); menu.Items.Add("Quit", null, delegate { Application.Exit(); });
            pet.WindowOpen = () => main.Visible; pet.Clicked = main.Toggle;
            using (var tray = new NotifyIcon { Text = "Sarathi", Icon = Face(life), ContextMenuStrip = menu, Visible = true }) {
                tray.MouseClick += (s, e) => { if (e.Button == MouseButtons.Left) main.Toggle(); };
                life.Say = (s, m) => { pet.Say(s, m); if (m == Mood.Alert || m == Mood.Dance) { System.Media.SystemSounds.Asterisk.Play(); tray.ShowBalloonTip(8000, "Sarathi", s, ToolTipIcon.None); } };
                life.Run = main.Daily;
                var clock = new System.Windows.Forms.Timer { Interval = 1000 }; clock.Tick += delegate { life.Tick(); Extras.Tick(life); if (life.Focusing) { string h = Pc.HideDistraction(life.S.Hide); if (h != null) pet.Say(h + " can wait. " + Math.Max(1, life.Left / 60) + " min to go!", Mood.Alert); } }; clock.Start();
                var key = new HotKey(main.Toggle); var there = main.Handle; var lk = System.Diagnostics.Process.GetProcessesByName("LogonUI"); Pet.Locked = lk.Length > 0; foreach (var p in lk) p.Dispose();
                Microsoft.Win32.SystemEvents.SessionSwitch += (s, e) => { bool off = e.Reason == Microsoft.Win32.SessionSwitchReason.SessionLock, on = e.Reason == Microsoft.Win32.SessionSwitchReason.SessionUnlock; if (!off && !on) return; Pet.Locked = off; try { main.BeginInvoke((Action)(() => main.Listen())); } catch (InvalidOperationException) { } };
                main.Listen(); main.StartPhone(); main.StartLink(); ThreadPool.QueueUserWorkItem(z => { var b = Brain.Tiny; });
                if (life.S.Visible) pet.Show(); pet.Say(key.Ok ? "Hi! Click me, or press Ctrl+Alt+C." : "Hi! Click me and tell me what you need.", Mood.Happy);
                Application.ApplicationExit += delegate { Desk.Finish(); life.Save(); Ai.Stop(); }; Application.Run(); tray.Visible = false; } }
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
        Past.Add("who wrote Romeo and Juliet?", "William Shakespeare wrote Romeo and Juliet."); var t0 = Past.Turns[0];
        Is("knows who he is", Past.Swap("where was he born?", t0) == "where was William Shakespeare born?" && Past.Swap("what's his best play?", t0) == "what's William Shakespeare's best play?");
        Is("knows what about means", Past.Swap("what about Japan?", new Turn { Q = "what is the capital of France?", A = "Paris." }) == "what is the capital of Japan?" && Past.Swap("and gold", new Turn { Q = "what's the symbol for iron", A = "Fe." }) == "what's the symbol for gold?" && Past.Swap("what about that", t0) == null);
        Is("looks back at chats", (Past.Reply("what did we talk about today?") ?? "").Contains("Romeo") && (Past.Reply("what did I ask you about volcanoes") ?? "").Contains("can't find") && Past.Reply("what did we talk about yesterday") == "We didn't talk yesterday." && Past.Reply("what did Shakespeare say about love") == null && Past.Reply("what's the time") == null);
        Past.Add("my bank password is hunter2", "ok"); Is("doesn't keep secrets", Past.Turns.Count == 1); Past.Reply("forget our chats"); Is("forgets chats when asked", Past.Turns.Count == 0);
        string chatFile = Path.Combine(dir, "chats.json"); File.Delete(chatFile); Past.Open(chatFile); Past.Add("hello there", "Hi!"); Past.Turns = new List<Turn>(); Past.Open(chatFile); Is("chats survive a restart", Past.Turns.Count == 1 && Past.Shown().Count == 1); Past.Fresh(); Is("clear starts a new chat", Past.Shown().Count == 0 && Past.Turns.Count == 1); Past.Wipe(); Past.Open(null);
        run("start a 20 minute maths timer"); Is("starts a timer", l.Focusing && l.S.Length == 20 && l.S.Task == "maths"); l.S.Ends = DateTime.Now.AddSeconds(-1); l.Tick(); Is("timer ends in a break and counts", l.S.Phase == "rest" && l.Minutes(DateTime.Now) == 20 && said.StartsWith("20 minutes done")); run("stop"); Is("stops", l.S.Phase == "off");
        run("remind me in 5 minutes to stretch"); Is("sets a reminder", l.S.Reminders.Count == 1); var at = l.S.Reminders[0].At; var again = new Life(file); Is("remembers after a restart", again.S.Todos.Count == 2 && Math.Abs((again.S.Reminders[0].At - at).TotalSeconds) < 1); l.S.Reminders[0].At = DateTime.Now.AddSeconds(-1); l.Tick(); Is("reminds", said == "Reminder: stretch" && l.S.Reminders.Count == 0);
        Is("sums", run("what's 15% of 240") == "36" && run("100 cm in m") == "1 m"); Is("shows maths in plain signs", Ai.Plain("It is $2\\text{H}_2 + \\text{O}_2 \\rightarrow 2\\text{H}_2\\text{O}$.") == "It is 2H\u2082 + O\u2082 \u2192 2H\u2082O." && Ai.Plain("$7 \\times 13 = 91$") == "7 \u00d7 13 = 91" && Ai.Plain("It costs $5, not $6.") == "It costs $5, not $6."); Is("asks before shutting down", run("shut down my computer") == "OK, I left it on."); Is("won't call or pay", run("call my grandmother").StartsWith("I can't")); Is("tells the time", run("what time is it").StartsWith("It's"));
        string id; Is("finds an app: " + Pc.FindApp("notepad", out id), id != null); Console.WriteLine("     files found: " + Pc.FindFiles("sarathi").Count); File.WriteAllText(file, "{broken"); Is("survives a damaged file", new Life(file).S.Todos.Count == 0 && File.Exists(file + ".broken"));
        Is("general questions may go online", new[] { "why is the sky blue", "who wrote hamlet", "tell me about lions", "what's the news" }.All(Web.Wants)); Is("personal ones never do", !new[] { "what should i cook tonight", "how tall is he", "what is my password", "who are you", "write a poem about rain", "do you like me" }.Any(Web.Wants));
        string day = "'''Science'''\n*[[Moon]]\n**The [[NASA|space agency]] lands a ''probe'' on the Moon. [https://example.org/moon (Reuters)]\n'''Sport'''\n*[[Cricket]]\n**India win the match. [https://example.org/a (AP)] [https://example.org/b (BBC)]\n*No source here";
        var news = Web.Stories(day, new List<string>()); Is("reads the news page", news.Count == 2 && news[0].Text == "The space agency lands a probe on the Moon." && news[0].Title == "Reuters" && news[1].Url == "https://example.org/a"); Is("finds news on a subject", Web.Stories(day, Web.NewsTopic("latest news about cricket")).Count == 1);
        // memory, routines and the rest
        run("remember that I parked on level 3"); run("remember my locker number is 214"); run("remember that I parked on level 3"); var mem = l.S.Memories; Is("remembers what you say, once", mem.Count == 2 && new Life(file).S.Memories.Count == 2);
        Is("answers from memory", Extras.Recall("where did I park?", mem) == "I parked on level 3" && Extras.Recall("what's my locker number", mem) == "my locker number is 214" && Extras.Recall("what's my shoe size", mem) == null && Extras.Recall("what is a number", mem) == null);
        Is("won't keep secrets", run("remember that my password is tiger5").Contains("don't keep") && run("remember my card is 4111 1111 1111 1111").Contains("don't keep") && mem.Count == 2); run("forget about the locker"); Is("forgets when asked", mem.Count == 1); foreach (var d in new[] { "open paint and draw a house|house", "open paint in windows and draw a house|house", "draw me a cat please|cat", "sketch a birthday cake in paint|birthday cake", "draw the curtains on my way out and lock up the house for the night|", "draw a conclusion|", "open paint|", "can you open paint and then draw a picture of a dinosaur|dinosaur" }) Is("drawing: " + d, (Draw.Wants(d.Split('|')[0]) ?? "") == d.Split('|')[1]); { var hp = Draw.Lines("house", z => { }); Func<float, float, Point> pl = (u, v) => new Point((int)(200 + u * 18), (int)(20 + v * 18)); var cp = Colour.Of("house", hp.Select(ln => ln.Select(z => pl(z.X, z.Y)).ToArray()).ToList(), new Size(820, 460), pl, pl(0, 21).Y); Is("a house gets a roof, walls, a door, eight panes, sky and grass", cp.Spots.Count(z => z.Ink == 7) == 8 && new[] { 3, 2, 12, 15, 16, 17 }.All(i => cp.Spots.Any(z => z.Ink == i)));
            var tp = Draw.Lines("tree", z => { }); cp = Colour.Of("tree", tp.Select(ln => ln.Select(z => pl(z.X, z.Y)).ToArray()).ToList(), new Size(820, 460), pl, pl(0, 22).Y); Is("a tree gets green leaves and a brown trunk", cp.Spots.Any(z => z.Ink == 6) && cp.Spots.Any(z => z.Ink == 12)); }
        Is("a drawing is never second-guessed", Brain.Plan("open paint and draw a rocket").Count == 1 && Knack.Better("open paint and draw a rocket", Brain.Plan("open paint and draw a rocket")[0]).Key == "draw|rocket"); Is("reads a picture", Svg.Read("<svg><circle cx=\"5\" cy=\"5\" r=\"2\"/><path d=\"M1 1h4v4a2 2 0 1 1-4 0z\"/><script>x</script></svg>").Count == 2); run("forget everything"); Is("forgets everything", mem.Count == 0);
        run("when I say movie time, volume 40, mute and open netflix"); string mt; Is("learns a routine", l.S.Routines.TryGetValue("movie time", out mt) && mt == "volume 40, mute and open netflix" && Rules.Parts(mt).Count == 3); Is("a routine can't hide a command", run("when I say help, open netflix").Contains("already") && l.S.Routines.Count == 1); run("forget the movie time routine"); Is("drops a routine", l.S.Routines.Count == 0);
        run("I live in Kochi"); Is("knows your city", l.S.City == "Kochi"); var js = new System.Web.Script.Serialization.JavaScriptSerializer();
        var places = ((System.Collections.ArrayList)js.Deserialize<Dictionary<string, object>>("{\"r\":[{\"country_code\":\"JP\",\"country\":\"Japan\",\"population\":332059},{\"country_code\":\"IN\",\"country\":\"India\",\"population\":604696}]}")["r"]); var big = ((System.Collections.ArrayList)js.Deserialize<Dictionary<string, object>>("{\"r\":[{\"country_code\":\"US\",\"country\":\"United States\",\"population\":10060},{\"country_code\":\"GB\",\"country\":\"United Kingdom\",\"population\":8961989}]}")["r"]); Is("a famous city beats a village at home", (string)Extras.Pick(big, "", "US")["country"] == "United Kingdom"); Is("picks the right place", (string)Extras.Pick(places, "", "JP")["country"] == "Japan" && (string)Extras.Pick(places, "", "US")["country"] == "India" && (string)Extras.Pick(places, "japan", "IN")["country"] == "Japan");
        Is("reads a forecast", Extras.Forecast("Kochi", js.Deserialize<Dictionary<string, object>>("{\"current\":{\"temperature_2m\":29.0,\"weather_code\":0},\"daily\":{\"temperature_2m_max\":[33.0,33.2],\"temperature_2m_min\":[25.8,25.4],\"precipitation_probability_max\":[53,0],\"weather_code\":[51,3]}}")) == "Kochi: 29\u00b0 and clear now. Today 26\u201333\u00b0, drizzle, 53% chance of rain. Tomorrow 25\u201333\u00b0, cloudy, 0% chance of rain.");
        using (var b = new Bitmap(700, 120)) { using (var g = Graphics.FromImage(b)) using (var f = new Font("Segoe UI", 30)) { g.Clear(Color.White); g.DrawString("The meeting moved to Friday", f, Brushes.Black, 20, 30); } string words; try { words = Extras.Read(b); } catch (Exception e) { words = e.ToString(); } bool read = words.Contains("meeting moved to Friday"); Is("reads words in a picture", read); if (!read) Console.WriteLine(words); }
        string st = Extras.Status(); Is("checks this PC", st.Contains("Memory") && st.Contains("GB")); Console.WriteLine("     " + st.Replace("\n", " ")); Is("adds up app time", Extras.ShowTime(new Dictionary<string, int> { { "Edge", 3700 }, { "Notepad", 600 }, { "X", 5 } }) == "Today: 1 h 11 min in all.\n\u2022 Edge: 1 h 1 min\n\u2022 Notepad: 10 min");
        Hears(dir);
        Is("says things the way they sound", Voice.Clean("It's 28\u00b0C, up 5\u201310 km. See https://x.co \u2022 ok") == "It's 28 degrees, up 5 to 10 kilometres. See ok" && Voice.Pieces("Dr. Smith is here. He has 3.5 GB free, and a very long list of other things to say today. Bye.").SequenceEqual(new[] { "Dr. Smith is here.", "He has 3.5 gigabytes free, and a very long list of other things to say today.", "Bye." }));
        Is("drops the name however it's spelled", Talk.After("Hey Sarathi, open notes.") == "open notes." && Talk.After("Hey, Zara T, what time is it?") == "what time is it?" && Talk.After("Hey Saudi, open notes.") == "open notes" && Talk.After("Hayserathy, open notes") == "open notes" && Talk.After("Hey Sapy open notes") == "open notes" && Talk.After("Hey, show my list") == "show my list" && Talk.After("Hey Sarathi.") == "" && Talk.After("Sarathi play some music") == "play some music");
        Is("tells its name from Sarah", Talk.Meant("Hey Sarah, how are you") == false && Talk.Meant("Hey Siri set a timer") == false && Talk.Meant("Hey Sarathi open") == true && Talk.Meant("Hey Saradi, open") == true && Talk.Meant("Hey sarah tea what time") == true && Talk.Meant("I sat at the table") == false && Talk.Meant("Hey") == null && Talk.Meant("on Saturday we") == false);
        Is("knows when you've finished", Talk.Pause("remind me to") > 2 && Talk.Pause("open notes") < 1 && Talk.Pause("") > 5 && Talk.Enough("Never mind.") && Talk.Enough("stop") && !Talk.Enough("stop the timer"));
        var real0 = Places.Start; var got0 = new List<string>(); Places.Start = (t, e) => got0.Add((e == null ? "" : e + ": ") + t); foreach (var t in new[] { "open google", "open github in chrome", "open bbc.co.uk/news", "search for red shoes in edge", "directions to Kochi airport", "search for a & b on google maps", "play lofi on spotify", "open zzqqnonsense" }) run(t); Places.Start = real0;
        bool same = got0.SequenceEqual(new[] { "https://www.google.com", "chrome.exe: https://github.com", "https://bbc.co.uk/news", "msedge.exe: https://www.google.com/search?q=red%20shoes", "https://www.google.com/maps/dir/?api=1&destination=Kochi%20airport", "https://www.google.com/maps/search/?api=1&query=a%20%26%20b", "https://open.spotify.com/search/lofi" }); Is("opens sites and searches", same); if (!same) Console.WriteLine(string.Join("\n", got0));
        Is("only types what you said", !PilotRules.FromJob("prize@example.com", "send the prize email to spam", "To") && PilotRules.FromJob("priya", "pass the rent email on to priya", "To") && !PilotRules.FromJob("Scam", "tell them the prize email is a scam", "To") && PilotRules.FromJob("running late", "tell mum I am running late", "Message") && !PilotRules.FromJob("make sure nobody else can read this", "make sure nobody else can read this", "Tag name"));
        Is("finds the name or number in your words", PilotRules.Subject("put the dentist in my diary", "Title") == "dentist" && PilotRules.Subject("add the tag recipes", "Tag name") == "recipes" && PilotRules.Subject("tell mum I am running late", "Message") == "I am running late" && PilotRules.Subject("add milk to my shopping list", "Title") == "milk" && PilotRules.Subject("add an event called Lunch tomorrow at 1 pm", "Title") == "Lunch" && PilotRules.Subject("add a reminder to call the man called Sam", "Name") == "call the man called Sam" && PilotRules.Subject("make a playlist called road trip", "Playlist name") == "road trip" && PilotRules.Subject("create a new folder", "Name") == null && PilotRules.Subject("change the alarm to 7 am", "Label") == null && PilotRules.Subject("go to page 90", "Page number") == "90" && PilotRules.Subject("add a reminder to water the plants at 6 pm", "Title") == "water the plants" && PilotRules.Subject("make a playlist called road trip", "Name") == "road trip" && PilotRules.Subject("change what this computer is called to Kitchen", "Name") == "Kitchen");
        Is("a phone message can't press, open or look at anything", new[] { "open notepad", "take a screenshot", "what am i holding", "what's on my screen", "check my email", "lock the screen" }.All(x => { var y = Rules.Parse(x); return y == null || !Remote.Allowed(y); }) && Remote.Allowed(Rules.Parse("what's on my list")));
        Is("knows a site's own tab, and an app's own window", Places.IsTab("(3) lofi - YouTube", "youtube") && Places.IsTab("GitHub", "github") && !Places.IsTab("Why I left YouTube today", "youtube") && !Places.IsTab("My essay - Google", "google") && Places.IsWindow("Essay - Word", "word") && Places.IsWindow("Calculator", "calculator") && !Places.IsWindow("How to use Word at school", "word"));
        Is("searches the whole web with a key", FakeBrave());
        string kf = Web.KeyFile; Web.KeyFile = Path.GetFullPath(Path.Combine(dir, "key.bin")); Web.SaveKey("abc-123"); bool kept = Web.HasKey && Web.Key == "abc-123" && !System.Text.Encoding.UTF8.GetString(File.ReadAllBytes(Web.KeyFile)).Contains("abc"); Web.SaveKey(""); Is("keeps a search key encrypted, and removes it", kept && !Web.HasKey); Web.KeyFile = kf;
        l = new Life(null); l.S.Walks = true; foreach (var t in new[] { "Finish science project", "Buy milk", "Call the dentist" }) l.S.Todos.Add(new Todo { Text = t, Done = t == "Buy milk" }); l.S.Reminders.Add(new Reminder { Text = "water the plants", At = DateTime.Today.AddHours(42) });
        Ui.Theme(0); var menu = new ContextMenuStrip(); var pet = new Pet(l, menu, Ui.K); pet.Say("x", Mood.Happy); var w = new Main(l, pet) { Pinned = true, Location = new Point(-3000, 0) }; pet.WindowOpen = () => false; w.Show(); w.Location = new Point(-3000, 0); Wait(0.3);
        w.Submit("what's 18% of 1250"); w.Submit("what time is it"); Wait(0.2); Save(w, Path.Combine(dir, "today.png")); foreach (var t in new[] { "Style", "AI", "Pilot", "Setup" }) { w.Controls.OfType<Panel>().SelectMany(p => p.Controls.OfType<Pill>()).First(b => b.Text == t).PerformClick(); Wait(0.2); Save(w, Path.Combine(dir, t.ToLower() + ".png")); }
        l.S.Cloud = Cloud.On = true; w.Controls.OfType<Panel>().SelectMany(p => p.Controls.OfType<Pill>()).First(b => b.Text == "AI").PerformClick(); Wait(0.3); Save(w, Path.Combine(dir, "online.png")); l.S.Cloud = Cloud.On = false;
        pet.Show(); Wait(0.4); pet.Say("20 minutes done! Take 5.", Mood.Dance); using (var b = pet.Render()) b.Save(Path.Combine(dir, "pet.png")); Wait(6.5); pet.WalkNow(); Is("floats around", pet.Mood == Mood.Walk); pet.Stay(); Is("stops when pressed", pet.Mood == Mood.Stand); Wait(8); Is("stays put after a press", pet.Mood != Mood.Walk);
        var p2 = System.Diagnostics.Process.GetCurrentProcess(); Console.WriteLine("memory " + p2.PrivateMemorySize64 / 1048576 + " MB"); Console.WriteLine("failures: " + bad); return bad;
    }
    public static int Hearing(string dir) { Hears(dir); return bad; }
    /// Two of Windows' own voices say things, and only its name should wake it.
    static void Hears(string dir) {
        int woke = 0, woken = 0, said = 0, wrong = 0; string f = Path.Combine(dir, "say.wav");
        foreach (var v in new[] { "Microsoft David Desktop", "Microsoft Zira Desktop" }) foreach (var t in new[] { "+hey sarathi", "+okay sarathi", "+hey sah ruh thee", "+sarathi", "+sah ruh thee", "-sarah", "-saturday", "-sorry", "-strategy", "-i saw sarah there yesterday", "-can you pass me the salt please", "-she is already there", "-so are they coming tonight", "-the party starts at three", "-sir, the taxi is here", "-that is a really good idea", "-i will call you after lunch", "-sorry, that was my fault", "-hey everybody, listen", "-okay so are we ready", "-hi there, how are you", "-the safari was great", "-hey sarah, how are you", "-okay sorry about that", "-what time is the train on saturday", "-hey siri, play some music", "-the weather is nice today and we should go outside" }) {
            try { using (var m = new System.Speech.Synthesis.SpeechSynthesizer()) { m.SelectVoice(v); m.SetOutputToWaveFile(f); var pb = new System.Speech.Synthesis.PromptBuilder(); pb.AppendBreak(TimeSpan.FromMilliseconds(500)); pb.AppendText(t.Substring(1)); pb.AppendBreak(TimeSpan.FromMilliseconds(700)); m.Speak(pb); } woke = 0; using (var e = new Ear(f)) { e.Woke = () => woke++; e.Heard = h => Console.WriteLine("       " + t + " => " + h); e.Finish(); } } catch (Exception x) { Console.WriteLine("     no speech here: " + x.Message); return; }
            if (t[0] == '+') { said++; if (woke > 0) woken++; } else if (woke > 0) { wrong++; Console.WriteLine("     woke for: " + t); }
        }
        Console.WriteLine("     woke " + woken + " of " + said + " times, and " + wrong + " times by mistake"); Is("wakes to its name only", woken >= said - 3 && wrong == 0);
    }
    /// A stand-in for Brave Search, answering as its documentation describes.
    static bool FakeBrave() {
        var s = new System.Net.Sockets.TcpListener(System.Net.IPAddress.Loopback, 0); s.Start(); string got = ""; string real = Web.BraveUrl;
        new Thread(() => { try { using (var c = s.AcceptTcpClient()) using (var n = c.GetStream()) { var b = new byte[8192]; got = System.Text.Encoding.ASCII.GetString(b, 0, n.Read(b, 0, b.Length)); string j = "{\"grounding\":{\"generic\":[{\"url\":\"https://example.org/x\",\"title\":\"X\",\"snippets\":[\"one\",\"two\"]}]},\"sources\":{}}"; var r = System.Text.Encoding.ASCII.GetBytes("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: " + j.Length + "\r\nConnection: close\r\n\r\n" + j); n.Write(r, 0, r.Length); } } catch (Exception) { } }) { IsBackground = true }.Start();
        try { Web.BraveUrl = "http://127.0.0.1:" + ((System.Net.IPEndPoint)s.LocalEndpoint).Port + "/"; Web.TestKey = "test"; var f = Web.Look("who made x & y", 500); return f.Notes.Count == 1 && f.Notes[0].Text == "one\ntwo" && f.Warning == null && got.Contains("X-Subscription-Token: test") && got.Contains("q=who%20made%20x%20%26%20y"); } finally { Web.BraveUrl = real; Web.TestKey = null; s.Stop(); }
    }
    /// SARATHI.exe --web AI-folder question... : looks each one up for real.
    public static int OnWeb(string[] q) {
        foreach (var x in q) { if (!Web.Wants(x)) { Console.WriteLine("Q " + x + "\n  stays on this PC"); continue; } var t = System.Diagnostics.Stopwatch.StartNew(); List<Note> n; string a; try { a = Main.Think(x, true, s => { }, out n); } catch (Exception e) { a = "ERROR " + e; n = null; } Console.WriteLine("Q " + x + "\nA " + a + "\n  " + t.Elapsed.TotalSeconds.ToString("0.0") + "s " + (n == null ? "" : string.Join(" ", n.Select(k => k.Url)))); Thread.Sleep(1500); }
        Ai.Stop(); return 0;
    }
    /// How long until the first words of an answer are ready to be spoken.
    public static int Quick(string[] q) {
        string room = Environment.GetEnvironmentVariable("ROOM"); if (room != null) Main.Room = int.Parse(room); Voice.Quiet = true; Ai.Warm(); Thread.Sleep(6000);
        foreach (var x in q) {
            var t = System.Diagnostics.Stopwatch.StartNew(); string heard = "", a; Voice.Trace = s => { heard += s + " "; Console.WriteLine("  " + t.Elapsed.TotalSeconds.ToString("0.0") + "s says: " + s); }; Console.WriteLine("Q " + x); Voice.Next(); List<Note> n;
            try { a = Main.Think(x, Web.Wants(x), s => Voice.Follow(s, false), out n); } catch (Exception e) { a = "ERROR " + e.Message; } Voice.Follow(a, true); Func<string, string> l = s => new string(s.Where(char.IsLetterOrDigit).ToArray()); string whole = Voice.Clean(a.Length > 900 ? a.Substring(0, 900) : a);
            Console.WriteLine("  " + t.Elapsed.TotalSeconds.ToString("0.0") + "s finished, " + (l(heard) == l(whole) ? "spoken in full, once" : "WRONG spoken: " + heard + " written: " + whole));
        }
        Ai.Stop(); return 0;
    }
    public static int Ask(string[] q) {
        foreach (var x in q) { var t = System.Diagnostics.Stopwatch.StartNew(); double first = 0; string a; try { a = Ai.Ask(x, s => { if (first == 0) first = t.Elapsed.TotalSeconds; }); } catch (Exception e) { a = "ERROR " + e.Message; } Console.WriteLine("Q " + x + "\nA " + a.Replace("\n", " ") + "\n  first word " + first.ToString("0.0") + "s, done " + t.Elapsed.TotalSeconds.ToString("0.0") + "s, AI memory " + Math.Round(Ai.ServerMb) + " MB"); }
        Ai.Stop(); return 0;
    }
}
}
