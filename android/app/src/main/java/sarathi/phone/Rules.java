package sarathi.phone;

import java.util.*;
import java.util.regex.*;

/** Turns what you say into things a phone can do. Instant, and with no AI. Tested by tests/phone.txt. */
class Rules {
    static class Act { final String skill, x, y; final int n; Act(String s, String x, String y, int n) { skill = s; this.x = x; this.y = y; this.n = n; } String key() { return skill + "|" + ((n != 0 ? n + " " : "") + x).trim() + (y.isEmpty() ? "" : " | " + y); } }
    static String tidy(String s) {
        String t = s.replace('’', '\'').trim().replaceAll("[ .!?,\n]+$", "").replaceFirst("(?i)^(?:(?:hey|hi|ok|okay)[, ]+)?sarathi[,.!]? +", ""), was;
        do { was = t; t = t.replaceFirst("(?i)^(?:(?:can|could|would|will) (?:you|u) |please |pls |just |i want you to |i want to |i wanna |let's |then |and |now |also )(?=.)", ""); } while (!t.equals(was));
        return t.replaceFirst("(?i),? (?:please|pls|for me|now|thanks|thank you)$", "").trim();
    }
    private static final String VERBS = "open|launch|start|set|turn|switch|call|ring|text|send|message|take|lock|play|pause|resume|skip|next|go|scroll|tap|press|click|type|write|read|search|google|show|close|mute|unmute|remind|navigate|directions|reply|increase|decrease|wake|make|copy|find";
    static List<String> parts(String s) { List<String> l = new ArrayList<>(); if (parse(tidy(s)) != null && has(tidy(s), "^(?:text|send|message|reply|remind|type|write|whatsapp)\\b|^(?:open |go to )?(?:youtube|google|spotify|maps|play store|amazon|flipkart) (?:and |then )*(?:search|look|play|find)\\b")) { l.add(tidy(s)); return l; } for (String p : tidy(s).split("(?i)(?:,? and then |,? then |,? and |, |; |\\. )(?=(?:please |also )?(?:" + VERBS + ")\\b)")) { p = tidy(p); if (!p.isEmpty()) l.add(p); } return l; }
    private static boolean has(String t, String p) { return Pattern.compile(p, Pattern.CASE_INSENSITIVE).matcher(t).find(); }
    private static Act a(String s) { return new Act(s, "", "", 0); } private static Act a(String s, String x) { return new Act(s, x.trim(), "", 0); } private static Act a(String s, String x, String y) { return new Act(s, x.trim(), y.trim(), 0); } private static Act a(String s, String x, int n) { return new Act(s, x.trim(), "", n); }
    private static final Map<String, Integer> WORDS = new HashMap<>(); static { String[] w = "a an one two three four five six seven eight nine ten fifteen twenty thirty forty fifty sixty".split(" "); int[] n = {1, 1, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 15, 20, 30, 40, 50, 60}; for (int k = 0; k < w.length; k++) WORDS.put(w[k], n[k]); }
    static int number(String s) { try { return Integer.parseInt(s); } catch (NumberFormatException e) { Integer n = WORDS.get(s.toLowerCase(Locale.ROOT)); return n == null ? 0 : n; } }
    /** Minutes after midnight, or -1. */
    static int clock(String s) {
        s = s.toLowerCase(Locale.ROOT).replace(".", "").trim(); if (s.equals("noon")) return 720; if (s.equals("midnight")) return 0; String[] g = Where.m(s, "(\\d{1,2})(?:[: ](\\d\\d))? ?(am|pm)?(?: o'?clock)?(?: (?:in the )?(morning|evening|night|afternoon))?"); if (g == null) return -1; int h = Integer.parseInt(g[1]), m = g[2].isEmpty() ? 0 : Integer.parseInt(g[2]); if (h > 23 || m > 59) return -1; boolean pm = g[3].equals("pm") || g[4].matches("evening|night|afternoon"), am = g[3].equals("am") || g[4].equals("morning"); if (pm && h < 12) h += 12; if (am && h == 12) h = 0; return h * 60 + m;
    }
    static Act parse(String raw) {
        String t = tidy(raw), l = t.toLowerCase(Locale.ROOT); String[] g; if (l.isEmpty()) return null;
        if (l.matches("help|what (?:can|do) (?:you|u) do|commands")) return a("help");
        if (l.matches("(?:what(?:'s| is) (?:the |my )?)?(?:phone )?battery(?: level| percentage| status)?|how much (?:battery|charge)(?: do i have| is)?(?: left)?|(?:show|check) (?:me )?(?:my |the )?battery")) return a("battery");
        if (l.matches("what(?:'s| is) the time|what time is it|time|tell me the time")) return a("now", "time"); if (l.matches("what(?:'s| is) (?:the date|today's date|today)|what day is it(?: today)?|date")) return a("now", "date");
        if ((g = Where.m(l, "(?:turn |switch |put )?(?:the |my )?(on|off)? ?(?:the |my )?(?:torch|flash ?light|flash)(?: light)?(?: (on|off))?")) != null) return a("torch", (g[1] + g[2]).equals("off") ? "off" : "on");
        if ((g = Where.m(l, "(?:set |turn |put )?(?:the |my )?(?:volume|sound)(?: level)? (?:to |at )?(\\d{1,3}) ?(?:%|percent)?")) != null) return a("volume", "set", Math.min(100, Integer.parseInt(g[1])));
        if (l.matches("(?:turn |make )?(?:the |my |it )?(?:volume |sound |music )?(?:up|louder)(?: (?:the )?(?:volume|sound|music))?|increase (?:the )?(?:volume|sound)")) return a("volume", "up"); if (l.matches("(?:turn |make )?(?:the |my |it )?(?:volume |sound |music )?(?:down|quieter|softer|lower)(?: (?:the )?(?:volume|sound|music))?|decrease (?:the )?(?:volume|sound)")) return a("volume", "down");
        if (l.matches("mute|silence|silent|(?:turn |switch )?(?:on )?(?:put )?(?:my |the )?(?:phone )?(?:on |to )?(?:silent|mute)(?: mode)?(?: on)?|mute (?:my |the )?(?:phone|sound|volume)")) return a("volume", "mute"); if (l.matches("unmute(?: (?:my |the )?(?:phone|sound|volume))?|(?:turn )?(?:off )?silent(?: mode)? ?(?:off)?")) return a("volume", "unmute");
        if (l.matches("(?:pause|stop|resume)(?: (?:the |my |this )?(?:music|song|video|media|playback|audio))?|play(?: (?:the |my )?music)?")) return a("media", "play"); if (l.matches("(?:next|skip)(?: (?:the |this )?(?:song|track|video|one))?|play the next (?:song|track)")) return a("media", "next"); if (l.matches("(?:previous|last)(?: (?:song|track))|go back a song|play the (?:previous|last) (?:song|track)")) return a("media", "previous");
        if (l.matches("(?:take |grab |get )?(?:me )?(?:an? |the )?(?:screen ?shot|screen ?grab)(?: (?:of )?(?:this|(?:my |the |this )?(?:phone(?: screen)?|screen)))?|capture (?:my |the )?screen")) return a("shot");
        if (l.matches("lock(?: (?:my |the |this )?(?:phone|screen|device))?(?: screen)?")) return a("lock"); if (l.matches("(?:go )?(?:to )?(?:the )?home(?: screen)?")) return a("press", "home"); if (l.matches("(?:go |press )?back")) return a("press", "back"); if (l.matches("(?:show |open )?(?:my |the )?(?:recent apps|recents|open apps|app switcher)|switch apps?")) return a("press", "recents"); if (l.matches("(?:open|pull down|show) (?:the |my )?(?:notification (?:panel|shade|bar)|quick settings)")) return a("press", l.contains("quick") ? "quick" : "shade");
        if ((g = Where.m(l, "(?:scroll|swipe|page)(?: (up|down))?(?: .*)?")) != null) return a("scroll", g[1].isEmpty() ? "down" : g[1]);
        if (l.matches("(?:read|show|check|tell)(?: me)?(?: (?:all )?(?:my|the|new|any|unread|latest))* (?:notifications?|messages?|texts?|whatsapps?)|(?:do i have |any |what are |what's )(?:any |my )?(?:new |unread )?(?:notifications?|messages?|texts?)")) return a("notes"); if ((g = Where.m(l, "(?:read|show|check)(?: me)?(?: (?:my|the|new|any|latest))* (?:notifications?|messages?|texts?|whatsapps?) (?:from|on|in) (.+)")) != null) return a("notes", g[1]);
        if ((g = Where.m(t, "reply(?: to (.+?))?(?: (?:saying|with|that|and say)|:) (.+)")) != null) return a("reply", g[1], g[2]);
        if ((g = Where.m(l, "(?:set|start|create|make)? ?(?:an? |the )?timer (?:for |of )?(\\d+|[a-z]+) ?-?(seconds?|secs?|minutes?|mins?|hours?|hrs?)|(?:set|start) (?:an? )?(\\d+|[a-z]+)[ -](second|sec|minute|min|hour|hr)s? timer")) != null) { int n = number(g[1] + g[3]); char u = (g[2] + g[4]).charAt(0); if (n > 0) return a("timer", "", n * (u == 'h' ? 3600 : u == 'm' ? 60 : 1)); }
        if ((g = Where.m(l, "(?:set|create|make|put)? ?(?:an? |the |my )?alarm (?:for |at |to )?(.+)|wake me(?: up)? (?:at |by )?(.+)")) != null) { String w = (g[1] + g[2]).replaceFirst("(?:for |at )", "").replaceFirst(" ?(?:tomorrow|today|tonight) ?", " ").trim(); int c = clock(w); if (c >= 0) return a("alarm", "", c == 0 ? 1440 : c); }
        if ((g = Where.m(t, "remind me (?:to |about )?(.+?) (?:at|by) ([^ ]+(?: ?[ap]\\.?m\\.?)?)")) != null && clock(g[2]) >= 0) return new Act("remind", g[1], "", clock(g[2]) == 0 ? 1440 : clock(g[2])); if ((g = Where.m(t, "remind me (?:at|by) ([^ ]+(?: ?[ap]\\.?m\\.?)?) (?:to |about )?(.+)")) != null && clock(g[1]) >= 0) return new Act("remind", g[2], "", clock(g[1]) == 0 ? 1440 : clock(g[1])); if ((g = Where.m(t, "remind me in (\\d+|\\w+) (minutes?|mins?|hours?|hrs?) (?:to |about )?(.+)")) != null && number(g[1]) > 0) return new Act("remindin", g[3], "", number(g[1]) * (Character.toLowerCase(g[2].charAt(0)) == 'h' ? 60 : 1)); if ((g = Where.m(t, "remind me (?:to |about )?(.+?) in (\\d+|\\w+) (minutes?|mins?|hours?|hrs?)")) != null && number(g[2]) > 0) return new Act("remindin", g[1], "", number(g[2]) * (Character.toLowerCase(g[3].charAt(0)) == 'h' ? 60 : 1));
        if ((g = Where.m(t, "(?:make a )?(?:phone )?(?:call|dial|phone)(?: to| up)? (.+?)(?: on (?:the |my )?phone)?")) != null) return a("call", g[1]);
        if ((g = Where.m(t, "(?:send |write )?(?:an? )?(?:whatsapp)(?: message)?(?: to)? (.+?)(?: (?:saying|that|and say|to say)|:|,) (.+)")) != null || (g = Where.m(t, "(?:text|message|send(?: an?)?(?: message| text)?(?: to)?) (.+?) on whatsapp(?: (?:saying|that|and say)|:|,)? (.+)")) != null) return a("whatsapp", g[1], g[2]);
        if ((g = Where.m(t, "(?:send |write )?(?:an? )?(?:text|sms|message)(?: message)?(?: to)? (.+?)(?: (?:saying|that|and say|to say)|:|,) (.+)")) != null) return a("text", g[1], g[2]);
        if ((g = Where.m(t, "(?:type|write|enter) (?:in )?(.+)")) != null && !l.startsWith("write a ") && !l.startsWith("write me ")) return a("type", g[1]);
        if ((g = Where.m(t, "(?:tap|click|press|hit|push)(?: on)?(?: the)? (.+?)(?: (?:button|icon|tab|link))?")) != null) return a("tap", g[1]);
        if (l.matches("what(?:'s| is) on (?:my|the|this) screen|read (?:my |the |this )?(?:screen|page)(?: (?:to me|out loud))?")) return a("screen");
        if ((g = Where.m(l, "(?:turn|switch) (?:on|off) (?:the |my )?(wi-?fi|bluetooth|mobile data|data|hotspot|location|gps|airplane mode|flight mode|do not disturb|dnd|dark mode|nfc)")) != null || (g = Where.m(l, "(?:turn|switch) (?:the |my )?(wi-?fi|bluetooth|mobile data|data|hotspot|location|gps|airplane mode|flight mode|do not disturb|dnd|dark mode|nfc) (?:on|off)")) != null) return a("settings", g[1]);
        if ((g = Where.m(l, "(?:open |go to |show )?(?:the |my |phone )*settings(?:(?:,? and then|,? then|,? and|,)? (?:open |go to |tap )?(?:the )?(.+?))?(?: settings| page)?")) != null) return a("settings", g[1]); if ((g = Where.m(l, "(?:open |go to |show )(?:the |my )?(.+?) settings")) != null) return a("settings", g[1]);
        if (l.matches("(?:open |start )?(?:the |my )?camera|take (?:an? )?(?:photo|picture|pic)(?: .*)?")) return a("camera", ""); if (l.matches("(?:take |open )?(?:an? |the )?(?:selfie)(?: camera)?|take a (?:photo|picture) of me")) return a("camera", "front"); if (l.matches("(?:record|take|shoot|start)(?: recording)?(?: an?)? video")) return a("camera", "video");
        if ((g = Where.m(l, "(?:navigate|directions|take me|drive|get directions|how do i get)(?: me)? to (.+)")) != null) return a("map", g[1]);
        if ((g = Where.m(t, "(?:open |go to )?(youtube|google|spotify|maps|play store|amazon|flipkart) (?:and |then )*(?:search|look|play|find)(?: for)? (.+)")) != null) return a("search", g[2], g[1].toLowerCase(Locale.ROOT)); if ((g = Where.m(t, "(?:play|watch) (.+?)(?: (?:on|in) (youtube|spotify))?")) != null) return a("search", g[1], g[2].isEmpty() ? "youtube" : g[2].toLowerCase(Locale.ROOT)); if ((g = Where.m(t, "(?:search|google|look up)(?: for)? (.+?)(?: (?:on|in) (youtube|google|spotify|maps|play store|amazon|flipkart))?")) != null) return a("search", g[1], g[2].isEmpty() ? "google" : g[2].toLowerCase(Locale.ROOT));
        if ((g = Where.m(l, "(?:open|launch|start|go to|show me|switch to)(?: up)? (?:the |my )?(.+?)(?: app)?")) != null) return a("open", g[1]);
        if ((g = Where.m(l, "(?:find|show|where is|where's) (?:my |the )?(.*(?:photo|picture|file|document|pdf|screenshot|video|download).*)")) != null) return a("file", g[1]);
        if (l.matches("(?:where(?:'s| is) my phone|ring|make a (?:sound|noise)|find my phone)")) return a("ring");
        return null;
    }

