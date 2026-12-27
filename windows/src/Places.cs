using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Automation;

namespace Sarathi {
/// Opening apps, websites and searches. Only things you name are ever opened: no AI chooses an address.
/// The Mac version of this is app/Places.swift.
public static class Places {
    const RegexOptions O = RegexOptions.IgnoreCase | RegexOptions.CultureInvariant;
    static Dictionary<string, string> Map(string s) { return s.Split(';').Select(x => x.Split(new[] { '=' }, 2)).ToDictionary(x => x[0], x => x[1]); }
    public static readonly Dictionary<string, string> Sites = Map("youtube=www.youtube.com;gmail=mail.google.com;google=www.google.com;github=github.com;chatgpt=chatgpt.com;claude=claude.ai;netflix=www.netflix.com;wikipedia=www.wikipedia.org;instagram=www.instagram.com;facebook=www.facebook.com;whatsapp=web.whatsapp.com;twitter=x.com;x=x.com;reddit=www.reddit.com;linkedin=www.linkedin.com;pinterest=www.pinterest.com;discord=discord.com/app;twitch=www.twitch.tv;"
        + "google docs=docs.google.com;google sheets=sheets.google.com;google slides=slides.google.com;google drive=drive.google.com;drive=drive.google.com;google classroom=classroom.google.com;classroom=classroom.google.com;google calendar=calendar.google.com;maps=maps.google.com;google maps=maps.google.com;google translate=translate.google.com;translate=translate.google.com;google photos=photos.google.com;google news=news.google.com;"
        + "spotify=open.spotify.com;canva=www.canva.com;figma=www.figma.com;amazon=www.amazon.com;flipkart=www.flipkart.com;ebay=www.ebay.com;stack overflow=stackoverflow.com;bbc=www.bbc.com;bbc news=www.bbc.com/news;duolingo=www.duolingo.com;khan academy=www.khanacademy.org;prime video=www.primevideo.com;hotstar=www.hotstar.com");

    /// Sites you can search by name: "search for shoes on flipkart".
    public const string Engines = "google maps|maps|google images|images|google news|youtube|google|wikipedia|amazon|github|spotify|reddit|netflix|flipkart|ebay|pinterest|stack ?overflow|play ?store";
    public static string Engine(string s) { string n = s.ToLower().Replace(" ", ""); return n == "googlemaps" ? "maps" : n == "googleimages" ? "images" : n == "googlenews" ? "news" : n; }
    static readonly Dictionary<string, string> Search = new Dictionary<string, string> { {"youtube","https://www.youtube.com/results?search_query="},{"wikipedia","https://en.wikipedia.org/w/index.php?search="},{"amazon","https://www.amazon.com/s?k="},{"github","https://github.com/search?q="},{"maps","https://www.google.com/maps/search/?api=1&query="},{"directions","https://www.google.com/maps/dir/?api=1&destination="},{"images","https://www.google.com/search?udm=2&q="},{"news","https://news.google.com/search?q="},{"spotify","https://open.spotify.com/search/"},
        {"reddit","https://www.reddit.com/search/?q="},{"netflix","https://www.netflix.com/search?q="},{"flipkart","https://www.flipkart.com/search?q="},{"ebay","https://www.ebay.com/sch/i.html?_nkw="},{"pinterest","https://www.pinterest.com/search/pins/?q="},{"stackoverflow","https://stackoverflow.com/search?q="},{"playstore","https://play.google.com/store/search?q="} };
    static readonly Dictionary<string, string> Labels = Map("youtube=YouTube;github=GitHub;ebay=eBay;maps=Google Maps;images=Google Images;news=Google News;stackoverflow=Stack Overflow;playstore=the Play Store");
    public static string Label(string s) { string l; return Labels.TryGetValue(s, out l) ? l : char.ToUpper(s[0]) + s.Substring(1); }
    public static string SearchUrl(string q, string site) { string b; return (Search.TryGetValue(site, out b) ? b : "https://www.google.com/search?q=") + Uri.EscapeDataString(q); }

