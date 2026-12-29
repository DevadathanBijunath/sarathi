using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.RegularExpressions;

namespace Sarathi {
/// Turns what you typed into steps. A step with the skill "ask" is a question to answer in words.
public static class Brain {
    static TinyBrain tiny;
    public static TinyBrain Tiny { get { if (tiny == null) tiny = TinyBrain.Learn(TinyBrain.Resource("examples.txt")); return tiny; } }
    const RegexOptions O = RegexOptions.IgnoreCase;

    public static bool IsQuestion(string t) {
        if (!Regex.IsMatch(t, @"^(?:what|what's|whats|who's|how's|why|who|whose|when|where|which|how|is|are|does|do (?:i|you|we|they)|did|explain|tell me|define|write(?! down)|translate|summari[sz]e|give me (?:an?|some) (?:idea|tip|example)s?)\b", O)) return false;
        double sure; string g = Tiny.Guess(t, out sure);
        return g == "question" || g == "search_or_play" || sure < 0.4;
    }

    static Act Pick(string p, string context) {
        double sure; string g = Tiny.Guess(p, out sure), rest;
        if (sure < 0.18) return null;
        switch (g) {
            case "focus_timer": { string topic = Rules.Core(p, "focus"); return new Act("focus", topic.Length > 45 ? "" : topic, Rules.Length(p) ?? 25); }
            case "stop_timer": return new Act("stop");
            case "break": return new Act("break", "", Rules.Length(p) ?? 5);
            case "add_todo": return new Act("todo", Rules.Core(p, "todo"));
            case "finish_todo": return new Act("done", Rules.Core(p, "done"));
            case "show_todos": return new Act("list");
            case "reminder": {
                var w = Rules.Time(p, out rest);
                if (w != null && context != "" && Regex.IsMatch(rest, @"^(?:remind me|tell me)?$", O)) return new Act("remind", Rules.Core(context, "todo")) { When = w.Value };
                if (w == null) return new Act("todo", Rules.Core(p, "remind"));
                return new Act("remind", Rules.Core(rest, "remind") == "Time's up" ? Rules.Core(p.IndexOf("wake", StringComparison.OrdinalIgnoreCase) >= 0 ? "wake me" : "alarm", "remind") : Rules.Core(rest, "remind")) { When = w.Value };
            }
            case "open_app_or_site": return new Act("open", Rules.Core(p, "open"));
            case "search_or_play": {
                if (Desk.IsCommand(p)) return new Act("no", p);
                var s = Regex.Match(p, "youtube|wikipedia|amazon|github", O);
                return new Act("search", Rules.Core(p, "search") + " " + (s.Success ? s.Value.ToLower() : Regex.IsMatch(p, @"\b(?:play|watch|videos?|songs?|music|listen|put on|hear)\b", O) ? "youtube" : "google"));
            }
            case "show_phone": case "phone_screenshot": return new Act("no", "phone");
            case "show_laptop": return new Act("no", "laptop");
            case "claude_limits": return new Act("no", "limits");
            case "trick": return new Act("trick", p.ToLower().Contains("juggl") ? "juggle" : "dance");
            case "volume": return new Act("volume", Regex.IsMatch(p, "mute|silence", O) ? "mute" : Regex.IsMatch(p, @"too loud|down|lower|quiet|soft|reduce", O) ? "down" : "up");
            case "brightness": return new Act("brightness", Regex.IsMatch(p, @"too bright|\bdim|down|lower|reduce|hurt|darker", O) ? "down" : "up");
            case "media": return new Act("media", Regex.IsMatch(p, "previous|go back|last", O) ? "previous" : Regex.IsMatch(p, "next|skip|don't like", O) ? "next" : "play");
            case "lock": return new Act("lock");
            case "power": return !Regex.IsMatch(p, @"restart|reboot|shut|\boff\b|sleep|power down", O) ? null : new Act("power", Regex.IsMatch(p, "restart|reboot", O) ? "restart" : Regex.IsMatch(p, "sleep", O) ? "sleep" : "shutdown");
            case "screenshot": return new Act("shot");
            case "battery": return new Act("battery");
            case "settings": { string q = context == "" ? p : context + ", " + p; return Desk.AnyPage(q) == null && !Regex.IsMatch(q, "setting|preference", O) ? new Act("no", p) : new Act("settings", q); }
            case "close_app": return new Act("close", Rules.Core(p, "close"));
            case "desktop": return new Act("desktop");
            case "find_file": return new Act("file", Rules.Core(p, "file"));
            case "open_folder": { var f = Regex.Match(p, "downloads?|documents?|pictures?|photos|music|videos?|desktop", O); return new Act("folder", f.Success ? f.Value.ToLower() : "documents"); }
            case "email_draft": return new Act("email", Rules.Core(p, "email"));
            case "message_draft": return new Act("message", Rules.Core(p, "message"));
            case "design": return new Act("design", Rules.Core(p, "design"));
            case "shop": return new Act("shop", Rules.Core(p, "shop"));
            case "take_note": return new Act("note", Rules.Core(p, "note"));
            case "weather": return new Act("weather", Rules.Core(p, "weather"));
            case "time_date": return new Act("now", Regex.IsMatch(p, @"\btime\b", O) ? "time" : "date");
            case "cannot_do": return new Act("no", p);
            default: return new Act("ask", p);
        }
    }