    // --- what the AI says, and what it's asked
    private static final String LOW = "\u2080\u2081\u2082\u2083\u2084\u2085\u2086\u2087\u2088\u2089", HIGH = "\u2070\u00b9\u00b2\u00b3\u2074\u2075\u2076\u2077\u2078\u2079";
    private static String digits(String s, String mark, String to) { java.util.regex.Matcher m = java.util.regex.Pattern.compile(mark + "\\{?(\\d+)\\}?").matcher(s); StringBuilder o = new StringBuilder(); while (m.find()) { StringBuilder d = new StringBuilder(); for (char c : m.group(1).toCharArray()) d.append(to.charAt(c - '0')); m.appendReplacement(o, d.toString()); } return m.appendTail(o).toString(); }
    /** Takes out bold marks, and turns maths written in code into ordinary signs. A price such as $5 stays as it is. */
    static String plain(String s) {
        s = s.replace("**", "").trim(); if (!s.contains("\\") && !java.util.regex.Pattern.compile("\\$[^$\\n]*[=^_][^$\\n]*\\$").matcher(s).find()) return s;
        s = s.replaceAll("\\\\(?:text|mathrm|mathbf)\\{([^{}]*)\\}", "$1").replaceAll("\\\\d?frac\\{([^{}]*)\\}\\{([^{}]*)\\}", "$1/$2");
        String[] p = {"\\rightarrow", "\u2192", "\\to ", "\u2192 ", "\\times", "\u00d7", "\\cdot", "\u00b7", "\\div", "\u00f7", "\\pi", "\u03c0", "\\approx", "\u2248", "\\sqrt", "\u221a", "\\leq", "\u2264", "\\geq", "\u2265", "\\pm", "\u00b1", "^\\circ", "\u00b0", "\\circ", "\u00b0", "\\%", "%", "\\(", "", "\\)", "", "\\[", "", "\\]", ""}; for (int i = 0; i < p.length; i += 2) s = s.replace(p[i], p[i + 1]);
        return digits(digits(s, "_", LOW), "\\^", HIGH).replaceAll("\\$([^$\\n]+)\\$", "$1").trim();
    }
    /** Where the last finished sentence ends, looking from a point. A full stop only counts once something follows it. */
    static int sentence(String t, int from) { int e = from; for (int i = from; i + 1 < t.length(); i++) if (".!?\u0964".indexOf(t.charAt(i)) >= 0 && Character.isWhitespace(t.charAt(i + 1)) && i - from > 12) e = i + 1; return e; }
    /** Things that change, so an AI's memory is no use: better looked up. */
    static boolean today(String t) { return t.matches("(?is).*\\b(?:news|headlines|weather|forecast|temperature (?:in|outside|today)|live score|price of|stock price|exchange rate|gold rate|petrol price)\\b.*"); }
    static boolean fresh(String t) { return today(t) || t.matches("(?is).*\\b(?:today|tonight|yesterday|this (?:week|month|year)|right now|latest|current(?:ly)?|recent(?:ly)?|who won|score)\\b.*"); }
}
