using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.RegularExpressions;

namespace Sarathi {
/// One thing Sarathi can do. Requests are turned into these, and only these, before anything runs.
public class Act {
    public string Skill, Text = ""; public int N; public DateTime When;
    public Act(string skill, string text = "", int n = 0) { Skill = skill; Text = text ?? ""; N = n; }
    /// Short form for the tests: "skill|details".
    public string Key { get {
        if (Skill == "remind") return "remind|" + Text + " @" + Math.Round((When - (Rules.Clock ?? DateTime.Now)).TotalMinutes) + " " + When.ToString("HH:mm");
        return Skill + "|" + (N != 0 ? N + " " : "") + Text;
    } }
}

/// The exact rules. Instant, and tried before the tiny brain.
public static class Rules {
    const RegexOptions O = RegexOptions.IgnoreCase | RegexOptions.CultureInvariant;
    const string Verbs = "open|launch|start|set|put|add|remind|play|search|google|look up|focus|take|stop|show|find|dance|juggle|chase|wear|todo|tick|mark|go to|begin|then|tell|turn|close|lock|mute|write|note|pause|email|make|skip|kill|volume \\d+|brightness \\d+|mute|unmute|read|record|scroll|press|type|copy|paste|undo|refresh|reload|maximi[sz]e|minimi[sz]e|screenshot|capture|switch";
    const string List = "(?:my |the )?(?:to-?do )?(?:list|todos?|tasks)";

    static Match Full(string s, string p) { return Regex.Match(s, "^(?:" + p + ")$", O); }
    static bool Is(string s, string p) { return Full(s, p).Success; }
    static bool Has(string s, string p) { return Regex.IsMatch(s, p, O); }
    static string Squeeze(string s) { return Regex.Replace(s, " {2,}", " "); }

    public static string Tidy(string s) {
        string t = s.Replace("\u2019", "'").Trim(" .!?,\n\r\t".ToCharArray());
        t = Regex.Replace(t, @"^(?:(?:hey|hi|ok|okay)[, ]+)?sarathi[,.!]? +(?=\w)", "", O);
        while (true) {
            var m = Regex.Match(t, @"^(?:(?:hey|hi|ok|okay)[, ]+(?=\w))?(?:sarathi[, ]+)?(?:(?:can|could|would|will) (?:you|u) |please |pls |plz |just |i want you to |i want to |i wanna |let's |lets |help me (?:to )?|then |and |now |also )", O);
            if (!m.Success || m.Length == 0 || m.Length >= t.Length) break;
            t = t.Substring(m.Length);
        }
        t = Regex.Replace(t, @",? (?:please|pls|plz|for me|now|thanks|thank you)$", "", O);
        t = Regex.Replace(t, @"^(open|play|search|close|call|start|show|turn|set|go|google)(?:,| and)? (?=\1\b)", "", O);   // "open and open Chrome"
        return t.Trim(" .!?,".ToCharArray());
    }

    /// "add milk to my list and open Spotify" -> two parts. Splits only where a new instruction begins.
    /// "open youtube, gmail and notes" is three things to open.
    static List<string> Several(string s) {
        var m = Regex.Match(Tidy(s), "^(?:please |can you |could you )*(?:open|launch|open up|go to) (.+)$", O); if (!m.Success) return null; var l = Regex.Split(m.Groups[1].Value, ",? and |, ", O).Select(x => x.Trim()).ToList();
        return l.Count < 2 || l.Count > 6 || l.Any(x => x == "" || x.Split(' ').Length > 3 || Regex.IsMatch(x, @"^(?:" + Verbs + @"|\w+ing|then|also|google|click|type|scroll|press|tap)\b", O) || Parse(x) != null) ? null : l.Select(x => "open " + x).ToList();
    }
    public static List<string> Parts(string s) {
        if (Desk.Whole(s)) return new List<string> { Tidy(s) };
        var whole = new List<string> { Tidy(s) };
        var a = Parse(s);
        if (a != null) {
            if (a.Skill == "todo" && Has(s, @"(?:add|put)(?: it| that| this| them)? (?:to|on|in) " + List + "[.!]?$")) return whole;
            if (a.Skill == "search" && (Has(s, @"(?:search|google|look) (?:it|that|this)(?: up| online)?[.!]?$") || Has(s, @"\b(?:open|go to|go on) (?:" + Places.Engines + ") and (?:search|look|play|watch|find|put on)"))) return whole;
            if (a.Skill == "email" || a.Skill == "message" || a.Skill == "note" || a.Skill == "calc" || a.Skill == "routine" || a.Skill == "remember") return whole;
        }
        var many = Several(s); if (many != null) return many;
        var two = Regex.Match(s, @"^(.*\bweather\b.*?),? and (?=(?:when|what|do|am|how)(?:'s|’s| )(?!.*\bweather\b))(.+)$", O); if (two.Success) return new List<string> { Tidy(two.Groups[1].Value), Tidy(two.Groups[2].Value) };   // two questions in one
        return Regex.Split(s, @"(?:,? and then |,? and also |,? then |,? and |, |; |\. )(?=(?:please |also )?(?:" + Verbs + @")\b)", O).Select(Tidy).Where(x => x != "").ToList();
    }

