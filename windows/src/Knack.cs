using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;
using Microsoft.Win32;

namespace Sarathi {
/// "Discord keeps launching by itself": works out which of Windows' own pages or tools you need, opens it, and remembers for next time.
/// The AI only ever picks a name from this list. It can't make up steps of its own.
public static class Knack {
    const RegexOptions O = RegexOptions.IgnoreCase; public const string None = "none of these";
    static readonly string[,] List = {
        {"wifi","network-wifi"},{"bluetooth","bluetooth"},{"mobile hotspot","network-mobilehotspot"},{"vpn","network-vpn"},{"background picture","personalization-background"},{"colours and dark mode","colors"},{"themes","themes"},{"lock screen","lockscreen"},{"taskbar","taskbar"},{"start menu","personalization-start"},{"night light","nightlight"},{"sound","sound"},{"display size and brightness","display"},{"text size","easeofaccess-display"},
        {"mouse and pointer","mousetouchpad"},{"touchpad","devices-touchpad"},{"keyboard and typing","typing"},{"accessibility","easeofaccess"},{"battery and sleep","powersleep"},{"notifications","notifications"},{"do not disturb","quiethours"},{"sign-in, PIN and password","signinoptions"},{"your account","yourinfo"},{"date and time","dateandtime"},{"language and region","regionlanguage"},{"default apps and browser","defaultapps"},{"installed apps","appsfeatures"},{"startup apps","startupapps"},
        {"multitasking and snapping windows","multitasking"},{"clipboard history","clipboard"},{"storage and disk space","storagesense"},{"windows update","windowsupdate"},{"printers and scanners","printers"},{"camera permission","privacy-webcam"},{"microphone permission","privacy-microphone"},{"location permission","privacy-location"},{"privacy","privacy"},{"security and antivirus","windowsdefender"},{"about this computer","about"},{"projecting to a TV or screen","project"},{"show file extensions","!ext"},{"show hidden files","!hidden"},{"task manager","!tasks"} };
    static IEnumerable<string> Names { get { return Enumerable.Range(0, List.GetLength(0)).Select(i => List[i, 0]); } }
    static readonly string[] Shown = { "i can't hear anything", "sound", "make the letters easier to read", "text size", "the clock is wrong", "date and time", "bake me a cake", None, "discord keeps launching by itself", "startup apps", "why is my laptop so slow", "task manager", "write a film script", None, "open pdfs in acrobat", "default apps and browser" };

    // --- what it has learned
    static Dictionary<string, string> known; static readonly object gate = new object(); static string Kept { get { return Path.Combine(Life.Folder, "learned.json"); } }
    static Dictionary<string, string> Known { get { if (known == null) try { known = new JavaScriptSerializer().Deserialize<Dictionary<string, string>>(File.ReadAllText(Kept)); } catch (Exception) { } return known ?? (known = new Dictionary<string, string>()); } }
    static string Tidy(string s) { return Rules.Tidy(s).ToLower(); }
    static void Learn(string s, string page) { lock (gate) { if (Known.Count > 500) Known.Clear(); Known[Tidy(s)] = page; try { File.WriteAllText(Kept, new JavaScriptSerializer().Serialize(Known)); } catch (IOException) { } } }

    /// "show file extensions", "hide hidden files", or something it has learned. Null when it has to think.
    public static string Quick(string text) {
        string t = Tidy(text), p; var m = Regex.Match(t, @"^(show|unhide|turn on|enable|hide|turn off|disable|stop showing)(?: me)?(?: the| my| all)? (?:(file(?: ?name)? (?:extensions?|endings?))|(hidden (?:files?|folders?|items)(?: and (?:files|folders))?))(?: (?:in|on) .+)?$", O);
        if (m.Success) return (m.Groups[2].Success ? "show file extensions" : "show hidden files") + (Regex.IsMatch(m.Groups[1].Value, "^(?:hide|turn off|disable|stop)") ? " off" : ""); lock (gate) return Known.TryGetValue(t, out p) ? p : null;
    }
    /// True when Sarathi isn't sure what you meant, so it's worth asking the AI for the right page.
    public static bool Wonders(string text, Act a) {
        if (a.Skill == "draw" || a.Skill == "knack") return false;
        if (Regex.IsMatch(text, @"^(?:please )?(?:add|set up|connect|install) (?:an?|my|the|another|new)\b.*\b(?:keyboard|language|printer|scanner|fingerprint|face|user|account)$", O)) return true;
        if (Rules.Parse(text) != null || text.Length > 160) return false; if (a.Skill == "brightness") return !Regex.IsMatch(text, @"\b(?:bright|dim|dark|light)", O); if (a.Skill == "unsure") return true; if (a.Skill == "no") return !Regex.IsMatch(text, @"^(?:please )?(?:delete|call|phone|pay|book|order|buy|post|send)\b", O);
        if (a.Skill == "settings") return true; if (a.Skill == "ask") return !Regex.IsMatch(text, @"\?$|^(?:what|who|when|where|which|how|is|are|do|does|did|can|could|will|would|tell|explain|write|give|translate|summari|hi|hello|hey|thank)", O); double sure; Brain.Tiny.Guess(text, out sure); return sure < 0.6;
    }
    /// The page for something you said, or null. Call it away from the window's thread.
    public static string Find(string text) {
        string q = Quick(text); if (q != null) return q; if (!Ai.Ready) return null;
        string r; try { r = Ai.Pick("You know every setting on a Windows computer. Someone says what they want or what's bothering them. Reply with the one page or tool where that can be changed or seen, copied exactly from the list. People rarely use the page's name, so think about what they mean. Only when it has nothing to do with the computer itself, reply: " + None + "\nPages: " + string.Join("; ", Names) + "; " + None, Shown, text, Names.Concat(new[] { None }).ToArray()); } catch (Exception) { return null; }
        if (r == null || r == None) return null; if (r.StartsWith("show ")) return Regex.IsMatch(text, @"\b(?:hide|stop|don't|off|without|remove)\b", O) ? r + " off" : r; Learn(text, r); return r;
    }
    /// The request, better understood when that's possible.
    public static Act Better(string text, Act a) { if (!Wonders(text, a)) return a; string p = Find(text); return p == null ? a : new Act("knack", p); }

    [DllImport("shell32.dll")] static extern void SHChangeNotify(int e, uint f, IntPtr a, IntPtr b);
    public static string Do(string page) {
        bool off = page.EndsWith(" off"); string n = off ? page.Substring(0, page.Length - 4) : page, to = null; for (int i = 0; i < List.GetLength(0); i++) if (List[i, 0] == n) to = List[i, 1]; if (to == null) return "I don't know that page.";
        if (to == "!tasks") { Pc.Go("taskmgr.exe"); return "Here's Task Manager. The busiest apps are at the top when you click CPU or Memory."; }
        if (to[0] == '!') { using (var k = Registry.CurrentUser.CreateSubKey(@"Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced")) { if (to == "!ext") k.SetValue("HideFileExt", off ? 1 : 0, RegistryValueKind.DWord); else k.SetValue("Hidden", off ? 2 : 1, RegistryValueKind.DWord); } SHChangeNotify(0x8000000, 0, IntPtr.Zero, IntPtr.Zero); string w = to == "!ext" ? "file endings like .txt" : "hidden files"; return (off ? "Hiding " : "Showing ") + w + " now. A folder that's already open needs F5 first."; }
        Pc.Go(to == "windowsdefender" ? "windowsdefender:" : "ms-settings:" + to); return "Here's " + n + " in Settings. You can change it there.";
    }
}
}