    static readonly Dictionary<string, string> Exe = Map("google chrome=chrome.exe;chrome=chrome.exe;microsoft edge=msedge.exe;edge=msedge.exe;firefox=firefox.exe;brave=brave.exe;opera=opera.exe;arc=arc.exe");
    /// "github in chrome" -> github, and chrome.exe.
    public static string Browser(string t, out string exe) { exe = null; var m = Regex.Match(t, "^(.+?) (?:in|on|using|with) (?:the |my )?(google chrome|chrome|firefox|microsoft edge|edge|brave|opera|arc)(?: browser)?$", O); if (!m.Success) return t; exe = Exe[m.Groups[2].Value.ToLower()]; return m.Groups[1].Value; }
    public static Action<string, string> Start = (target, exe) => { if (exe == null) Process.Start(new ProcessStartInfo(target) { UseShellExecute = true }); else Process.Start(new ProcessStartInfo(exe, "\"" + target.Replace("\"", "%22") + "\"") { UseShellExecute = true }); };
    /// A web address you typed, like bbc.com or https://example.org/page, or null. Programs and files such as setup.exe aren't.
    public static string Address(string x) {
        if (!Regex.IsMatch(x, @"^(?:https?://)?[a-z0-9-]+(?:\.[a-z0-9-]+)*\.[a-z]{2,}(?::\d+)?(?:[/?#]\S*)?$", O)) return null; bool http = x.ToLower().StartsWith("http");
        if (!http && Regex.IsMatch(x, @"^[^/]+\.(?:exe|bat|cmd|ps1|msi|vbs|js|lnk|scr|txt|pdf|docx?|png|jpe?g)$", O)) return null; Uri u; return Uri.TryCreate(http ? x : "https://" + x, UriKind.Absolute, out u) ? u.AbsoluteUri : null;
    }

    // --- things that are already open
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr w); [DllImport("user32.dll")] static extern bool IsIconic(IntPtr w);
    public static void Front(IntPtr w) { if (IsIconic(w)) Pc.ShowWindow(w, 9); SetForegroundWindow(w); }
    /// Whether a window's name ends with that app's: "Essay - Word" for Word.
    public static bool IsWindow(string title, string app) { return Regex.IsMatch(title, @"(?:^|[-\u2013\u2014|] )(?:Microsoft |Google )?" + Regex.Escape(app) + "$", O); }
    /// Whether a tab's name is that site's own: "YouTube" or "lofi - YouTube", but not "Why I left YouTube today".
    public static bool IsTab(string title, string site) {
        string t = Regex.Replace(title, @" [-\u2013] (?:Memory usage|Sleeping|Audio playing|Pinned).*$", "", O), s = site.ToLower();
        return t.ToLower() == s || s != "google" && s != "x" && s != "drive" && s != "maps" && Regex.IsMatch(t, @"[-\u2013\u2014|\u00b7:] " + Regex.Escape(s) + "$", O);
    }
    /// Goes to the site's tab in any open browser. It reads the names of tabs, so only with Pilot mode on.
    public static bool SwitchToTab(string site) {
        bool found = false; var t = new Thread(() => { try {
            foreach (var w in Pilot.Windows().Where(x => Regex.IsMatch(Pilot.Class(x), "^(?:Chrome_WidgetWin_1|MozillaWindowClass)$")).Take(6)) foreach (AutomationElement e in AutomationElement.FromHandle(w).FindAll(TreeScope.Descendants, new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.TabItem))) {
                object p; if (!IsTab(e.Current.Name ?? "", site) || !e.TryGetCurrentPattern(SelectionItemPattern.Pattern, out p)) continue; ((SelectionItemPattern)p).Select(); Front(w); found = true; return; }
        } catch (ElementNotAvailableException) { } catch (InvalidOperationException) { } catch (COMException) { } }) { IsBackground = true }; t.SetApartmentState(ApartmentState.MTA); t.Start(); t.Join(2500); return found;
    }
}
}