    /// The detail in a request, once we know its kind: "we ran out of sugar" -> "sugar".
    public static string Core(string s, string kind) {
        string t = Tidy(s);
        Action<string> cut = p => { t = Tidy(Squeeze(Regex.Replace(t, p, " ", O))); };
        switch (kind) {
            case "focus":
                cut(@"(?:for )?\b(?:\d{1,3}|an?|half an|one|two|ten|fifteen|twenty|thirty) ?-?(?:m|mins?|minutes?|h|hrs?|hours?)\b(?: of)?");
                cut(@"^(?:i'm (?:going|about) to |i am going to |time to |let me |start |begin |do |time me (?:while i |for )?|help me |stay |keep |put me in )+");
                cut(@"^(?:focus(?:ed)?|study(?:ing)?|concentrat(?:e|ing)|revis(?:e|ing)|work(?:ing)?|session|timer|time me|count down|pomodoro)\b(?: (?:on|for|mode|session))?");
                cut(@"^(?:of|on|for|while|a|the) "); break;
            case "todo":
                cut(@"^(?:i(?:'ve| have)? ?(?:really )?(?:should|must|need(?:s)?|have|gotta|got|'ve got|still need|want)(?: to)?|gotta|need to|have to|must|we(?:'re| are|'ve| have)? ?(?:ran out of|run out of|out of|need|have no|have to|should|must)(?: to)?|remember to|don't (?:let me )?forget(?: to)?:?|(?:note|jot|write)(?: down)?(?: that)?|new task:?|make a note(?: to| that)?|add|put)\b");
                cut(@"^(?:i )?(?:needs? |have |get |buy )?(?:to )?(?=get my|buy|renew)"); cut(@"^more "); cut(@" left$");
                cut(@",? ?(?:down )?(?:as a task|(?:add|put)(?: it)? (?:to|on|in) " + List + ")$"); break;
            case "done":
                cut(@"^(?:i(?:'ve| have)? )?(?:already |just )*(?:finished|completed|done|did|bought|got|returned|called|cleaned|sorted out|check(?:ed)? off|cross(?:ed)? off|remove|tick off)\b");
                cut(@"(?: (?:is|are|has been|have been|was))?(?: (?:all|now))* (?:done|finished|complete|completed|bought|watered|over)$");
                cut(@" (?:from|off) my list$"); cut(@"^(?:the|my|with) "); break;
            case "remind":
                cut(@"\b(?:remind me|(?:don't|do not) let me forget|wake me(?: up)?|ping me|alert me|nudge me|buzz me|tell me|let me know|set an alarm|warn me|reminder|alarm)\b");
                cut(@"^(?:about|to|that|for|when it's|of) ");
                if (t == "" || Is(t, "for|about|to")) t = Has(s, @"\bwake\b") ? "Wake up" : "Time's up"; break;
            case "open":
                cut(@"^(?:i (?:want|need)(?: to use)? |can i |get |open |load |start |launch |bring |pull |run |take me to |get me to |go to |go on |visit |show me |up )+");
                cut(@"^(?:the|my|to) "); cut(@"(?: up| open| running| app| website| for me)+$"); break;
            case "close": cut(@"^(?:close|quit|exit|shut|kill|end|stop)(?: down)? "); cut(@"^(?:the|my) "); cut(@"(?: app| window| program)$"); break;
            case "file": cut(@"^(?:where(?:'s| is| are| did i (?:save|put))|find|look for|search(?: for)?|locate|show me|i can't find|i lost) "); cut(@"^(?:the|my|a) "); cut(@"^(?:files? (?:called|named|about) |file )"); cut(@"(?: files?| document| on (?:my|this) (?:computer|pc|laptop))$"); break;
            case "email": cut(@"^(?:write|send|draft|compose|make)?(?: an?| the)? ?(?:email|e-mail|mail|reply)\b"); cut(@"^(?:to )"); break;
            case "message": cut(@"^(?:write|send|draft)?(?: an?| the)? ?(?:whatsapp message|whatsapp|text message|text|message|msg|tell)\b"); cut(@"^(?:to )"); break;
            case "design": cut(@"^(?:please )?(?:make|design|create|draw|generate|build)(?: me)?(?: an?| the| some)? ?"); cut(@" for me$"); break;
            case "shop": cut(@"^(?:buy|order|get|purchase|shop for)(?: me)?(?: an?| the| some)? ?"); cut(@" (?:on|from) (?:amazon|flipkart|online)$"); break;
            case "note": cut(@"^(?:write|make|take|save|jot|new|add|open)?(?: down)?(?: an?| the)? ?(?:quick )?note(?:pad)?\b(?: down)?"); cut(@"^(?:that says|saying|that|to|:) ?"); t = t.TrimStart(':', ' '); break;
            case "weather": { var place = Regex.Match(t, @"\b(?:in|at) (?!the\b)(\p{L}[\p{L} ]*?)(?: (?:today|tomorrow|tonight|now|this week))?$", O); if (place.Success) return place.Groups[1].Value; } cut(@"^.*\bweather\b"); cut(@"^(?:like|forecast)\b"); cut(@"^(?:in|at|for) "); cut(@"\b(?:today|tomorrow|now|like|this week|forecast)$"); if (Has(t, "rain|umbrella|hot|cold|weather")) t = ""; return t;
            default:
                cut(@"^(?:i (?:want|feel like|would like)(?: to)? |to |hear(?:ing)? |listen(?:ing)?(?: to)? |watch(?:ing)? |let me |put on |play |search(?: the web)?(?: for)? |find(?: out)?(?: about)? |look(?: up| for)? |show me |some |a |an |me |videos? (?:of|about) |songs? (?:by|of) )+");
                cut(@" (?:online|on the web|on youtube|on google|on the internet)$"); break;
        }
        return t == "" ? Tidy(s) : t;
    }

