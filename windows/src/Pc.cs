using System;
using System.Collections.Generic;
using System.Data.OleDb;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Linq;
using System.Management;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Windows.Forms;

namespace Sarathi {
/// What Sarathi can do to this PC. Nothing here deletes, pays, posts or sends anything.
public static class Pc {
    [DllImport("user32.dll")] static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
    [DllImport("user32.dll")] static extern bool LockWorkStation();
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr w, out uint pid);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr w, int how);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr w, System.Text.StringBuilder s, int n);

    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class DeviceEnumerator { }
    [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IDevices { int NotImpl1(); [PreserveSig] int GetDefaultAudioEndpoint(int flow, int role, out IDevice d); }
    [Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IDevice { [PreserveSig] int Activate(ref Guid id, int ctx, IntPtr p, [MarshalAs(UnmanagedType.IUnknown)] out object o); }
    [Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IVolume {
        int a(); int b(); int c(); int d(); [PreserveSig] int SetMasterVolumeLevelScalar(float v, ref Guid ctx); int e(); [PreserveSig] int GetMasterVolumeLevelScalar(out float v); int f(); int g(); int h(); int i(); [PreserveSig] int SetMute([MarshalAs(UnmanagedType.Bool)] bool m, ref Guid ctx); }

    static void Key(byte k) { keybd_event(k, 0, 1, UIntPtr.Zero); keybd_event(k, 0, 3, UIntPtr.Zero); }
    static bool SetVolume(int percent) {
        try {
            IDevice d; if (((IDevices)new DeviceEnumerator()).GetDefaultAudioEndpoint(0, 1, out d) != 0) return false;
            var id = typeof(IVolume).GUID; object o; if (d.Activate(ref id, 1, IntPtr.Zero, out o) != 0) return false;
            var none = Guid.Empty; var v = (IVolume)o; v.SetMute(false, ref none); return v.SetMasterVolumeLevelScalar(percent / 100f, ref none) == 0;
        } catch (COMException) { return false; } catch (InvalidCastException) { return false; }
    }
    static string Brightness(string how, int n) {
        try {
            int now = 50; var scope = new ManagementScope(@"root\wmi");
            using (var q = new ManagementObjectSearcher(scope, new ObjectQuery("SELECT CurrentBrightness FROM WmiMonitorBrightness"))) foreach (ManagementObject m in q.Get()) now = Convert.ToInt32(m["CurrentBrightness"]);
            int to = Math.Max(5, Math.Min(100, how == "up" ? now + 20 : how == "down" ? now - 20 : n)); bool did = false;
            using (var q = new ManagementObjectSearcher(scope, new ObjectQuery("SELECT * FROM WmiMonitorBrightnessMethods"))) foreach (ManagementObject m in q.Get()) { m.InvokeMethod("WmiSetBrightness", new object[] { (uint)1, (byte)to }); did = true; }
            if (did) return "Brightness is " + to + "%.";
        } catch (ManagementException) { } catch (UnauthorizedAccessException) { } catch (COMException) { }
        return "This screen doesn't let apps change its brightness. Use its own buttons.";
    }

    public static void Go(string target) { Process.Start(new ProcessStartInfo(target) { UseShellExecute = true }); }
    static string Url(string s) { return Uri.EscapeDataString(s); }

    static readonly Dictionary<string, string> Known = new Dictionary<string, string> { {"calculator","calc.exe"},{"notepad","notepad.exe"},{"paint","mspaint.exe"},{"task manager","taskmgr.exe"},{"file explorer","explorer.exe"},{"files","explorer.exe"},{"explorer","explorer.exe"},{"settings","ms-settings:"},{"camera","microsoft.windows.camera:"},{"browser","https://www.google.com"},{"the browser","https://www.google.com"},{"control panel","control.exe"} };
    static readonly Dictionary<string, string> Pages = new Dictionary<string, string> { {"^storage$","storagesense"},{"^startup apps$","startupapps"},{"wi-?fi|internet|network","network-wifi"},{"bluetooth|headphone|pair","bluetooth"},{"airplane","network-airplanemode"},{"hotspot","network-mobilehotspot"},{"vpn","network-vpn"},{"night light|blue light","nightlight"},{"dark mode|light mode|colou?r|theme","colors"},{"wallpaper|background","personalization-background"},{"sound|volume|speaker|mic","sound"},{"display|screen|resolution","display"},{"uninstall|remove|apps?\\b","appsfeatures"},{"update","windowsupdate"},{"print","printers"},{"mouse","mousetouchpad"},{"touchpad","devices-touchpad"},{"keyboard","easeofaccess-keyboard"},{"text|font|bigger","easeofaccess-display"},{"battery|power","batterysaver"},{"storage|disk|space","storagesense"},{"language","regionlanguage"},{"time|date","dateandtime"},{"notification","notifications"},{"privacy","privacy"},{"account|password","yourinfo"},{"startup","startupapps"},{"default","defaultapps"} };

    /// Every app in the Start menu: name, and the id Windows opens it with.
    static List<KeyValuePair<string, string>> Apps() {
        var o = new List<KeyValuePair<string, string>>();
        try { dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("Shell.Application")); foreach (dynamic i in shell.NameSpace("shell:AppsFolder").Items()) o.Add(new KeyValuePair<string, string>((string)i.Name, (string)i.Path)); } catch (Exception) { }
        return o;
    }
    public static string FindApp(string name, out string id) {
        string n = name.ToLower().Trim(); id = null;
        var hit = Apps().Where(a => !Regex.IsMatch(a.Key, "uninstall|readme|help|documentation", RegexOptions.IgnoreCase)).Select(a => { string k = a.Key.ToLower(); return new { a, r = k == n ? 0 : k.StartsWith(n + " ") ? 1 : Regex.IsMatch(k, @"\b" + Regex.Escape(n) + @"\b") ? 2 : n.Length > 3 && k.Replace(" ", "").Contains(n.Replace(" ", "")) ? 3 : 9 }; }).Where(x => x.r < 9).OrderBy(x => x.r).ThenBy(x => x.a.Key.Length).FirstOrDefault();
        if (hit == null) return null; id = hit.a.Value; return hit.a.Key;
    }
    /// Whether that's an app or site I can open.
    public static bool Knows(string x) { string id, n = x.ToLower().Trim(); return !n.Contains(" mode") && (Known.ContainsKey(n) || Places.Sites.ContainsKey(n) || Pilot.Windows().Any(w => Places.IsWindow(Pilot.Name(w), n)) || FindApp(n, out id) != null); }
    public static string Open(string name, bool pilot) {
        string n = name.ToLower().Trim(), id, to, exe, y = Places.Browser(n, out exe);
        if (exe != null) { string u = Places.Address(y) ?? (Places.Sites.TryGetValue(y, out to) ? "https://" + to : Places.SearchUrl(y, "google")); try { Places.Start(u, exe); } catch (System.ComponentModel.Win32Exception) { return "I couldn't open that browser. Is it installed?"; } return "Opening " + y + " in that browser."; }
        bool another = Regex.IsMatch(n, "^(?:a |an )?(?:new|another) "); if (another) n = Regex.Replace(n, "^(?:a |an )?(?:new|another) ", "");
        // If the app has a window, use that one.
        if (!another && n.Length > 2 && !Places.Sites.ContainsKey(n)) { var w = Pilot.Windows().FirstOrDefault(x => Places.IsWindow(Pilot.Name(x), n)); if (w != IntPtr.Zero) { Places.Front(w); return "Opening " + name + ", which was already open."; } }
        if (Known.TryGetValue(n, out to)) { Places.Start(to, null); return "Opening " + name + "."; }
        string app = FindApp(n, out id); bool site = Places.Sites.TryGetValue(n, out to);
        // "google" is the website, even when Google Chrome is installed. An app with the very same name still wins.
        if (app != null && !(site && app.ToLower() != n)) { Process.Start("explorer.exe", "\"shell:AppsFolder\\" + id + "\""); return "Opening " + app + "."; }
        if (site) { if (pilot && Places.SwitchToTab(n)) return "Opening " + name + " in the tab you already had."; Places.Start("https://" + to, null); return "Opening " + name + " in your browser."; }
        string web = Places.Address(n); if (web != null) { Places.Start(web, null); return "Opening " + n + "."; }
        return "I couldn't find an app or site called " + name + ", so I didn't open anything. To look it up online, say: search for " + name;
    }
    static string Look(string q, string site) {
        string exe = null; if (!Regex.IsMatch(q, @"^(?:how|why|what|when)\b", RegexOptions.IgnoreCase)) q = Places.Browser(q, out exe);
        try { Places.Start(Places.SearchUrl(q, site), exe); } catch (System.ComponentModel.Win32Exception) { return "I couldn't open that browser. Is it installed?"; }
        return site == "directions" ? "Opening directions to " + q + "." : "Searching " + Places.Label(site) + " for \"" + q + "\".";
    }
    static string Close(string name) {
        string n = name.ToLower().Trim().Replace("microsoft ", "").Replace("google ", ""), alias;
        if (new Dictionary<string, string> { {"word","winword"},{"powerpoint","powerpnt"},{"edge","msedge"},{"browser","msedge"},{"calculator","calculatorapp"},{"paint","mspaint"},{"vs code","code"} }.TryGetValue(n, out alias)) { } else alias = n.Replace(" ", "");
        var hit = Process.GetProcesses().Where(p => { try { return p.MainWindowHandle != IntPtr.Zero && p.Id != Process.GetCurrentProcess().Id && p.ProcessName.ToLower() != "explorer" && (p.ProcessName.ToLower() == alias || (n.Length > 2 && (p.ProcessName.ToLower().Contains(alias) || Regex.IsMatch(p.MainWindowTitle, "(^|- )" + Regex.Escape(n) + "$", RegexOptions.IgnoreCase)))); } catch (Exception) { return false; } }).ToList();
        if (hit.Count == 0) return "I can't see " + name + " open.";
        foreach (var p in hit) p.CloseMainWindow();
        return "Closing " + name + ". If something isn't saved, it will ask you first.";
    }
    /// Asks Windows' own search index, so it is quick and nothing is scanned.
    public static List<string> FindFiles(string words) {
        var o = new List<string>(); var w = Regex.Matches(words.ToLower(), @"[\p{L}\p{N}]+").Cast<Match>().Select(m => m.Value).Where(x => !Regex.IsMatch(x, "^(the|my|a|an|file|files|document|called|named|on|for|of|computer|pc)$")).Take(6).ToArray();
        if (w.Length == 0) return o;
        try { using (var c = new OleDbConnection("Provider=Search.CollatorDSO;Extended Properties='Application=Windows';")) { c.Open();
            using (var q = new OleDbCommand("SELECT TOP 8 System.ItemPathDisplay FROM SystemIndex WHERE SCOPE='file:' AND " + string.Join(" AND ", w.Select(x => "System.FileName LIKE '%" + x + "%'")) + " ORDER BY System.DateModified DESC", c)) using (var r = q.ExecuteReader()) while (r.Read()) if (!r.IsDBNull(0)) o.Add(r.GetString(0)); } } catch (Exception) { }
        return o;
    }
    static string Shot() {
        string dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyPictures), "Screenshots"); Directory.CreateDirectory(dir);
        var a = SystemInformation.VirtualScreen; string f = Path.Combine(dir, "Sarathi " + DateTime.Now.ToString("yyyy-MM-dd HH.mm.ss") + ".png");
        using (var b = new Bitmap(a.Width, a.Height)) { using (var g = Graphics.FromImage(b)) g.CopyFromScreen(a.Location, Point.Empty, a.Size); b.Save(f); }
        Process.Start("explorer.exe", "/select,\"" + f + "\""); return "Saved in Pictures, Screenshots.";
    }

    /// Carries out one step and says what happened.
    public static string Do(Act a, Life life, Func<string, bool> sure, Action<string> trick) {
        string x = a.Text; var S = life.S; string extra = Desk.Do(a, S.Pilot) ?? Extras.Do(a, life); if (extra != null) return extra;
        switch (a.Skill) {
            case "help": return "Try: \"we're out of milk\", \"start a 25 minute maths timer\", \"remind me at 6pm to call sam\", \"open word\", \"set volume to 30\", \"find my essay file\", \"what's 15% of 240\", \"remember that I parked on level 3\", \"when I say movie time, volume 40 and open netflix\", \"good morning\", \"what's on my screen\", \"talk to me\", or ask me a question.";
            case "calc": return x;
            case "volume":
                if (x == "set") return SetVolume(a.N) ? "Volume is " + a.N + "%." : "I couldn't change the volume. Is a speaker connected?";
                if (x == "mute") { Key(0xAD); return "Sound switched off or back on."; }
                for (int i = 0; i < 5; i++) Key(x == "up" ? (byte)0xAF : (byte)0xAE); return x == "up" ? "Louder." : "Quieter.";
            case "brightness": return Brightness(x, a.N);
            case "media": Key(x == "next" ? (byte)0xB0 : x == "previous" ? (byte)0xB1 : (byte)0xB3); return x == "next" ? "Next one." : x == "previous" ? "Going back." : "Play or pause pressed.";
            case "lock": LockWorkStation(); return "Locked.";
            case "power":
                if (!sure(x == "sleep" ? "Put this PC to sleep now?" : x == "restart" ? "Restart this PC now? Save your work first." : "Shut down this PC now? Save your work first.")) return "OK, I left it on.";
                if (x == "sleep") Application.SetSuspendState(PowerState.Suspend, false, false); else Process.Start(new ProcessStartInfo("shutdown.exe", (x == "restart" ? "/r" : "/s") + " /t 5") { CreateNoWindow = true, UseShellExecute = false }); return "OK.";
            case "shot": return Shot();
            case "battery": { var p = SystemInformation.PowerStatus; if (p.BatteryChargeStatus.HasFlag(BatteryChargeStatus.NoSystemBattery)) return "This PC has no battery."; return "Battery: " + Math.Round(p.BatteryLifePercent * 100) + "%" + (p.PowerLineStatus == PowerLineStatus.Online ? ", plugged in." : p.BatteryLifeRemaining > 0 ? ", about " + p.BatteryLifeRemaining / 3600 + "h " + p.BatteryLifeRemaining / 60 % 60 + "m left." : ", not plugged in."); }
            case "settings": { string page = Pages.Where(p => Regex.IsMatch(x, p.Key, RegexOptions.IgnoreCase)).Select(p => p.Value).FirstOrDefault() ?? ""; Go("ms-settings:" + page); return "Here's the right page in Settings. You flip the switch."; }
            case "close": return Close(x);
            case "desktop": { dynamic sh = Activator.CreateInstance(Type.GetTypeFromProgID("Shell.Application")); sh.ToggleDesktop(); return "Desktop."; }
            case "folder": { string f = x.TrimEnd('s') == "download" ? "shell:Downloads" : x.StartsWith("doc") ? "shell:Personal" : x.StartsWith("pic") || x == "photos" ? "shell:My Pictures" : x == "music" ? "shell:My Music" : x.StartsWith("video") ? "shell:My Video" : "shell:Desktop"; Process.Start("explorer.exe", "\"" + f + "\""); return "Opening " + x + "."; }
            case "file": { var f = FindFiles(x); if (f.Count == 0) return "I couldn't find a file with \"" + x + "\" in its name."; Process.Start("explorer.exe", "/select,\"" + f[0] + "\""); return "Found " + Path.GetFileName(f[0]) + (f.Count > 1 ? ". Also: " + string.Join(", ", f.Skip(1).Take(3).Select(Path.GetFileName)) : "") + "."; }
            case "now": return x == "time" ? "It's " + DateTime.Now.ToString("h:mm tt") + "." : "It's " + DateTime.Now.ToString("dddd, d MMMM yyyy") + ".";
            case "weather": Go("https://www.google.com/search?q=" + Url(("weather " + x).Trim())); return "Here's the weather.";
            case "email": Go("mailto:?body=" + Url(x)); return "I opened a new email. Check it, add who it's for, and press Send yourself.";
            case "message": Go("https://wa.me/?text=" + Url(x)); return "I opened WhatsApp with a draft. Pick the person, fix the words, and press Send yourself.";
            case "design": Go("https://www.canva.com/search/templates?q=" + Url(x)); return "Here are free designs to start from. Pick one and change the words.";
            case "shop": Go("https://www.amazon.com/s?k=" + Url(x)); return "Here's what I found. You choose and buy.";
            case "note": { string f = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments), "Sarathi notes.txt"); File.AppendAllText(f, DateTime.Now.ToString("d MMM, HH:mm") + "  " + x + Environment.NewLine); return "Noted in Documents, \"Sarathi notes\"."; }
            case "focus": life.Focus(a.N, x); return x == "" ? S.Length + " minutes. Let's go." : S.Length + " minutes on " + x + ". Let's go.";
            case "stop": if (S.Phase == "off") return "No timer is running."; life.Stop(); return "Timer stopped.";
            case "break": life.Rest(a.N); return "Take " + a.N + " minutes.";
            case "extend": if (S.Phase == "off") return "No timer is running."; life.Extend(a.N); return a.N + " more minutes.";
            case "left": return S.Phase == "off" ? "No timer is running." : life.Clock + " left.";
            case "todo": S.Todos.Add(new Todo { Text = x }); life.Save(); return "Added \"" + x + "\" to your list.";
            case "done": { var t = life.Finish(x); return t == null ? "I can't find \"" + x + "\" on your list." : "Ticked off \"" + t.Text + "\". Nice!"; }
            case "list": { var t = S.Todos.Where(k => !k.Done).Select(k => "\u2022 " + k.Text).Concat(S.Reminders.OrderBy(r => r.At).Select(r => "\u23F0 " + r.Text + ", " + r.At.ToString("ddd h:mm tt"))).ToArray(); return t.Length == 0 ? "Your list is empty." : string.Join("\n", t); }
            case "remind": S.Reminders.Add(new Reminder { Text = x, At = a.When }); life.Save(); return "I'll remind you: " + x + ", " + (a.When.Date == DateTime.Today ? "today" : a.When.Date == DateTime.Today.AddDays(1) ? "tomorrow" : a.When.ToString("dddd d MMM")) + " at " + a.When.ToString("h:mm tt") + ".";
            case "wear": S.Outfit = x; life.Save(); return "How do I look?";
            case "trick": trick(x); return "\u266A";
            case "open": return Open(x, S.Pilot);
            case "search": { int i = x.LastIndexOf(' '); return Look(x.Substring(0, i), x.Substring(i + 1)); }
            case "no": return x == "phone" || x == "laptop" || x == "limits" ? "That's only in the Mac version for now." : Desk.IsCommand(x) && !x.ToLower().StartsWith("delete") ? (S.Pilot ? "I don't know how to do that one. Try naming the app and the button, like: open Paint and click New." : "I don't know a quick way to do that. In Pilot mode I can press the buttons myself. To turn it on, say: pilot mode on"): "I can't do that one. I never call, post, pay, book or delete for you.";
            default: return "I'm not sure what you mean. Try saying it another way, or type help.";
        }
    }

    /// While focusing, distracting apps are minimised, never closed.
    public static string HideDistraction(string list) {
        var w = GetForegroundWindow(); uint pid; GetWindowThreadProcessId(w, out pid); string name;
        try { name = Process.GetProcessById((int)pid).ProcessName.ToLower(); } catch (Exception) { return null; }
        if (name == "applicationframehost") { var s = new System.Text.StringBuilder(200); GetWindowText(w, s, 200); name = s.ToString().ToLower(); }
        var hit = list.Split(',').Select(k => k.Trim()).FirstOrDefault(k => k.Length > 2 && name.Contains(k.ToLower().Replace(" ", "")));
        if (hit != null) ShowWindow(w, 6); return hit;
    }
}
}
