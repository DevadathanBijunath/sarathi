using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace Sarathi {
/// Everyday control of the computer: settings pages, tabs, copy and paste, typing, windows, screenshots and screen recording.
/// The rules are the same on the Mac (app/Control.swift). They're tried first, so none of this needs an AI.
public static class Desk {
    /// What you say, skill, details. "page:" and "app:" only count when I know that page or app.
    static readonly string[][] Table = {
        new[] { @"(?:open |go (?:in)?to |launch |show |start |take me to )(?:up )?(?:me )?(?:the |my )?(?:system |mac |pc |computer |windows )?(?:settings?|preferences|control panel)(?: app)?", "open", "settings" },
        new[] { @"(?:open |go (?:in)?to |go in |get into |take me (?:in)?to |launch |show |start )?(?:up )?(?:the |my )?(?:system |mac |pc |computer |windows )?(?:settings?|preferences|control panel)(?: app)?(?:(?:,? and then|,? then|,? and|,|\.)| to| for| on)? (?:(?:open|go (?:in)?to|go in|get (?:in)?to|take me (?:in)?to|bring up|look for|search for|click(?: on)?|select|choose|show|press|tap(?: on)?|find|into)(?: up)? )?(?:the |my )?(.+?)(?: (?:settings?|page|section|tab|option|menu))?", "settings", "page:$1" },
        new[] { @"(?:(?:open|go (?:in)?to|go in|get (?:in)?to|take me (?:in)?to|bring up|look for|search for|click(?: on)?|select|choose|show|press|tap(?: on)?|find|into)(?: up)? )?(?:me )?(?:the |my )?(.+?) (?:settings?|preferences)(?: page| section)?", "settings", "page:$1" },
        new[] { @"(?:(?:open|go (?:in)?to|go in|get (?:in)?to|take me (?:in)?to|bring up|look for|search for|click(?: on)?|select|choose|show|press|tap(?: on)?|find|into)(?: up)? )?(?:the |my )?(.+?) (?:in|on|from|under|inside) (?:the |my )?(?:system |mac |pc |computer |windows )?(?:settings?|preferences|control panel)(?: app)?", "settings", "page:$1" },
        new[] { @"(?:turn|switch) (on|off) (?:the |my )?(wi-?fi|bluetooth|dark mode|light mode)", "switch", "$2 $1" },
        new[] { @"(?:turn|switch) (?:the |my )?(wi-?fi|bluetooth|dark mode|light mode) (on|off)", "switch", "$1 $2" },
        new[] { @"(?:enable|use|go|switch to|change to|activate) (?:the )?(dark mode|light mode)", "switch", "$1 on" },
        new[] { @"(?:disable|disconnect|stop) (?:the |my )?(wi-?fi|bluetooth|dark mode)", "switch", "$1 off" },
        new[] { @"(?:enable|activate) (?:the |my )?(wi-?fi|bluetooth)", "switch", "$1 on" },
        new[] { @"(?:take |grab |get |make |do )?(?:me )?(?:an? )?(?:screen ?shot|snapshot|screen ?grab|capture|picture|photo|pic)(?: of)? (?:this |the |my )?(?:current |front |active |open )?(?:window|app)(?: only)?", "shot", "window" },
        new[] { @"(?:take |grab |get |make |do )?(?:me )?(?:an? )?(?:screen ?shot|snapshot|screen ?grab|capture)(?: of)? (?:an? |the |this |some )?(?:selected |small |specific )?(?:area|part|region|section|selection|piece)(?: of (?:the |my )?screen)?", "shot", "area" },
        new[] { @"(?:take |copy |get )?(?:me )?(?:an? |the |my )?(?:screen ?shot|screen)(?: and (?:copy|put|save) it)?(?: in)?(?: to|to)? (?:the |my )?clipboard|copy (?:a |the |my )?(?:screen ?shot|screen)", "shot", "copy" },
        new[] { @"(?:take |grab |get |make |do |capture )?(?:me )?(?:an? |the |another )?(?:screen ?shot|snapshot|screen ?grab)(?: (?:of )?(?:this|it|that|now|right now|(?:my |the |this )?(?:whole |entire |full )?(?:screen|desktop|display|page|mac|computer|pc|laptop)))?|capture (?:the |my |this )?(?:whole |entire |full )?(?:screen|desktop|display)|(?:take |get )?(?:a )?(?:picture|photo|pic) of (?:my |the |this )?(?:screen|desktop|display)", "shot", "" },
        new[] { @"(?:start |begin |take |make |do |capture )?(?:to )?(?:an? |the )?(?:record(?:ing)?|film|video)(?: an?)?(?: video)?(?: of)? (?:my |the |this |what's on my |what's on the )?(?:whole |entire |full )?(?:screen|display|desktop)(?: (?:recording|video))?(?: for (\d+|an?|one|two|three|five|ten|fifteen|twenty|thirty|sixty) ?(seconds?|secs?|s|minutes?|mins?|m))?", "record", "start $1 $2" },
        new[] { @"(?:start |begin |take |make |do )?(?:an? |the |my )?screen ?-?(?:record(?:ing)?|capture video|video)(?: for (\d+|an?|one|two|three|five|ten|fifteen|twenty|thirty|sixty) ?(seconds?|secs?|s|minutes?|mins?|m))?", "record", "start $1 $2" },
        new[] { @"(?:stop|end|finish|save)(?: the| my| this| screen)*(?: screen)? ?(?:recording|recorder)(?: (?:the |my )?screen)?|stop (?:filming|capturing)(?: (?:the |my )?screen)?|(?:stop|end) (?:the )?screen ?record", "record", "stop" },
        new[] { @"(?:take |grab |get |make )?(?:me )?(?:an? )?(?:screen ?shot|snapshot|screen ?grab|picture|pic) of (?:the |my )?(?!me\b|phone|dell|laptop)(.+?)(?: app| window)?", "shot", "app:$1" },
        new[] { @"(?:open |make |start )?(?:an? |another )?new (tab|window) (?:in|on) (?:the |my )?(google chrome|chrome|safari|firefox|microsoft edge|edge|brave|opera|arc)(?: browser)?", "keys", "new$1 in $2" },
        new[] { @"close (?:all|every)(?: of)?(?: the| my)?(?: open)? tabs?", "keys", "closewindow" },
        new[] { @"(?:open |put |show )?(?:the |my )?(.+?) (?:on|to) the left(?: side)?,? and (?:the |my )?(.+?) (?:on|to) the right(?: side)?", "window", "split $1 | $2" },
        new[] { @"force (?:quit|close)(?: the| my)? (.+?)(?: app)?", "close", "$1" },
        new[] { @"(?:what|which)(?: apps?| programs?| windows?)(?: do i have| are| is)(?: currently| still)? (?:open|running)(?: right now| now)?|(?:show|list|tell)(?: me)?(?: all)?(?: the| my)? (?:open|running) (?:apps?|programs?|windows)", "running", "" },
        new[] { @"(?:open |launch |start |in |on |use |using )(?:up )?(?:the |my )?(google chrome|chrome|safari|firefox|microsoft edge|edge|brave|opera|arc)(?: browser)?(?:(?:,? and then|,? then|,? and|,|\.)) (?:open|go to|visit|load|go on)(?: up)? (?:the )?(.+)", "open", "$2 in $1" },
        new[] { @"(?:open |launch |start |in |on )(?:up )?(?:the |my |a new )?(notes?|notepad|text ?edit|(?:microsoft )?word|pages|sticky notes)(?: app)?(?:(?:,? and then|,? then|,? and|,|\.))? (?:and )?(?:write|type|put|add|note)(?: down| in| the words?)? (.+)", "compose", "$1: $2" },
        new[] { @"(?:write|type|put) (.+) (?:in|into|on) (?:the |my |a new )?(notes?|notepad|text ?edit|(?:microsoft )?word|pages|sticky notes)(?: app)?", "compose", "$2: $1" },
        new[] { @"(?:open|make|create|start|begin)(?: me)? (?:a |another )?(?:new |blank )+note|new note", "compose", "notes: " },
        new[] { @"type (?!in(?:to)? )(?:out |in )?(?:the words? )?(.+)", "typing", "$1" },
        new[] { @"(?:make|create|add)(?: me)? (?:a |an )?(?:new )?folder(?: on| in)? (?:the |my )?(desktop|documents|downloads|pictures)(?: folder)? (?:called|named) (.+)", "newfolder", "$1/$2" },
        new[] { @"(?:make|create|add|new)(?: me)? ?(?:a |an )?(?:new )?folder (?:called|named) (.+?)(?: (?:on|in|inside) (?:the |my )?(desktop|documents|downloads|pictures)(?: folder)?)?", "newfolder", "$2/$1" },
        new[] { @"(?:empty|clear|clean)(?: out)? (?:the |my )?(?:trash|bin|recycle bin|trash can)|(?:open|show)(?: me)? (?:the |my )?(?:trash|bin|recycle bin)", "trash", "" },
        new[] { @"(?:close|quit|exit|shut) (?:all|every)(?: of)?(?: the| my)?(?: open| running)? ?(?:apps?|windows|programs?|applications?|things)|(?:close|quit) everything", "closeall", "" },
        new[] { @"(?:put|move|snap|send|tile)(?: this| the| my| it)*(?: window| app)? (?:to |on |onto )?(?:the )?(left|right)(?: hand)?(?: half| side)?(?: of (?:the |my )?screen)?", "window", "$1" },
        new[] { @"maximi[sz]e(?: this| the| my| it)*(?: window| app)?|make (?:this |the |it )?(?:window )?(?:bigger|full size|fill the screen)", "window", "max" },
        new[] { @"(?:split|divide)(?: the| my)? screen (?:with|between|for|into) (.+?) and (.+)|(?:put|open|show) (.+?) and (.+?) side by side", "window", "split $1$3 | $2$4" },
        new[] { @"(?:switch|change|jump|flip)(?: over| back)? to (?:the |my )?(.+?)(?: app| window)?", "open", "app:$1" },
        new[] { @"(?:open |start |turn on |launch )(?:up )?(?:the |my )?(?:camera|webcam)(?: app)?|take (?:an? )?(?:photo|picture|selfie|pic)(?: (?:of|with) (?:me|myself|us|my face))?", "open", "camera" },
        new[] { @"(?:open |make |create |start )?(?:an? |another )?new tab", "keys", "newtab" },
        new[] { @"(?:open |make )?(?:an? |another )?new window", "keys", "newwindow" },
        new[] { @"close(?: this| the| that| current| my)* tab", "keys", "closetab" },
        new[] { @"(?:re-?open|restore|bring back|undo close)(?: the| that| my| last| closed)* tab", "keys", "reopentab" },
        new[] { @"(?:go to |show |switch to )?(?:the )?next tab|switch tabs?", "keys", "nexttab" },
        new[] { @"(?:go to |show |switch to |go back to )?(?:the )?(?:previous|last) tab", "keys", "prevtab" },
        new[] { @"close (?:this|the|that|current|the current)(?: window)?|close window", "keys", "closewindow" },
        new[] { @"go back(?: (?:a|one) page)?|(?:previous|last) page|back", "keys", "back" },
        new[] { @"go forwards?(?: (?:a|one) page)?|forwards?", "keys", "forward" },
        new[] { @"(?:refresh|reload)(?: this| the| it)*(?: page| tab| site| website| browser)?", "keys", "reload" },
        new[] { @"copy(?: (?:this|that|it|these|the selection|the text|this text|that text|everything selected))?", "keys", "copy" },
        new[] { @"paste(?: (?:this|that|it|here|it here|that here))?", "keys", "paste" },
        new[] { @"cut(?: (?:this|that|it|these|the selection|the text|this text|that text|everything selected))?", "keys", "cut" },
        new[] { @"undo(?: (?:this|that|it|the last (?:thing|change)))?", "keys", "undo" },
        new[] { @"redo(?: (?:this|that|it))?", "keys", "redo" },
        new[] { @"(?:select|highlight) (?:all|everything)(?: (?:the )?text)?", "keys", "selectall" },
        new[] { @"(?:save|download)(?: (?:this page|the page))|save(?: (?:this|that|it|my work|(?:the |this |my )?(?:file|document|page|doc)))?", "keys", "save" },
        new[] { @"print(?: (?:this|it|(?:the |this )?(?:page|document|file)))", "keys", "print" },
        new[] { @"(?:go |enter |exit |leave |make (?:it|this|(?:this |the )?window) |toggle )?full ?-?screen(?: mode)?", "keys", "fullscreen" },
        new[] { @"hide (?:this|the|that|it)(?: window| app)?|minimi[sz]e(?: (?:this|it|the|my))*(?: window| app)?", "keys", "minimise" },
        new[] { @"zoom in(?: a (?:bit|little))?|make (?:this |the )?(?:text|page) (?:bigger|larger)", "keys", "zoomin" },
        new[] { @"zoom out(?: a (?:bit|little))?|make (?:this |the )?(?:text|page) smaller", "keys", "zoomout" },
        new[] { @"(?:scroll|go|move|page) (?:to )?(?:the )?(?:very )?(?:all the way (?:down|to the bottom)|bottom)(?: of (?:the |this )?page)?", "keys", "bottom" },
        new[] { @"(?:scroll|go|move|page) (?:to )?(?:the )?(?:very )?(?:all the way (?:up|to the top)|top)(?: of (?:the |this )?page)?|(?:scroll )?back to (?:the )?top", "keys", "top" },
        new[] { @"(?:scroll|page) up(?: (?:a (?:bit|little)|more|again|the page))*", "keys", "up" },
        new[] { @"(?:scroll|page)(?: down)?(?: (?:a (?:bit|little)|more|again|the page))*|keep scrolling", "keys", "down" },
        new[] { @"(?:press|hit|tap|push) (?:the )?(enter|return|escape|esc|tab|space|space ?bar|delete|backspace|up|down|left|right)(?: arrow)?(?: key| button)?", "keys", "press $1" },
        new[] { @"show(?: me)?(?: all)?(?: my| the)?(?: open)? windows|mission control|task view", "keys", "overview" },
    };
    static List<KeyValuePair<Regex, string[]>> rules;
    static List<KeyValuePair<Regex, string[]>> All { get { return rules ?? (rules = Table.Select(t => new KeyValuePair<Regex, string[]>(new Regex("^(?:" + t[0] + ")$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant), t)).ToList()); } }

    public static Act Parse(string raw) {
        string t = Rules.Tidy(raw); if (t.Length > 400) return null;
        foreach (var r in All) {
            var m = r.Key.Match(t); if (!m.Success) continue; string skill = r.Value[1], d = r.Value[2];
            for (int i = 4; i > 0; i--) d = d.Replace("$" + i, m.Groups[i].Value); d = d.Trim();
            if (d.StartsWith("page:")) { d = d.Substring(5); if (Page(d) == null) continue; }
            if (d.StartsWith("app:")) { d = d.Substring(4); if (!Pc.Knows(d)) continue; if (skill == "shot") d = "window of " + d; }
            if (skill == "open") return new Act("open", d);
            if (skill == "record" && d.StartsWith("start")) return new Act("record", "start", Seconds(d));
            return new Act(skill, skill == "typing" || skill == "compose" || skill == "newfolder" ? d : d.ToLowerInvariant());
        }
        return null;
    }
    /// "start two minutes" is 120. 0 means until you say stop.
    static int Seconds(string d) {
        var w = d.ToLower().Split(' '); if (w.Length < 3) return 0; int n;
        if (!int.TryParse(w[1], out n) && !new Dictionary<string, int> { {"a",1},{"an",1},{"one",1},{"two",2},{"three",3},{"five",5},{"ten",10},{"fifteen",15},{"twenty",20},{"thirty",30},{"sixty",60} }.TryGetValue(w[1], out n)) return 0;
        return (int)Math.Min(3600L, (long)n * (w[2][0] == 'm' ? 60 : 1));
    }

    /// One job that has an "and" in it, like "open settings and then privacy", so it isn't cut in two.
    public static bool Whole(string s) {
        var a = Parse(s); if (a == null) return false; if (a.Skill == "open") return a.Text.Contains(" in ");
        return a.Skill == "settings" || a.Skill == "window" || a.Skill == "compose" && !Regex.IsMatch(a.Text, "(?:,| and| then) (?:then )?(?:open|take|close|play|turn|record|remind|lock) ", RegexOptions.IgnoreCase);
    }

    // --- settings
    static readonly string[,] Pages = {
        {"camera","privacy-webcam"},{"microphone|\\bmic\\b","privacy-microphone"},{"location","privacy-location"},{"screen (?:and system audio )?record","privacy-graphicscaptureprogrammatic"},{"firewall|virus|defender|windows security","windowsdefender"},{"privacy|security|permission","privacy"},{"^(?:the )?storage","storagesense"},{"startup|log ?in items?","startupapps"},
        {"wi-?fi|internet|wireless","network-wifi"},{"bluetooth|headphones?|airpods|pair","bluetooth"},{"airplane","network-airplanemode"},{"hotspot","network-mobilehotspot"},{"vpn","network-vpn"},{"ethernet","network-ethernet"},{"network","network-status"},{"wallpaper|background","personalization-background"},{"dark mode|light mode|appearance|colou?rs?|accent","colors"},{"theme","themes"},{"personali[sz]","personalization"},
        {"night (?:light|shift)|blue light","nightlight"},{"sound|volume|speakers?|audio","sound"},{"lock ?screen|screen ?saver","lockscreen"},{"screen ?time|family","family-group"},{"display|screen|brightness|resolution|monitor","display"},{"print|scan","printers"},{"updates?","windowsupdate"},{"mouse","mousetouchpad"},{"track ?pad|touch ?pad","devices-touchpad"},{"keyboard|typing","typing"},{"text size|font","easeofaccess-display"},{"accessibility","easeofaccess"},
        {"battery|power|energy|sleep","powersleep"},{"notifications?","notifications"},{"focus|do not disturb|\\bdnd\\b","quiethours"},{"password|sign.?in|fingerprint|face|\\bpin\\b","signinoptions"},{"users?|accounts?","yourinfo"},{"date|time zone|time|clock","dateandtime"},{"language|region","regionlanguage"},{"default apps?|default browser","defaultapps"},{"apps?|uninstall|programs?","appsfeatures"},{"task ?bar|dock|menu bar","taskbar"},{"start menu","personalization-start"},{"multitask|desktops?","multitasking"},{"clipboard","clipboard"},{"search","search"},{"^about|this pc","about"},{"^system$","system"} };
    /// Short names only, so "settings and play some music" isn't taken for a page.
    public static string AnyPage(string x) { for (int i = 0; i < Pages.GetLength(0); i++) if (Regex.IsMatch(x, Pages[i, 0], RegexOptions.IgnoreCase)) return Pages[i, 1]; return null; }
    /// Something you do to the computer. A web search is never the answer to one of these.
    public static bool IsCommand(string x) { return Regex.IsMatch(x, @"^(?:open|click|double.?click|right.?click|press|tap|turn|switch|toggle|enable|disable|scroll|move|drag|resize|rename|delete|copy|paste|cut|close|quit|hide|minimi[sz]e|maximi[sz]e|record|capture|screenshot|type|select|save|print|connect|disconnect|install|uninstall|empty|unmute|zoom|go back|refresh|reload)\b", RegexOptions.IgnoreCase); }
    public static string Page(string x) {
        if (x.Split(' ').Length > 5 || Regex.IsMatch(x, @"^(?:play|write|type|remind|add|search|tell|close|turn|set)\b|\b(?:and|then) (?:then )?(?:take|open|play|turn|close|set|search|record|show|start|stop|tell|remind|type|write|add|lock|scroll)\b", RegexOptions.IgnoreCase)) return null;
        for (int i = 0; i < Pages.GetLength(0); i++) if (Regex.IsMatch(x, Pages[i, 0], RegexOptions.IgnoreCase)) return Pages[i, 1]; return null;
    }

    // --- doing
    /// Hides Sarathi's window if you're in it, or always when asked. Set by the window itself.
    public static Action<bool> Aside = all => { }; public static Action<string> Say = s => { };
    [DllImport("user32.dll")] static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, int m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int t, uint f);
    [DllImport("user32.dll", EntryPoint = "SendMessageTimeoutW", CharSet = CharSet.Unicode)] static extern IntPtr Tell(IntPtr h, int m, IntPtr w, string l, int f, int ms, out IntPtr r);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr w, int a, out Box b, int size);
    [StructLayout(LayoutKind.Sequential)] struct Box { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct Arrow { public int Size, Flags; public IntPtr Cursor; public int X, Y; }
    [DllImport("user32.dll")] static extern bool GetCursorInfo(ref Arrow a); [DllImport("user32.dll")] static extern bool DrawIcon(IntPtr dc, int x, int y, IntPtr icon);

    /// The window you were using: never Sarathi, the desktop or the taskbar.
    static IntPtr Target() { var l = Pilot.Windows(); var f = Pc.GetForegroundWindow(); return l.Contains(f) ? f : l.FirstOrDefault(); }
    static bool Ready(IntPtr w) { for (int i = 0; i < 10; i++) { if (Pc.GetForegroundWindow() == w) return true; Places.Front(w); Thread.Sleep(60); } return Pc.GetForegroundWindow() == w; }
    static void Press(params byte[] keys) {   // the last one is the key, the others are held
        foreach (byte k in keys) keybd_event(k, 0, Nav(k), UIntPtr.Zero); Thread.Sleep(15);
        foreach (byte k in keys.Reverse()) keybd_event(k, 0, Nav(k) | 2, UIntPtr.Zero);
    }
    static uint Nav(byte k) { return k >= 0x21 && k <= 0x28 || k == 0x5B ? 1u : 0u; }
    const byte Ctrl = 0x11, Shift = 0x10, Alt = 0x12, Win = 0x5B;
    static readonly Dictionary<string, KeyValuePair<string, byte[]>> Combos = new Dictionary<string, KeyValuePair<string, byte[]>> {
        {"newtab",K("New tab.",Ctrl,0x54)},{"newwindow",K("New window.",Ctrl,0x4E)},{"closetab",K("Closed the tab.",Ctrl,0x57)},{"reopentab",K("Brought it back.",Ctrl,Shift,0x54)},{"nexttab",K("Next tab.",Ctrl,0x09)},{"prevtab",K("Previous tab.",Ctrl,Shift,0x09)},{"back",K("Going back.",Alt,0x25)},{"forward",K("Going forward.",Alt,0x27)},{"reload",K("Refreshing.",0x74)},
        {"copy",K("Copied.",Ctrl,0x43)},{"paste",K("Pasted.",Ctrl,0x56)},{"cut",K("Cut.",Ctrl,0x58)},{"undo",K("Undone.",Ctrl,0x5A)},{"redo",K("Redone.",Ctrl,0x59)},{"selectall",K("Selected it all.",Ctrl,0x41)},{"save",K("Saving.",Ctrl,0x53)},{"print",K("Here's the print window. You press Print.",Ctrl,0x50)},{"fullscreen",K("Full screen.",0x7A)},{"zoomin",K("Bigger.",Ctrl,0xBB)},{"zoomout",K("Smaller.",Ctrl,0xBD)},
        {"down",K("Scrolling down.",0x22)},{"up",K("Scrolling up.",0x21)},{"bottom",K("To the bottom.",Ctrl,0x23)},{"top",K("To the top.",Ctrl,0x24)},{"press enter",K("Pressed Enter.",0x0D)},{"press return",K("Pressed Enter.",0x0D)},{"press escape",K("Pressed Escape.",0x1B)},{"press esc",K("Pressed Escape.",0x1B)},{"press tab",K("Pressed Tab.",0x09)},{"press space",K("Pressed Space.",0x20)},{"press spacebar",K("Pressed Space.",0x20)},{"press space bar",K("Pressed Space.",0x20)},
        {"press delete",K("Pressed Delete.",0x2E)},{"press backspace",K("Pressed Backspace.",0x08)},{"press up",K("Up.",0x26)},{"press down",K("Down.",0x28)},{"press left",K("Left.",0x25)},{"press right",K("Right.",0x27)} };
    static KeyValuePair<string, byte[]> K(string s, params byte[] k) { return new KeyValuePair<string, byte[]>(s, k); }
    const string None = "Open the window you mean first, then ask me again.", Blocked = "Windows wouldn't let me bring that window to the front.";
    static void Later(Action a) { new Thread(() => { try { a(); } catch (Exception e) { Say("That didn't work: " + e.Message); } }) { IsBackground = true }.Start(); }
    static string Place(string p) { p = p.ToLower(); return p == "documents" ? Environment.GetFolderPath(Environment.SpecialFolder.MyDocuments) : p == "pictures" ? Environment.GetFolderPath(Environment.SpecialFolder.MyPictures) : p == "downloads" ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads") : Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory); }
    static void Reveal(string f) { Process.Start("explorer.exe", "/select,\"" + f + "\""); }
    static string Stamp { get { return DateTime.Now.ToString("yyyy-MM-dd HH.mm.ss"); } }

    /// Null when it isn't one of mine.
    public static string Do(Act a, bool pilot) {
        string x = a.Text;
        switch (a.Skill) {
            case "keys": {
                if (x == "overview") { Press(Win, 0x09); return "Here are your windows."; }
                Aside(false); var part = Regex.Split(x, " in "); if (part.Length == 2) { x = part[0]; string r = Pc.Open(part[1], pilot); if (r.StartsWith("I couldn't")) return r; string b = part[1]; KeyValuePair<string, byte[]> c; if (!Combos.TryGetValue(x, out c)) return null; Later(() => { for (int n = 0; n < 40; n++) { Thread.Sleep(250); var h = Pilot.Windows().FirstOrDefault(q => Places.IsWindow(Pilot.Name(q), b)); if (h != IntPtr.Zero && Ready(h)) { Thread.Sleep(300); Press(c.Value); return; } } }); return c.Key; }
                var w = Target(); if (w == IntPtr.Zero) return None;
                if (x == "closewindow") { PostMessage(w, 0x10, IntPtr.Zero, IntPtr.Zero); return "Closing it. If something isn't saved, it will ask you first."; }
                if (x == "minimise") { Pc.ShowWindow(w, 6); return "Minimised."; }
                KeyValuePair<string, byte[]> k; if (!Combos.TryGetValue(x, out k)) return null; if (!Ready(w)) return Blocked; Press(k.Value); return k.Key;
            }
            case "running": { var l = Pilot.Windows().Select(h => { uint p; Pc.GetWindowThreadProcessId(h, out p); string t = Pilot.Name(h); int d = t.LastIndexOf(" - "); return d > 0 ? t.Substring(d + 3) : t; }).Distinct().ToArray(); return l.Length == 0 ? "Nothing's open." : "Open now: " + string.Join(", ", l) + "."; }
            case "typing": { Aside(false); var w = Target(); if (w == IntPtr.Zero) return None; if (!Ready(w)) return Blocked; Hands.Write(x); return "Typed it."; }
            case "compose": {
                int i = x.IndexOf(": "); string l = (i < 0 ? x.TrimEnd(':') : x.Substring(0, i)).ToLower(), text = i < 0 ? "" : x.Substring(i + 2).Trim(), name = l.Contains("word") ? "Word" : l.StartsWith("stick") ? "Sticky Notes" : "Notepad";
                Aside(false); string opened = Pc.Open(name, pilot); if (opened.StartsWith("I couldn't")) return opened;
                Later(() => { IntPtr w = IntPtr.Zero; for (int n = 0; n < 60 && w == IntPtr.Zero; n++) { Thread.Sleep(250); w = Pilot.Windows().FirstOrDefault(h => Places.IsWindow(Pilot.Name(h), name)); }
                    if (w == IntPtr.Zero || !Ready(w)) { Say(name + " took too long to open, so I didn't write anything."); return; }
                    Thread.Sleep(900); if (!Ready(w)) return; Press(Ctrl, 0x4E); Thread.Sleep(name == "Word" ? 2500 : 1000);
                    var f = Pc.GetForegroundWindow(); if (text != "" && Places.IsWindow(Pilot.Name(f), name)) Hands.Write(text); });
                return text == "" ? "New note." : "Writing it in " + name + ".";
            }
            case "settings": { string p = AnyPage(x); if (p != null) { Pc.Go(p == "windowsdefender" ? "windowsdefender:" : "ms-settings:" + p); return "Here's " + x + " in Settings."; } Pc.Go("ms-settings:"); return "I opened Settings, but I don't know a page for \"" + x + "\". Try its search box."; }
            case "switch": {
                bool on = x.EndsWith(" on");
                if (x.Contains("mode")) {
                    bool dark = x.Contains("dark") == on; using (var k = Registry.CurrentUser.CreateSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize")) { k.SetValue("AppsUseLightTheme", dark ? 0 : 1, RegistryValueKind.DWord); k.SetValue("SystemUsesLightTheme", dark ? 0 : 1, RegistryValueKind.DWord); }
                    IntPtr r; Tell((IntPtr)0xFFFF, 0x1A, IntPtr.Zero, "ImmersiveColorSet", 2, 500, out r); return dark ? "Dark mode is on." : "Light mode is on.";
                }
                bool wifi = x.Contains("fi"); if (Radio(wifi, on)) return (wifi ? "Wi-Fi" : "Bluetooth") + " is " + (on ? "on." : wifi ? "off. I can't look things up until it's back on." : "off."); Pc.Go("ms-settings:" + Page(x)); return "Windows didn't let me change that. Here's the switch.";
            }
            case "shot": return Shot(x);
            case "record": return x == "stop" ? StopRecording() : Record(a.N, null);
            case "newfolder": {
                int i = x.IndexOf('/'); string dir = Place(x.Substring(0, i)), name = Regex.Replace(x.Substring(i + 1), "[\\\\/:*?\"<>|]", "").Trim(' ', '.', '\''); if (name == "") return "What should the folder be called?";
                string f = Path.Combine(dir, name.Length > 80 ? name.Substring(0, 80) : name); bool had = Directory.Exists(f); if (!had) Directory.CreateDirectory(f); Reveal(f); return (had ? "There's already a folder called " : "Made the folder ") + name + " in " + Path.GetFileName(dir) + ".";
            }
            case "trash": Process.Start("explorer.exe", "shell:RecycleBinFolder"); return "Here's the Recycle Bin. Emptying it can't be undone, so you press Empty.";
            case "closeall": { var l = Pilot.Windows(); foreach (var w in l) PostMessage(w, 0x10, IntPtr.Zero, IntPtr.Zero); return l.Count == 0 ? "Nothing's open." : "Closing " + l.Count + " window" + (l.Count == 1 ? "" : "s") + ". Any with unsaved work will ask you first."; }
            case "window": {
                if (x.StartsWith("split ")) {
                    var names = Regex.Split(x.Substring(6), @" \| ").Select(s => s.Trim()).ToArray(); if (names.Length != 2) return null;
                    foreach (var n in names) { string r = Pc.Open(n, pilot); if (r.StartsWith("I couldn't")) return r; }
                    Later(() => { for (int i = 0; i < 2; i++) for (int n = 0; n < 40; n++) { Thread.Sleep(250); var w = Pilot.Windows().FirstOrDefault(h => Places.IsWindow(Pilot.Name(h), names[i])); if (w != IntPtr.Zero) { Put(w, i == 0 ? "left" : "right"); Places.Front(w); break; } } });
                    return names[0] + " on the left, " + names[1] + " on the right.";
                }
                Aside(false); var t = Target(); if (t == IntPtr.Zero) return None; Put(t, x); return x == "max" ? "Made it as big as the screen." : "Moved it to the " + x + ".";
            }
        }
        return null;
    }
    static void Put(IntPtr w, string part) {
        if (part == "max") { Pc.ShowWindow(w, 3); return; } Pc.ShowWindow(w, 9); var r = Screen.FromHandle(w).WorkingArea;
        SetWindowPos(w, IntPtr.Zero, part == "right" ? r.X + r.Width / 2 : r.X, r.Y, r.Width / 2, r.Height, 0x44);
    }
    static T Wait<T>(Windows.Foundation.IAsyncOperation<T> o) { for (int i = 0; i < 100 && o.Status == Windows.Foundation.AsyncStatus.Started; i++) Thread.Sleep(50); return o.GetResults(); }
    static bool Radio(bool wifi, bool on) {
        bool did = false; var t = new Thread(() => { try {
            Wait(Windows.Devices.Radios.Radio.RequestAccessAsync()); var want = on ? Windows.Devices.Radios.RadioState.On : Windows.Devices.Radios.RadioState.Off;
            foreach (var r in Wait(Windows.Devices.Radios.Radio.GetRadiosAsync())) if (r.Kind == (wifi ? Windows.Devices.Radios.RadioKind.WiFi : Windows.Devices.Radios.RadioKind.Bluetooth)) did |= Wait(r.SetStateAsync(want)) == Windows.Devices.Radios.RadioAccessStatus.Allowed;
        } catch (Exception) { } }) { IsBackground = true }; t.SetApartmentState(ApartmentState.MTA); t.Start(); t.Join(6000); return did;
    }

    // --- pictures of the screen
    static string Shot(string how) {
        if (how == "area") { Aside(true); Pc.Go("ms-screenclip:"); return "Drag over the part you want. It's copied, and saved in Pictures, Screenshots."; }
        IntPtr w = IntPtr.Zero; Rectangle r = SystemInformation.VirtualScreen; Aside(true); Thread.Sleep(200);
        if (how.StartsWith("window")) { w = how.StartsWith("window of ") ? Pilot.Windows().FirstOrDefault(h => Places.IsWindow(Pilot.Name(h), how.Substring(10))) : Target(); if (w == IntPtr.Zero) return "I can't see a window to take a picture of."; Ready(w); Thread.Sleep(150); Box b; if (DwmGetWindowAttribute(w, 9, out b, 16) == 0) r = Rectangle.Intersect(r, Rectangle.FromLTRB(b.L, b.T, b.R, b.B)); if (r.Width < 1 || r.Height < 1) return "I can't see a window to take a picture of."; }
        using (var b = new Bitmap(r.Width, r.Height)) {
            using (var g = Graphics.FromImage(b)) g.CopyFromScreen(r.Location, Point.Empty, r.Size);
            if (how == "copy") { Clipboard.SetImage(b); return "Copied. Paste it anywhere."; }
            string dir = Path.Combine(Place("pictures"), "Screenshots"); Directory.CreateDirectory(dir); string f = Path.Combine(dir, "Sarathi " + Stamp + ".png"); b.Save(f); Reveal(f); return "Saved in Pictures, Screenshots.";
        }
    }

    /// A picture of the whole screen in a temporary file, for another of your devices.
    public static string Grab() {
        var r = SystemInformation.VirtualScreen; var me = Link.One.Mine; string f = Path.Combine(Path.GetTempPath(), (me == null ? "PC" : Regex.Replace(me.name, "[^\\w ]", "")) + " screen " + Stamp + ".png");
        try { using (var b = new Bitmap(r.Width, r.Height)) { using (var g = Graphics.FromImage(b)) g.CopyFromScreen(r.Location, Point.Empty, r.Size); b.Save(f); } return f; } catch (Exception) { return null; }
    }

    // --- recording the screen: an ordinary MP4, made by Windows' own encoder
    static volatile bool stop; static Thread film; public static bool Recording { get { return film != null && film.IsAlive; } }
    static string error; public static string Failed { get { return error; } }
    public static string Record(int seconds, string to) {
        if (Recording) return "I'm already recording. Say \"stop recording\" when you're done."; string dir = Environment.GetFolderPath(Environment.SpecialFolder.MyVideos); if (dir == "") dir = Place("desktop");
        string f = to ?? Path.Combine(dir, "Screen recording " + Stamp + ".mp4"); stop = false; error = null; Aside(true);
        film = new Thread(() => { try { Film(f, seconds); } catch (Exception e) { error = e.Message; } if (error != null) { Say("The recording didn't work: " + error); return; } Say("Your screen recording is in Videos."); if (to == null) Reveal(f); }) { IsBackground = true }; film.SetApartmentState(ApartmentState.MTA); film.Start();
        return seconds > 0 ? "Recording your screen for " + (seconds < 120 ? seconds + " seconds." : seconds / 60 + " minutes.") : "Recording your screen. Say \"stop recording\" when you're done.";
    }
    public static string StopRecording() { if (!Recording) return "I'm not recording."; stop = true; return "Stopped. Saving it in Videos."; }
    /// If Sarathi closes in the middle, finish the file first.
    public static void Finish() { if (Recording) { stop = true; film.Join(8000); } }

    [ComImport, Guid("44ae0fa8-ea31-4109-8d2e-4cae4997c555"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IKind { void a0(); void a1(); void a2(); void a3(); void a4(); void a5(); void a6(); void a7(); void a8(); void a9(); void a10(); void a11(); void a12(); void a13(); void a14(); void a15(); void a16(); void a17(); void SetUINT32(ref Guid k, uint v); void SetUINT64(ref Guid k, ulong v); void a20(); void SetGUID(ref Guid k, ref Guid v); void a22(); void a23(); void a24(); void a25(); void a26(); void a27(); void a28(); void a29(); }
    [ComImport, Guid("c40a00f2-b93a-4d80-ae8c-5a1c634f58e4"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface ISample { void a0(); void a1(); void a2(); void a3(); void a4(); void a5(); void a6(); void a7(); void a8(); void a9(); void a10(); void a11(); void a12(); void a13(); void a14(); void a15(); void a16(); void a17(); void a18(); void a19(); void a20(); void a21(); void a22(); void a23(); void a24(); void a25(); void a26(); void a27(); void a28(); void a29(); void s0(); void s1(); void s2(); void SetSampleTime(long t); void s4(); void SetSampleDuration(long t); void s6(); void s7(); void s8(); void AddBuffer(IBuffer b); }
    [ComImport, Guid("045FA593-8799-42b8-BC8D-8968C6453507"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IBuffer { void Lock(out IntPtr p, out int max, out int now); void Unlock(); void GetCurrentLength(out int n); void SetCurrentLength(int n); }
    [ComImport, Guid("3137f1cd-fe5e-4805-a5d8-fb477448cb3d"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)] interface IWriter { void AddStream(IKind k, out int i); void SetInputMediaType(int i, IKind k, IntPtr p); void BeginWriting(); void WriteSample(int i, ISample s); void w4(); void w5(); void w6(); void w7(); void Finish(); }
    [DllImport("mfplat.dll", PreserveSig = false)] static extern void MFStartup(int v, int f); [DllImport("mfplat.dll")] static extern int MFShutdown();
    [DllImport("mfplat.dll", PreserveSig = false)] static extern void MFCreateMediaType(out IKind k); [DllImport("mfplat.dll", PreserveSig = false)] static extern void MFCreateSample(out ISample s); [DllImport("mfplat.dll", PreserveSig = false)] static extern void MFCreateMemoryBuffer(int n, out IBuffer b);
    [DllImport("mfreadwrite.dll", PreserveSig = false, CharSet = CharSet.Unicode)] static extern void MFCreateSinkWriterFromURL(string f, IntPtr stream, IntPtr attributes, out IWriter w);

    static IKind Kind(string sub, int w, int h, int fps) {
        IKind k; MFCreateMediaType(out k); Action<string, string> id = (a, b) => { Guid x = new Guid(a), y = new Guid(b); k.SetGUID(ref x, ref y); }; Action<string, uint> n = (a, v) => { Guid x = new Guid(a); k.SetUINT32(ref x, v); }; Action<string, int, int> two = (a, p, q) => { Guid x = new Guid(a); k.SetUINT64(ref x, (ulong)p << 32 | (uint)q); };
        id("48eba18e-f8c9-4687-bf11-0a74c9f96a8f", "73646976-0000-0010-8000-00AA00389B71"); id("f7e34c9a-42e8-4714-b74b-cb29d72c35e5", sub + "-0000-0010-8000-00AA00389B71"); n("e2724bb8-e676-4806-b4b2-a8d6efb44ccd", 2);
        two("1652c33d-d6b2-4012-b834-72030849a37d", w, h); two("c459a2e8-3d2c-4e44-b132-fee5156c7bb0", fps, 1); two("c6376a1e-8d0a-4027-be45-6d9a0ad39bb6", 1, 1);
        if (sub == "00000016") n("644b4e48-1e02-4516-b0eb-c01ca9d49ac6", (uint)(w * 4)); else n("20332624-fb0d-4d9e-bd0d-cbf6786c102e", 6000000); return k;
    }
    static void Film(string f, int seconds) {
        const int fps = 15; var all = Screen.PrimaryScreen.Bounds; double k = Math.Min(1, 1920.0 / all.Width); int w = (int)(all.Width * k) & ~1, h = (int)(all.Height * k) & ~1, i; MFStartup(0x20070, 0);
        IWriter o = null; try {
            MFCreateSinkWriterFromURL(f, IntPtr.Zero, IntPtr.Zero, out o); o.AddStream(Kind("34363248", w, h, fps), out i); o.SetInputMediaType(i, Kind("00000016", w, h, fps), IntPtr.Zero); o.BeginWriting(); var clock = Stopwatch.StartNew(); long last = 0; int frames = 0;
            using (var full = new Bitmap(all.Width, all.Height, PixelFormat.Format32bppRgb)) using (var small = new Bitmap(w, h, PixelFormat.Format32bppRgb)) using (var g = Graphics.FromImage(full)) using (var s = Graphics.FromImage(small)) {
                s.InterpolationMode = InterpolationMode.Bilinear;
                while (!stop && (seconds == 0 ? clock.Elapsed.TotalHours < 2 : clock.Elapsed.TotalSeconds < seconds)) {
                    long at = clock.ElapsedTicks * 10000000 / Stopwatch.Frequency;
                    try { g.CopyFromScreen(all.Location, Point.Empty, all.Size); } catch (System.ComponentModel.Win32Exception) { Thread.Sleep(200); continue; }   // the lock screen can't be filmed
                    var c = new Arrow { Size = Marshal.SizeOf(typeof(Arrow)) }; if (GetCursorInfo(ref c) && c.Flags == 1) { IntPtr dc = g.GetHdc(); DrawIcon(dc, c.X - all.X, c.Y - all.Y, c.Cursor); g.ReleaseHdc(dc); }
                    var pic = full; if (w != all.Width || h != all.Height) { s.DrawImage(full, 0, 0, w, h); pic = small; }
                    IBuffer b; MFCreateMemoryBuffer(w * h * 4, out b); IntPtr p; int max, now; b.Lock(out p, out max, out now); var d = pic.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppRgb); var row = new byte[w * 4];
                    for (int y = 0; y < h; y++) { Marshal.Copy(d.Scan0 + y * d.Stride, row, 0, row.Length); Marshal.Copy(row, 0, p + y * w * 4, row.Length); } pic.UnlockBits(d); b.Unlock(); b.SetCurrentLength(w * h * 4);
                    ISample m; MFCreateSample(out m); m.AddBuffer(b); m.SetSampleTime(at); m.SetSampleDuration(10000000 / fps); o.WriteSample(i, m); Marshal.ReleaseComObject(m); Marshal.ReleaseComObject(b); last = at; frames++;
                    int rest = (int)(1000 / fps - (clock.ElapsedTicks * 1000 / Stopwatch.Frequency - at / 10000)); if (rest > 0) Thread.Sleep(rest);
                }
            }
            if (frames == 0) throw new InvalidOperationException("I couldn't see the screen."); o.Finish();
        } finally { if (o != null) Marshal.ReleaseComObject(o); MFShutdown(); }
    }
}
}