    static readonly Dictionary<string, int> Words = new Dictionary<string, int> { {"a",1},{"an",1},{"one",1},{"two",2},{"three",3},{"five",5},{"ten",10},{"fifteen",15},{"twenty",20},{"thirty",30},{"forty five",45},{"sixty",60} };
    static int? Number(string s) { int n; if (int.TryParse(s, out n)) return n; return Words.TryGetValue(s.ToLowerInvariant(), out n) ? n : (int?)null; }

    /// "an hour", "45 minutes" -> minutes
    public static int? Length(string s) {
        if (Has(s, @"\bhalf an hour\b")) return 30;
        var m = Regex.Match(s, @"\b(\d{1,3}|an?|one|two|three|five|ten|fifteen|twenty|thirty|sixty)[ -]?(m|mins?|minutes?|h|hrs?|hours?)\b", O);
        if (!m.Success) return null;
        return Number(m.Groups[1].Value) * (char.ToLower(m.Groups[2].Value[0]) == 'h' ? 60 : 1);
    }

    /// Finds a time in the text. Gives back the rest of the text.
    public static DateTime? Clock;   // the tests pretend it is 10 in the morning, so "tonight" means the same whenever they run
    public static DateTime? Time(string s, out string rest) {
        var now = Clock ?? DateTime.Now; rest = s;
        var m = Regex.Match(s, @"\b(?:in|after) (?:(half an hour)|(\d+|an?|one|two|three|five|ten|fifteen|twenty|thirty) ?(s|secs?|seconds?|m|mins?|minutes?|h|hrs?|hours?|days?))\b", O);
        if (m.Success) {
            rest = Tidy(Squeeze(s.Remove(m.Index, m.Length).Insert(m.Index, " ")));
            if (m.Groups[1].Success) return now.AddMinutes(30);
            int n = Number(m.Groups[2].Value) ?? 1; char u = char.ToLower(m.Groups[3].Value[0]);
            return now.AddSeconds((double)n * (u == 'd' ? 86400 : u == 'h' ? 3600 : u == 's' ? 1 : 60));
        }
        var days = new[] { "sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday" };
        var d = Regex.Match(s, @"\b(?:on |this |next )?(today|tonight|tomorrow|" + string.Join("|", days) + @")(?: (morning|afternoon|evening|night))?\b", O);
        var c = Regex.Match(s, @"\b(?:at|by|for|when it's|@) ?(?:(\d{1,2})(?:[:.](\d\d))? ?(am|pm|a\.m|p\.m)?|(noon|midnight))(?: o'?clock)?(?![\w:])|\b(\d{1,2})(?:[:.](\d\d))? ?(am|pm)\b", O);
        if (!d.Success && !c.Success) return null;
        string left = s;
        foreach (var r in new[] { d, c }.Where(x => x.Success).OrderByDescending(x => x.Index)) left = left.Remove(r.Index, r.Length).Insert(r.Index, " ");
        rest = Tidy(Squeeze(left));
        string word = d.Success ? d.Groups[1].Value.ToLower() : null, part = d.Success && d.Groups[2].Success ? d.Groups[2].Value.ToLower() : word == "tonight" ? "night" : "";
        int h = -1, min = 0; string half = "";
        if (c.Success) {
            if (c.Groups[4].Success) { h = c.Groups[4].Value.ToLower() == "noon" ? 12 : 0; half = "24"; }
            else {
                h = int.Parse(c.Groups[1].Success ? c.Groups[1].Value : c.Groups[5].Value);
                string ms = c.Groups[2].Success ? c.Groups[2].Value : c.Groups[6].Value; if (ms != "") min = int.Parse(ms);
                half = (c.Groups[3].Success ? c.Groups[3].Value : c.Groups[7].Value).ToLower().Replace(".", "");
            }
            if (h > 23 || min > 59) return null;
        }
        if (word == null) {
            var tries = half == "pm" ? new[] { h % 12 + 12 } : half == "am" ? new[] { h % 12 } : half == "24" || h >= 12 ? new[] { h } : new[] { h, h + 12 };
            return tries.Select(x => { var q = now.Date.AddHours(x).AddMinutes(min); return q > now ? q : q.AddDays(1); }).Min();
        }
        var day = now.Date;
        if (word == "tomorrow") day = day.AddDays(1);
        else if (Array.IndexOf(days, word) >= 0) { int k = (Array.IndexOf(days, word) - (int)now.DayOfWeek + 7) % 7; day = day.AddDays(k == 0 ? 7 : k); }
        int hour = h >= 0 ? h : part == "afternoon" ? 15 : part == "evening" ? 18 : part == "night" ? 20 : 9;
        if (h >= 0 && half != "24") {
            if (half == "pm") hour = hour % 12 + 12; else if (half == "am") hour %= 12;
            else if (hour < 12 && !Has(s, @"\bwake\b") && (part == "evening" || part == "night" || part == "afternoon" || (hour < 7 && part == ""))) hour += 12;
        }
        var o = day.AddHours(hour).AddMinutes(min);
        if (o <= now) o = word == "today" || word == "tonight" ? now.AddHours(1) : o.AddDays(1);
        return o;
    }