    public static List<Act> Plan(string text) {
        var parts = Rules.Parts(text); var whole = Rules.Parse(text); var o = new List<Act>(); string context = "";
        string draw = Draw.Wants(text); if (draw != null) { o.Add(new Act("draw", draw)); return o; }
        string page = Knack.Quick(text); if (page != null) { o.Add(new Act("knack", page)); return o; }
        if (Web.NewsTopic(text) != null) { o.Add(new Act("ask", text)); return o; }
        if (whole != null && parts.Count < 2) { o.Add(whole); return o; }
        if (parts.Count == 0) { o.Add(new Act("ask", text)); return o; }
        // "I have a test tomorrow, put revising on my list": the first part only explains the rest.
        if (parts.Count > 1 && Rules.Parse(parts[0]) == null && Regex.IsMatch(parts[0], @"^(?:i|im|my|we|there|it)(?=[ '])", O) || parts.Count > 1 && Rules.Parse(parts[0]) == null && parts[0].Split(' ').Length <= 2) { context = parts[0]; parts.RemoveAt(0); }
        foreach (var p in parts) {
            var a = Rules.Parse(p);
            if (a != null && a.Skill == "focus" && a.Text == "" && (context != "" || p.ToLower().EndsWith(" it"))) { var t = o.LastOrDefault(x => x.Skill == "todo"); if (t != null) a.Text = t.Text; }
            else if (a != null && a.Skill == "todo" && context != "" && Regex.IsMatch(a.Text, "^(?:it|that|this|them)$", O)) a.Text = Rules.Core(context, "todo");
            else if (a != null && a.Skill == "open" && a.Text.ToLower() == "settings" && context != "") a = new Act("settings", context);
            if (a == null) a = IsQuestion(p) ? new Act("ask", p) : Pick(p, context) ?? new Act("unsure", p);
            if (o.Count > 0 && a.Key == o[o.Count - 1].Key) continue;   // the same thing said twice
            var app = a.Skill == "close" && Regex.IsMatch(a.Text, "^(?:it|that|this)$", O) ? Regex.Match(context != "" ? context : p, @"\b(?:with|using|need) (?:the |my )?([^,]+?)(?: any ?more| now)?(?:,? (?:and |so )?(?:close|quit|shut).*)?$", O) : Match.Empty; if (app.Success) a.Text = app.Groups[1].Value;
            o.Add(a);
        }
        return o;
    }

    /// SARATHI.exe --eval requests.txt : checks understanding. Nothing is carried out.
    public static void Evaluate(string path) {
        int ok = 0, all = 0; var clock = System.Diagnostics.Stopwatch.StartNew(); int n = Tiny.Examples; Console.WriteLine("learned " + n + " examples in " + clock.ElapsedMilliseconds + " ms"); clock.Restart();
        foreach (var line in System.IO.File.ReadAllLines(path)) {
            int c = line.IndexOf("=>"); if (c < 0) continue;
            string q = line.Substring(0, c).Trim(), want = line.Substring(c + 2).Trim().ToLower(); if (Regex.IsMatch(want, @"^(?:phone|laptop|limits)\|")) continue;   // Mac only
            var got = Plan(q).Select(a => a.Key.ToLower()).ToArray(); var w = want.Split(new[] { " ; " }, StringSplitOptions.None);
            bool good = got.Length == w.Length;
            for (int i = 0; good && i < w.Length; i++) { var x = w[i].Split('|'); var y = got[i].Split(new[] { '|' }, 2); good = x[0] == y[0] && x[1].Split(' ').All(k => y[1].Contains(k)); }
            all++; if (good) ok++; else { double s; string g = Tiny.Guess(q, out s); Console.WriteLine("MISS " + q + "\n     want " + want + "\n     got  " + string.Join(" ; ", got) + "   (" + g + " " + Math.Round(s * 100) + "%)"); }
        }
        Console.WriteLine(ok + "/" + all + " right, " + Math.Round(clock.Elapsed.TotalMilliseconds / Math.Max(1, all), 2) + " ms each, memory " + System.Diagnostics.Process.GetCurrentProcess().WorkingSet64 / 1048576 + " MB");
    }
}
}
