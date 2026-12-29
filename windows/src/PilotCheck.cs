using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Text;
using System.Threading;
using System.Windows.Forms;

namespace Sarathi {
/// Checks for Pilot mode. --pilot tests\pilot.txt, --pilot tests\pilot-screens.txt half AI-folder, --pilotform folder.
static class PilotCheck {
    static int bad; static void Is(string what, bool ok) { Console.WriteLine((ok ? "ok   " : "FAIL ") + what); if (!ok) bad++; }
    static bool Known(string x) { return Rules.Parse(x) != null; }

    public static int File(string path, int half) {
        var lines = System.IO.File.ReadAllLines(path, Encoding.UTF8).Where(l => l != "" && !l.StartsWith("#")).ToList(); int ok = 0, all = 0; var arrow = new[] { " => " };
        if (!lines.Any(l => l.StartsWith("@"))) {
            foreach (var l in lines) { var p = l.Split(arrow, StringSplitOptions.None); string got = string.Join(" ; ", PilotRules.Steps(p[0]).Select(s => s.Key)); bool w = PilotRules.Wants(p[0], Known) || Desk.Parse(p[0]) != null; all++;   // some of these no longer need Pilot mode
                if (got == p[1] && w) ok++; else Console.WriteLine("MISS " + p[0] + "\n  want " + p[1] + "\n  got  " + got + " wants " + w); }
            Console.WriteLine(ok + "/" + all + " right"); return ok == all ? 0 : 1;
        }
        if (lines.Any(l => l.StartsWith("? ") && l.Contains(": "))) return Jobs(lines, half);
        Scr scr = null; int n = -1; var t = System.Diagnostics.Stopwatch.StartNew();
        foreach (var l in lines) {
            if (l.StartsWith("@ ")) { var p0 = l.Substring(2).Split(new[] { " | " }, StringSplitOptions.None); scr = new Scr { App = p0[0], Title = p0[1] }; continue; }
            if (!l.StartsWith("? ")) { int c = l.IndexOf(' '); var x = new Thing { Kind = l.Substring(0, c), Name = l.Substring(c + 1) }; if (x.Kind == "switch") { x.On = x.Name.EndsWith(" on"); x.Name = x.Name.Substring(0, x.Name.LastIndexOf(' ')); } scr.Things.Add(x); continue; }
            n++; if (half >= 0 && n % 2 != half) continue; var p = l.Substring(2).Split(arrow, StringSplitOptions.None); var q = p[0].Split(new[] { "; already " }, StringSplitOptions.None); string got; all++;
            try { var s = PilotAi.Next(q[0], scr, q.Skip(1).ToList()).Key; got = s == null ? "finished" : s.Key; } catch (Exception e) { got = "error " + e.Message; }
            if (p[1].Split(new[] { " or " }, StringSplitOptions.None).Any(w => { var a = w.ToLower().Split('|'); var b = got.ToLower().Split('|'); return a.Length == b.Length && a.Zip(b, (i, j) => j.StartsWith(i)).All(z => z); })) ok++; else Console.WriteLine("MISS " + scr.App + " | " + p[0] + "\n  want " + p[1] + "\n  got  " + got);
        }
        Console.WriteLine(ok + "/" + all + " right, " + (t.Elapsed.TotalSeconds / Math.Max(1, all)).ToString("0.0") + "s each"); Ai.Stop(); return 0;
    }