    static string Strip(string s) { return Tidy(Regex.Replace(Tidy(s), @"^(?:to|about|that|of|for) (?:i (?:have|need) to )?", "", O)); }

    public static Act Parse(string raw) {
        string t = Tidy(raw), l = t.ToLowerInvariant(); Match m;
        if (l == "") return null;
        var extra = Desk.Parse(t) ?? Extras.Parse(t) ?? Post.Parse(t); if (extra != null) return extra;
        if (Is(l, "help|commands|what (?:can|do) (?:you|u) do")) return new Act("help");
        if (l == "clear") return new Act("clear");
        var sum = Sums.Try(l); if (sum != null) return new Act("calc", sum);
        // --- the computer
        if (Is(l, "(?:un)?mute(?: (?:it|the )?(?:sound|volume|computer|laptop|pc))?|(?:turn|switch) (?:the )?(?:sound|volume) (?:off|on)|(?:turn|switch) (?:off|on) (?:the )?sound|silence")) return new Act("volume", "mute");
        m = Full(l, @"(?:set |turn |put |make )?(?:the |my )?(volume|sound|brightness|screen brightness)(?: level)? (?:to |at )?(\d{1,3}) ?(?:%|percent)?");
        if (m.Success) return new Act(m.Groups[1].Value.Contains("bright") ? "brightness" : "volume", "set", Math.Max(1, Math.Min(100, int.Parse(m.Groups[2].Value))));
        m = Full(l, @"(?:turn |make |set )?(?:the |my |it )?(?:(volume|sound|music) )?(?:(up|down)|(louder|quieter|softer))(?: (?:the |my )?(volume|sound|music))?(?: a (?:bit|little))?");
        if (m.Success && (m.Groups[1].Success || m.Groups[3].Success || m.Groups[4].Success)) return new Act("volume", m.Groups[2].Value == "up" || m.Groups[3].Value == "louder" ? "up" : "down");
        m = Full(l, @"(increase|raise|decrease|lower|reduce) (?:the |my )?(?:screen )?(volume|sound|brightness)(?: a (?:bit|little))?");
        if (m.Success) return new Act(m.Groups[2].Value == "brightness" ? "brightness" : "volume", Has(m.Groups[1].Value, "increase|raise") ? "up" : "down");
        m = Full(l, @"(?:turn |make |set )?(?:the |my |it )?(?:screen |brightness )?(?:(brighter|dimmer|darker)|(up|down) (?:the )?brightness)|(?:turn )?(?:the |my )?(?:screen )?brightness (up|down)(?: a (?:bit|little))?");
        if (m.Success) return new Act("brightness", Has(m.Value, "brighter|up") ? "up" : "down");
        if (Is(l, "(?:pause|resume|play|stop)(?: (?:the |my |this )?(?:music|song|video|media))?") && l != "stop") return new Act("media", "play");
        m = Full(l, "(?:play |skip to |go to )?(?:the )?(next|previous|last)(?: (?:song|track|video|one))|skip(?: (?:this|the|it)?(?: ?(?:song|track))?)?"); if (m.Success) return new Act("media", Has(l, "prev|last") ? "previous" : "next");
        if (Is(l, "lock(?: (?:my |the |this )?(?:pc|computer|laptop|screen|windows))?")) return new Act("lock");
        if (Is(l, "(?:put (?:my |the |this )?(?:pc|computer|laptop) to sleep|sleep|go to sleep)")) return new Act("power", "sleep");
        if (Is(l, "(?:restart|reboot)(?: (?:my |the |this )?(?:pc|computer|laptop|windows))?")) return new Act("power", "restart");
        if (Is(l, "(?:shut ?down|turn off|switch off|power off)(?: (?:my |the |this )?(?:pc|computer|laptop|windows))?") && l != "turn off" && l != "switch off") return new Act("power", "shutdown");
        if (Is(l, "(?:take (?:a |me a )?)?screen ?shot(?: (?:of )?(?:my |the |this )?(?:screen|pc|computer))?|capture (?:my |the )?screen")) return new Act("shot");
        if (Is(l, "(?:how much |what's (?:my |the )?|check (?:my |the )?|show )?battery(?: (?:level|life|percentage|left|is left|status|do i have|do i have left))*|how much charge(?: is left| do i have)?|is it charging")) return new Act("battery");
        if (Is(l, "(?:show (?:me )?(?:the |my )?desktop|minimi[sz]e (?:everything|all|all windows)|hide (?:all )?(?:my )?windows)")) return new Act("desktop");
        m = Full(l, @"(?:turn (?:on|off) |switch (?:on|off) |open |connect (?:to )?|show )(?:the |my )?(wi-?fi|bluetooth|airplane mode|hotspot|night light|dark mode|vpn)(?: settings)?(?: (?:on|off))?|turn (?:the |my )?(wi-?fi|bluetooth|airplane mode|hotspot|night light|dark mode) (?:on|off)");
        if (m.Success) return new Act("settings", (m.Groups[1].Value + m.Groups[2].Value).Replace("-", ""));
        m = Full(l, @"(?:open |go to |show )(?:the |my )?(\w+(?: \w+)?) settings"); if (m.Success && !Is(m.Groups[1].Value, "the|my")) return new Act("settings", m.Groups[1].Value);
        m = Full(t, @"(?:close|quit|exit|kill) (?:the |my )?([^,]{1,40}?)(?: app| window)?"); if (m.Success && !Has(l, "timer|session|focus|all ")) return new Act("close", m.Groups[1].Value);
        if (Is(l, "what(?:'s| is) the time(?: now)?|what time is it(?: now)?|(?:the )?time|tell me the time")) return new Act("now", "time");
        if (Is(l, "what(?:'s| is) (?:the |today's )?(?:date|day)(?: today| is it)?|what day is it(?: today)?|(?:today's )?date")) return new Act("now", "date");
        m = Full(t, @"(?:open (?:up )?|show |go to )(?:me )?(?:the |my )?(downloads|documents|pictures|photos|music|videos|desktop)(?: folder)?"); if (m.Success) return new Act("folder", m.Groups[1].Value.ToLower());
        m = Full(t, @"(?:where(?:'s| is| did i (?:save|put))|find|look for|locate) (?:the |my )?(.+? (?:file|files|document|pdf|folder)|(?:file|files|document|pdf) .+)"); if (m.Success) return new Act("file", Core(t, "file"));
        m = Full(t, @"(?:make|take|write|save|new) (?:a |down )?(?:quick )?note(?: down)?[: ]+(.+)|note(?: that)?: ?(.+)"); if (m.Success && !Has(t, "note (?:to|down) (?:self )?(?:buy|call|pay)")) return new Act("note", Core(t, "note"));
        m = Full(t, @"(?:write |send |draft |compose )?(?:an? |the )?(?:email|e-mail|mail) (?:to )?(.+)"); if (m.Success) return new Act("email", Core(t, "email"));
        m = Full(t, @"(?:send (?:an? )?)?(?:whatsapp|text|message|msg) (?:to )?(.+)"); if (m.Success && !Has(l, @"^text (?:file|editor|size)")) return new Act("message", Core(t, "message"));
        m = Full(t, @"(?:tell|let) (\w+)(?: know)? (?:on|by|over|through|via) (?:whatsapp|text|message) (?:that )?(.+)"); if (m.Success) return new Act("message", m.Groups[1].Value + ", " + m.Groups[2].Value);
        if (Is(l, "(?:play|go to|go back to) the (?:song|track|video|one) before(?: (?:this|that)(?: one)?)?")) return new Act("media", "previous");
        if (Has(l, @"\bweather\b|will it rain|do i need an umbrella") && !Has(l, "search|google")) return new Act("weather", Core(t, "weather"));

        // --- timer, list, reminders, search: the same as on the Mac
        if (Is(l, "stop focus|end focus|stop|unfocus|(?:stop|cancel|end)(?: the| my)? timer|stop focusing")) return new Act("stop");
        if (Is(l, "dance|juggle|trip|chase")) return new Act("trick", l);
        if (Is(l, "chase (?:my cursor|cursor|me|my mouse)")) return new Act("trick", "chase");
        if (Is(l, "(?:show )?(?:my )?(?:list|to-?dos)|show my list|what(?:'?s| is) on my list|what do i have to do")) return new Act("list");
        if (Is(l, "(?:show me |tell me )?what (?:do )?(?:i|i've) (?:still )?(?:have|need|got) (?:left )?to (?:do|finish|get done)(?: today| now)?|what(?:'s| is) left to do(?: today)?")) return new Act("list");
        m = Full(l, "(?:do |show me )?(?:a |your |some )?(?:little |silly |quick |happy )?(?:dance|juggle|juggling|dancing)(?: moves?)?(?: for me)?"); if (m.Success) return new Act("trick", l.Contains("juggl") ? "juggle" : "dance");
        if (Is(l, "(?:how (?:long|much time|many minutes) (?:is |are |do i have )?left)(?: on (?:my|the) timer)?|time left|how much time is left")) return new Act("left");
        if (Is(l, "focus|focus mode|start focus(?:ing)?|start focus mode|turn on focus(?: mode)?")) return new Act("focus", "", 25);
        m = Full(t, @"(.+?),? (?:and )?(?:please )?(?:add|put)(?: it| that| this| them)? (?:to|on|in) " + List);
        if (m.Success && !m.Groups[1].Value.ToLower().StartsWith("add ") && !Has(m.Groups[1].Value, @", .*\b(?:open|start|remind)\b")) return new Act("todo", Core(m.Groups[1].Value, "todo"));
        m = Full(t, @"(.+?),? (?:and )?(?:search|google|look)(?: for)? (?:it|that|this)(?: up| online)?"); if (m.Success) return new Act("search", m.Groups[1].Value + " google");
        const string unit = "(m|min|mins|minutes?|h|hrs?|hours?)", num = @"(\d{1,3}|an|one|two|ten|fifteen|twenty|thirty|forty five|sixty)";
        foreach (var p in new[] {
            @"(?:set|start|begin|put on|do|run|let me do|time)?(?: me)? ?(?:a |an )?(?:focus )?(?:timer|focus|focus mode|focus session)?(?: of| for)? ?" + num + "[ -]?" + unit + "(?: (?:focus )?(?:timer|focus|focus session|session))?(?: (?:for|on|to do|to|of) (.+))?",
            @"(?:set|start|begin|run) (?:a |an )?" + num + "[ -]?" + unit + " (.+?) (?:timer|session)",
            @"(?:study|work|revise|read|practi[sc]e)(?: for)? " + num + "[ -]?" + unit + "(?: (?:on|of) (.+))?" }) {
            m = Full(t, p);
            if (m.Success) { string w = m.Groups[3].Value; return new Act("focus", Is(w, "it|that|this|me") ? "" : w, (Number(m.Groups[1].Value) ?? 25) * (char.ToLower(m.Groups[2].Value[0]) == 'h' ? 60 : 1)); }
        }
        m = Full(t, @"focus (\d{1,3}) ?(?:m|mins?|minutes?)?(?: (?:on |for )?(.+))?"); if (m.Success) return new Act("focus", m.Groups[2].Value, int.Parse(m.Groups[1].Value));
        int? len = Length(t);
        m = Full(t, @"(?:study|revise|practi[sc]e|work on|read) (.+?) for (?:.+)"); if (m.Success && len != null) return new Act("focus", m.Groups[1].Value, len.Value);
        m = Full(t, @"(?:start|begin) (?:studying|revising|reading|practi[sc]ing|working on|writing)(?: (.+?))?(?: for .+)?"); if (m.Success) return new Act("focus", m.Groups[1].Value, len ?? 25);
        m = Full(t, @"focus on (.+?)(?: for (?:\d{1,3}) ?" + unit + ")?"); if (m.Success) return new Act("focus", m.Groups[1].Value, len ?? 25);
        m = Full(t, @"(?:take |start |have )?(?:a |an )?(?:(\d{1,2})[ -]?(?:m|min|mins|minutes?)? )?break(?: (?:for |of )?(\d{1,2}).*)?"); if (m.Success) { int n; return new Act("break", "", int.TryParse(m.Groups[1].Success ? m.Groups[1].Value : m.Groups[2].Value, out n) ? n : 5); }
        m = Full(t, @"(?:give me|do|spend) .+? (?:of|on|doing) (.+?)(?: time)?"); if (m.Success && len != null && !Has(t, "more")) return new Act("focus", m.Groups[1].Value, len.Value);
        if (Is(t, "(?:take|have|i need) (?:a |some )?(?:quick |short |little )?(?:breather|rest|break)")) return new Act("break", "", 5);
        m = Full(t, @"(?:add|give me)(?: another)? (\d{1,3}|one|two|three|five|ten|fifteen|twenty|thirty) ?(?:more )?(?:m|min|mins|minutes)(?: more)?(?: to (?:the|my) timer)?"); if (m.Success) return new Act("extend", "", Number(m.Groups[1].Value) ?? 5);
        m = Full(t, @"(?:set a reminder|set reminder|reminder|remind me|remind)\b[: ]*(.*)");
        if (m.Success) {
            string x; var w = Time(m.Groups[1].Value, out x); string what = Strip(w == null ? m.Groups[1].Value : x);
            if (what == "") return null;
            return w == null ? new Act("todo", what) : new Act("remind", what) { When = w.Value };
        }
        m = Full(t, @"(?:add|put|write|stick) (.+?) (?:to|on|in|into|onto) (?:my |the )?(?:to-?do|to do|todo|shopping|grocery|groceries)?s? ?(?:list|to-?dos?|to do)"); if (m.Success) return new Act("todo", m.Groups[1].Value);
        string junk;
        m = Full(t, @"(?:(?:i )?(?:need to |have to |must )|don't let me forget to )?(?:remember|not forget) to (.+)"); if (m.Success && Time(t, out junk) == null) return new Act("todo", m.Groups[1].Value);
        m = Full(t, @"(?:todo|to-do|to do|add todo|add a todo|add to-do|new todo|add to my list|add to list)[: ]+(.+)"); if (m.Success) return new Act("todo", Strip(m.Groups[1].Value));
        m = Full(t, @"add ([a-z].+)"); if (m.Success && !Has(m.Groups[1].Value, @"\d")) return new Act("todo", m.Groups[1].Value);
        m = Full(t, @"(?:tick off|tick|done with|done|finished|mark|i finished|i've finished|i did|i've done|i'm done with|i(?:'ve| have)? already (?:did|done|bought|finished|got)|cross off|cross out)[: ]+(.+?)(?: as done| off my list| from my list| off)?"); if (m.Success) return new Act("done", m.Groups[1].Value);
        m = Full(l, @"(?:wear|put on|outfit)(?: an?| the| your)? ?(\w+)(?: hat| outfit)?"); if (m.Success && Sprite.Outfits.Contains(m.Groups[1].Value)) return new Act("wear", m.Groups[1].Value);
        const string site = "(" + Places.Engines + ")";
        m = Full(t, "(?:search|look|google) (?:on |up on )?" + site + " for (.+)"); if (m.Success) return new Act("search", m.Groups[2].Value + " " + Places.Engine(m.Groups[1].Value));
        m = Full(t, "(?:open|go to|go on) " + site + " and (?:search|look)(?: up)?(?: for)? (.+)"); if (m.Success) return new Act("search", m.Groups[2].Value + " " + Places.Engine(m.Groups[1].Value));
        m = Full(t, "(?:open|go to|go on) youtube and (?:play|watch|find|put on) (.+)"); if (m.Success) return new Act("search", m.Groups[1].Value + " youtube");
        m = Full(t, "(?:open|get|show|give)?(?: me)? ?(?:the )?(?:directions|route|navigate|navigation) to (.+)"); if (m.Success) return new Act("search", m.Groups[1].Value + " directions");
        m = Full(t, @"(?:find|show|get)(?: me)? (?:some |a few )?(?:images|pictures|photos|pics) of (?!my |me\b|our )(.+)"); if (m.Success) return new Act("search", m.Groups[1].Value + " images");
        m = Full(t, "play (.+?) (?:on|in) spotify"); if (m.Success) return new Act("search", m.Groups[1].Value + " spotify");
        m = Full(t, @"(?:find|show|get)(?: me)? (?:a |some |any )?(?:good )?(?:videos?|songs?|music)(?: about| on| of| by| from)? (.+)"); if (m.Success) return new Act("search", m.Groups[1].Value + " youtube");
        m = Full(t, @"(?:search for|search up|search|google|look up|find(?: me)?)(?: for)? (.+?)(?: (?:on|in) " + site + ")?"); if (m.Success) return new Act("search", m.Groups[1].Value + " " + (m.Groups[2].Success ? Places.Engine(m.Groups[2].Value) : "google"));
        m = Full(t, @"(?:play|watch) (.+?)(?: on youtube)?"); if (m.Success && !Has(t, " on spotify$")) return new Act("search", m.Groups[1].Value + " youtube");
        m = Full(t, @"(?:open|launch|start|visit|pull up|bring up|fire up|run|go to|switch to|jump to) (?:up )?(?:the |my )?([^,]{1,60}?)(?: app| website)?"); if (m.Success && m.Groups[1].Value.Split(' ').Length <= 4) return new Act("open", m.Groups[1].Value);
        return null;
    }
}

/// Sums and unit changes, worked out exactly. Never guessed by an AI.
public static class Sums {
    static readonly Dictionary<string, double[]> Units = new Dictionary<string, double[]> { // kind, size
        {"mm",new[]{1,0.001}},{"cm",new[]{1,0.01}},{"m",new[]{1,1.0}},{"km",new[]{1,1000.0}},{"in",new[]{1,0.0254}},{"ft",new[]{1,0.3048}},{"mi",new[]{1,1609.344}},
        {"g",new[]{2,1.0}},{"kg",new[]{2,1000.0}},{"lb",new[]{2,453.59237}},{"oz",new[]{2,28.349523125}},{"ml",new[]{3,1.0}},{"l",new[]{3,1000.0}},{"kmh",new[]{4,1.0}},{"mph",new[]{4,1.609344}} };
    static string Unit(string s) {
        s = s.Trim().ToLower(); if (s.EndsWith("s") && s.Length > 3) s = s.Substring(0, s.Length - 1);
        switch (s) { case "inche": case "inch": return "in"; case "foot": case "feet": return "ft"; case "mile": return "mi"; case "metre": case "meter": return "m"; case "kilometre": case "kilometer": return "km"; case "centimetre": case "centimeter": return "cm"; case "millimetre": case "millimeter": return "mm"; case "kilo": case "kilogram": case "kgs": return "kg"; case "gram": return "g"; case "pound": case "lbs": return "lb"; case "ounce": return "oz"; case "litre": case "liter": return "l"; case "millilitre": case "milliliter": return "ml"; case "celsiu": case "celsius": case "c": return "c"; case "fahrenheit": case "f": return "f"; case "km/h": case "kph": return "kmh"; }
        return s;
    }
    static string Show(double d) { return Math.Round(d, 6).ToString("#,0.######", CultureInfo.InvariantCulture); }

    public static string Try(string l) {
        l = Regex.Replace(l, @"^(?:what(?:'s| is|s)|calculate|work out|how much is|compute|convert|solve)\s+", "").TrimEnd('?', '=', ' ');
        l = Regex.Replace(l, @"^how many ([a-z]+) (?:are |is )?(?:there )?in (?:an? )?(\d+(?:\.\d+)?)? ?([a-z]+)$", m => (m.Groups[2].Success ? m.Groups[2].Value : "1") + " " + m.Groups[3].Value + " in " + m.Groups[1].Value);
        var u = Regex.Match(l, @"^(-?\d+(?:\.\d+)?) ?(?:degrees? )?([a-z/]+) (?:in|to|into) (?:degrees? )?([a-z/]+)$");
        if (u.Success) {
            double v = double.Parse(u.Groups[1].Value, CultureInfo.InvariantCulture); string a = Unit(u.Groups[2].Value), b = Unit(u.Groups[3].Value);
            if (a == "c" && b == "f") return Show(v * 9 / 5 + 32) + " \u00B0F"; if (a == "f" && b == "c") return Show((v - 32) * 5 / 9) + " \u00B0C";
            double[] x, y; if (Units.TryGetValue(a, out x) && Units.TryGetValue(b, out y) && x[0] == y[0]) return Show(v * x[1] / y[1]) + " " + b;
        }
        string e = Regex.Replace(l, @"(\d),(?=\d{3}\b)", "$1");
        e = Regex.Replace(e, @"(\d+(?:\.\d+)?) ?(?:%|percent) of ", "($1/100)*"); e = Regex.Replace(e, @"\bsquare root of (\d+(?:\.\d+)?)", "($1)^0.5");
        e = Regex.Replace(e, @"\b(?:plus|and)\b", "+"); e = Regex.Replace(e, @"\bminus\b", "-"); e = Regex.Replace(e, @"\b(?:times|multiplied by|into|x)\b|(?<=\d)x(?=\d)|\u00D7", "*"); e = Regex.Replace(e, @"\b(?:divided by|over)\b|\u00F7", "/"); e = Regex.Replace(e, @"\bsquared\b", "^2"); e = Regex.Replace(e, @"\bcubed\b", "^3"); e = e.Replace("to the power of", "^").Replace(" ", "");
        if (!Regex.IsMatch(e, @"^[\d.+\-*/^()]+$") || !Regex.IsMatch(e, @"\d.*[+\-*/^].*\d") || Regex.IsMatch(l, @"^\d{1,2}[-/]\d{1,2}[-/]\d{2,4}$") || e.Length > 200) return null;
        try { int i = 0; double r = Add(e, ref i); if (i != e.Length || double.IsNaN(r) || double.IsInfinity(r)) return null; return Show(r); } catch (FormatException) { return null; }
    }
    static double Add(string s, ref int i) { double v = Mul(s, ref i); while (i < s.Length && (s[i] == '+' || s[i] == '-')) { char o = s[i++]; double r = Mul(s, ref i); v = o == '+' ? v + r : v - r; } return v; }
    static double Mul(string s, ref int i) { double v = Neg(s, ref i); while (i < s.Length && (s[i] == '*' || s[i] == '/')) { char o = s[i++]; double r = Neg(s, ref i); v = o == '*' ? v * r : v / r; } return v; }
    static double Neg(string s, ref int i) { if (i < s.Length && s[i] == '-') { i++; return -Neg(s, ref i); } double v = Atom(s, ref i); if (i < s.Length && s[i] == '^') { i++; return Math.Pow(v, Neg(s, ref i)); } return v; }
    static double Atom(string s, ref int i) {
        if (i < s.Length && s[i] == '(') { i++; double v = Add(s, ref i); if (i >= s.Length || s[i] != ')') throw new FormatException(); i++; return v; }
        int a = i; while (i < s.Length && (char.IsDigit(s[i]) || s[i] == '.')) i++; if (a == i) throw new FormatException();
        return double.Parse(s.Substring(a, i - a), CultureInfo.InvariantCulture);
    }
}
}