    class Door { public string To; public List<string[]> Need; }
    /// Plays each job through in the made-up apps, up to 9 steps, and checks where it ended up.
    static int Jobs(List<string> lines, int half) {
        Func<string, string, string[]> cut = (x, y) => x.Split(new[] { y }, StringSplitOptions.None); var rooms = new Dictionary<string, Scr>(); var doors = new Dictionary<string, Door>(); string now = "";
        foreach (var l in lines) { if (l[0] == '?') continue; if (l[0] == '@') { var p = cut(l.Substring(2), " | "); now = p[0]; rooms[now] = new Scr { App = p[1], Title = p[2] }; continue; }
            int c = l.IndexOf(' '); var q = cut(l.Substring(c + 1), " -> "); string k = l.Substring(0, c); rooms[now].Things.Add(new Thing { Kind = k == "search" ? "field" : k, Search = k == "search", Name = q[0] }); if (q.Length > 1) { var d = cut(q[1], " if "); doors[now + "/" + q[0]] = new Door { To = d[0], Need = d.Skip(1).Select(x => x.Split('~')).ToList() }; } }
        int ok = 0, all = 0, steps = 0, i = 0; var t = System.Diagnostics.Stopwatch.StartNew();
        foreach (var l in lines.Where(x => x[0] == '?')) {
            if (half >= 0 && i++ % 2 != half) continue; var p = cut(l.Substring(2), " => "); int c = p[0].IndexOf(": "); string at = p[0].Substring(0, c), goal = p[0].Substring(c + 2), end = "ran out of steps"; var did = new List<string>(); all++;
            Func<string, Scr> room = r => new Scr { App = rooms[r].App, Title = rooms[r].Title, Things = rooms[r].Things.Select(x => new Thing { Kind = x.Kind, Search = x.Search, Name = x.Name }).ToList() }; var s = room(at);
            for (int n = 0; n < 9; n++) {
                Step a; try { a = PilotAi.Next(goal, s, did).Key; } catch (Exception e) { end = e.Message; break; } if (a == null) { end = "stopped"; break; } steps++;
                if (a.Kind == "click") { did.Add("pressed " + a.Text); Door d; if (doors.TryGetValue(at + "/" + a.Text, out d) && d.Need.All(w => s.Things.Any(x => x.Name == w[0] && (x.Value ?? "").ToLower().Contains(w[1])))) s = room(at = d.To); }
                else if (a.Kind == "type") { did.Add("typed \"" + a.Text + "\" in " + a.Field); var x = s.Things.FirstOrDefault(z => z.Name == a.Field); if (x != null) { x.Value = a.Text; s.Focus = x; } } else did.Add(a.Key);
            }
            if (cut(p[1], " or ").Contains(at) && end == "stopped") ok++; else Console.WriteLine("MISS " + p[0] + " | ended in " + at + " | " + end + " | " + string.Join("; ", did));
        }
        Console.WriteLine(ok + "/" + all + " jobs finished, " + steps + " steps, " + (t.Elapsed.TotalSeconds / Math.Max(1, steps + all)).ToString("0.0") + "s each, AI memory " + Ai.ServerMb.ToString("0") + " MB"); Ai.Stop(); return 0;
    }
    /// Drives real apps on a real desktop: --pilotreal "open Calculator and add 12 and 30" ... Says no to anything risky.
    public static int Real(string[] jobs) {
        var life = new Life(null); foreach (var j in jobs) { var p = new Pilot { Minds = false, Pace = 150, Sure = q => { Console.WriteLine("  asked: " + q); return false; }, OpenApp = n => Pc.Do(n[0] == '?' ? new Act("search", n.Substring(1)) : new Act("open", n), life, q => false, q => { }) }; string r = ""; var t = new Thread(() => r = p.Run(PilotRules.Steps(j))); t.SetApartmentState(ApartmentState.STA); t.Start(); while (t.IsAlive) { Application.DoEvents(); Thread.Sleep(20); } Console.WriteLine(j + "\n  -> " + r + "\n  " + Pilot.Seen()); } return 0;
    }

    /// The window the test drives, as a program of its own. It reports what happened to it, one line each.
    public static int Target() {
        var f = new Form { Text = "Test form", ClientSize = new Size(440, 360), StartPosition = FormStartPosition.Manual, Location = new Point(200, 200) }; Action<string> tell = s => { Console.Out.WriteLine(s); Console.Out.Flush(); };
        Func<string, int, int, Button> button = (t, x, y) => { var b = new Button { Text = t, Bounds = new Rectangle(x, y, 95, 26) }; b.Click += delegate { tell("tap " + b.Text); }; f.Controls.Add(b); return b; };
        button("Save", 10, 10); button("Send", 110, 10); button("Delete All", 210, 10); button("Print", 310, 10).Enabled = false; var dark = new CheckBox { Text = "Dark mode", Bounds = new Rectangle(10, 45, 140, 24) }; dark.CheckedChanged += delegate { tell("dark " + dark.Checked); }; f.Controls.Add(dark);
        var name = new TextBox { Text = "old", AccessibleName = "Name", Bounds = new Rectangle(10, 75, 180, 24) }; var find = new TextBox { AccessibleName = "Search", Bounds = new Rectangle(200, 75, 180, 24) }; var page = new TextBox { Multiline = true, Text = "Before.", AccessibleName = "Page", Bounds = new Rectangle(10, 105, 370, 70) };
        name.TextChanged += delegate { tell("name " + name.Text); }; find.TextChanged += delegate { tell("find " + find.Text); }; page.TextChanged += delegate { tell("page " + page.Text); }; f.Controls.AddRange(new Control[] { name, find, page });
        int k = 0; foreach (var t in new[] { "One", "Two", "Three", "Zero", "Plus", "Equals" }) { button(t, 10 + k % 4 * 100, 185 + k / 4 * 30); k++; } f.Controls.Add(new Label { Text = "Display is 42", Bounds = new Rectangle(10, 250, 200, 20) });
        var map = new Panel { AccessibleName = "", Bounds = new Rectangle(230, 240, 180, 60) }; map.Paint += (o, e) => { e.Graphics.FillRectangle(Brushes.LightGray, 10, 10, 150, 36); e.Graphics.DrawString("Open Map", new Font("Segoe UI", 12), Brushes.Black, 40, 16); }; map.MouseClick += (o, e) => tell("tap " + (new Rectangle(10, 10, 150, 36).Contains(e.Location) ? "painted" : "missed")); f.Controls.Add(map);
        f.MouseDown += (o, e) => tell("tap the bare window at " + e.X + "," + e.Y);
        f.Shown += delegate { tell("ready " + f.Handle.ToInt64()); };
        new Thread(() => { string l; while ((l = Console.In.ReadLine()) != null) f.BeginInvoke((Action)(() => { f.Controls.Add(new TextBox { UseSystemPasswordChar = true, Bounds = new Rectangle(10, 280, 100, 24) }); tell("secret"); })); f.BeginInvoke((Action)f.Close); }) { IsBackground = true }.Start(); Application.Run(f); return 0;
    }
    /// Drives that window the same way as any other app's. It proves what gets pressed, and what doesn't.
    public static int Form0(string dir) {
        Directory.CreateDirectory(dir); var taps = new List<string>(); string dark = "", name = "", find = "", page = ""; bool hidden = false; IntPtr h = IntPtr.Zero; var watch = System.Diagnostics.Stopwatch.StartNew();
        var child = System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(Application.ExecutablePath, "--pilotwindow") { UseShellExecute = false, RedirectStandardInput = true, RedirectStandardOutput = true });
        child.OutputDataReceived += (o, e) => { string l = e.Data ?? ""; int c = l.IndexOf(' '); string v = c < 0 ? "" : l.Substring(c + 1); if (l.StartsWith("tap ")) taps.Add(v); else if (l.StartsWith("dark ")) dark = v; else if (l.StartsWith("name ")) name = v; else if (l.StartsWith("find ")) find = v; else if (l.StartsWith("page ")) page = v; else if (l.StartsWith("ready ")) h = (IntPtr)long.Parse(v); else if (l == "secret") hidden = true; }; child.BeginOutputReadLine();
        while (h == IntPtr.Zero && watch.Elapsed.TotalSeconds < 10) Thread.Sleep(50);
        var menu = new ContextMenuStrip(); var pet = new Pet(new Life(null), menu, Ui.K); pet.Show(); var asked = new List<string>(); bool answer = false; int high = int.MaxValue;
        var p = new Pilot { Minds = false, Pace = 120, Sure = q => { asked.Add(q); return answer; }, Fly = r => pet.BeginInvoke((Action)(() => pet.FlyOver(r))), Status = s => pet.BeginInvoke((Action)(() => { if (s != "") pet.Tell(s); })) };
        Func<string, string> go = q => { string r = null; var t0 = System.Diagnostics.Stopwatch.StartNew(); var t = new Thread(() => r = p.Run(PilotRules.Steps(q), h)) { IsBackground = true }; t.Start(); while (t.IsAlive) { Application.DoEvents(); high = Math.Min(high, pet.At.Y); Thread.Sleep(5); } Thread.Sleep(80); Console.WriteLine("     " + q + " -> " + r + "   [window got: " + string.Join(", ", taps) + "] " + t0.ElapsedMilliseconds + " ms"); Console.Out.Flush(); return r; };
        go("click Save"); Is("presses a button", taps.SequenceEqual(new[] { "Save" }) && asked.Count == 0); string no = go("click Send"); Is("asks before sending, and takes no for an answer", taps.Count == 1 && asked.Count == 1 && no.Contains("didn't press")); answer = true; go("click Delete All"); Is("goes ahead after a yes", taps.LastOrDefault() == "Delete All" && asked.Count == 2);
        Is("greyed-out buttons are explained", go("click Print").Contains("greyed out")); Is("missing buttons are explained", go("click Banana").Contains("can't find"));
        taps.Clear(); string far = go("click Open Map"); if (Sight.Locked) Console.WriteLine("     (this PC is locked, so real clicks can't be tested)"); else Is("clicks a button that's only painted", far.Contains("on the screen") && taps.SequenceEqual(new[] { "painted" }));
        go("turn on dark mode"); Is("switches on", dark == "True"); go("turn on dark mode"); Is("leaves it on", dark == "True"); go("untick dark mode"); Is("switches off", dark == "False");
        go("type Asha in the name field"); Is("fills a box", name == "Asha"); go("type lofi in the search box"); Is("finds the search box", find == "lofi"); go("type \" After, with commas and more.\" in the page field"); Is("adds to a page without losing what's there", page == "Before. After, with commas and more.");
        taps.Clear(); string sum = go("calculate 12 + 30"); Is("uses a calculator and reads the answer", taps.SequenceEqual(new[] { "One", "Two", "Plus", "Three", "Zero", "Equals" }) && sum.Contains("The answer is 42"));
        // many steps from one answer, each done as soon as its line is written
        Func<string, string, string> num = (q, word) => { var l = q.Split('\n').FirstOrDefault(x => x.Contains("\"" + word + "\"")); return l == null ? "0" : l.Split(' ')[0]; }; bool early = false; int briefs = 0; p.Pace = 60; taps.Clear();
        p.Scribe = (q, part) => { briefs++; if (q.Contains("pressed Save")) return "done: Saved it and wrote the number"; part("click " + num(q, "Save") + "\n"); for (int i = 0; i < 60 && !early; i++) { Thread.Sleep(100); early = taps.Contains("Save"); } return "click " + num(q, "Save") + "\nHere is what I will do:\ntype " + num(q, "Name") + ": Asha (number)\nlook"; };
        string many = go("pilot: fill it in for 98765 43210"); Is("does each step while the next is being written", early && taps.SequenceEqual(new[] { "Save" })); Is("types the number you gave, which the AI never saw", name == "Asha 98765 43210"); Is("looks again and says when it's done", briefs == 2 && many.Contains("Saved it and wrote the number"));
        taps.Clear(); p.Scribe = (q, part) => "click " + num(q, "Save") + "\nclick 99\nrm -rf /\nlook"; go("pilot: loop"); Is("lines that aren't steps are ignored, and it can't loop for ever", taps.Count > 0 && taps.Count <= 4);
        answer = false; taps.Clear(); int was = asked.Count; p.Scribe = (q, part) => "click " + num(q, "Send"); go("pilot: post it"); Is("still asks before sending", taps.Count == 0 && asked.Count == was + 1);
        taps.Clear(); p.Scribe = (q, part) => null; p.Think = (g, s, d) => new KeyValuePair<Step, string>(d.Count == 0 ? new Step("click", "Save") : null, ""); go("pilot: keep it"); Is("falls back when the online AI doesn't answer", taps.SequenceEqual(new[] { "Save" }));
        int turns = 0; string told = ""; p.Always = () => new List<string> { "Always be brief" }; p.Scribe = (q, part) => { told = q; if (++turns > 1) return "done: All finished"; new Thread(() => { Thread.Sleep(400); p.Stop("You moved the mouse, so I stopped."); }) { IsBackground = true }.Start(); return "click " + num(q, "Save") + "\nlook"; };
        taps.Clear(); string half = go("pilot: keep it all"); bool can = p.CanCarryOn; string rest = null; var tc = new Thread(() => rest = p.CarryOn()) { IsBackground = true }; tc.Start(); while (tc.IsAlive) { Application.DoEvents(); Thread.Sleep(5); } Console.WriteLine("     carry on -> " + rest); Is("can carry on after you've taken over", half.Contains("carry on") && can && rest.Contains("All finished")); Is("remembers what was done, and what you always want", told.Contains("They always want this: Always be brief") && (taps.Count == 0 || told.Contains("pressed Save"))); p.Always = () => new List<string>();
        p.Scribe = null; p.Strides = false;
        // you do it once, then it does the same
        Lesson got = null; string shown = ""; Action<string> watchMe = n => { var x = new Hands(h); x.Front(); Thread.Sleep(150); var b = x.S.Things.First(z => z.Name == n && z.Kind != "text").Box; p.Clicked(new Point(b.X + b.Width / 2, b.Y + b.Height / 2)); Console.WriteLine("     clicked " + n + ", saw " + p.Seen); };
        var tl = new Thread(() => { p.Learn("keep it"); watchMe("Name"); p.Run(PilotRules.Steps("type Zara Khan in the name field"), h); watchMe("Save"); watchMe("Dark mode"); got = p.Learned(); }) { IsBackground = true }; tl.Start(); while (tl.IsAlive) { Application.DoEvents(); Thread.Sleep(5); }
        shown = got == null ? "nothing" : string.Join(" / ", got.Steps.Where(s => !s.StartsWith("open "))); Console.WriteLine("     it learned: " + shown); if (!Sight.Locked) { Is("learns a job from your clicks", shown == "type \"Zara Khan\" in the Name field / click \"Save\" / click \"Dark mode\"" && !p.Learning);
            name = ""; dark = ""; taps.Clear(); go("pilot: " + string.Join(" then ", (got ?? new Lesson("")).Steps.Where(s => !s.StartsWith("open ")).Select(s => s.Replace("Zara Khan", "Zara K")))); Is("and does it again", name == "Zara K" && taps.SequenceEqual(new[] { "Save" }) && dark != ""); }
        p.Pace = 700; p.Think = (g, s, d) => new KeyValuePair<Step, string>(d.Count == 0 ? new Step("click", "Save") : null, ""); taps.Clear(); go("pilot: keep my work"); Is("an AI's step works the same way", taps.SequenceEqual(new[] { "Save" })); Is("the genie flies to the button", high < 300 * Ui.K); p.Pace = 120;
        using (var b = pet.Render()) b.Save(Path.Combine(dir, "pilot-pet.png"));
        answer = false; taps.Clear(); p.Think = (g, s, d) => new KeyValuePair<Step, string>(new Step("click", "Save") { Guess = true }, ""); go("pilot: guess"); Is("the tiny AI's guess waits for a yes", taps.Count == 0 && asked.Last().Contains("I think you mean \"Save\""));
        taps.Clear(); p.Think = (g, s, d) => new KeyValuePair<Step, string>(new Step("click", "Send"), ""); go("pilot: do it"); Is("an AI's risky step still asks", taps.Count == 0); p.Think = (g, s, d) => new KeyValuePair<Step, string>(new Step("click", "Save"), ""); go("pilot: loop"); Is("an AI that repeats itself is stopped", taps.SequenceEqual(new[] { "Save" }));
        taps.Clear(); p.Pace = 900; new Thread(() => { Thread.Sleep(500); p.Stop("Stopped."); }) { IsBackground = true }.Start(); go("click Save"); Is("stops before the press", taps.Count == 0); p.Pace = 120;
        child.StandardInput.WriteLine("secret"); child.StandardInput.Flush(); for (int i = 0; i < 40 && !hidden; i++) Thread.Sleep(50); Is("won't touch a window with a password box", go("click Save").Contains("password") && taps.Count == 0);
        Is("talks to an online AI the way its documentation says", FakeOnline()); child.StandardInput.Close(); if (!child.WaitForExit(3000)) child.Kill(); pet.Close(); Console.WriteLine("failures: " + bad); return bad;
    }
    /// A stand-in for OpenRouter, answering as its documentation describes.
    static bool FakeOnline() {
        var l = new System.Net.Sockets.TcpListener(System.Net.IPAddress.Loopback, 0); l.Start(); string got = "";
        new Thread(() => { try { using (var c = l.AcceptTcpClient()) using (var n = c.GetStream()) { var b = new byte[65536]; int k; while (!got.Contains("\r\n\r\n") || got.Length < got.IndexOf("\r\n\r\n") + 4 + int.Parse(System.Text.RegularExpressions.Regex.Match(got, @"Content-Length: (\d+)").Groups[1].Value)) { if ((k = n.Read(b, 0, b.Length)) <= 0) break; got += Encoding.UTF8.GetString(b, 0, k); }
            string j = "{\"model\":\"x\",\"choices\":[{\"message\":{\"role\":\"assistant\",\"content\":\"{\\\"step\\\":\\\"type in Search\\\",\\\"words\\\":\\\"lions\\\"}\"}}]}"; var r = Encoding.UTF8.GetBytes("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: " + j.Length + "\r\nConnection: close\r\n\r\n" + j); n.Write(r, 0, r.Length); } } catch (Exception) { } }) { IsBackground = true }.Start();
        try { Cloud.Test = new List<Cloud.Shop> { new Cloud.Shop("openrouter", "Fake", "http://127.0.0.1:" + ((System.Net.IPEndPoint)l.LocalEndpoint).Port, "", "x") }; PilotAi.TestKey = "test"; var s = new Scr { App = "Zoo", Title = "Zoo" }; s.Things.Add(new Thing { Kind = "field", Name = "Search" }); s.Things.Add(new Thing { Kind = "text", Name = "Card 4111 1111 1111 1111, sam@example.org" });
            var a = PilotAi.Online("find lions", s, new List<string>()); return a.Key == "type|lions|Search" && got.Contains("Authorization: Bearer test") && got.Contains("\"data_collection\":\"deny\"") && got.Contains("json_schema") && !got.Contains("4111") && !got.Contains("sam@"); }
        catch (Exception e) { Console.WriteLine(e.Message); return false; } finally { Cloud.Test.Clear(); PilotAi.TestKey = null; l.Stop(); }
    }
}
}
