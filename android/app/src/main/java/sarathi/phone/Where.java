package sarathi.phone;

import java.util.*;
import java.util.regex.*;

/** Works out which device you mean. The same rules as Where in app/Link.swift. */
class Where {
    static class Job { String kind, a, b, text = ""; Job(String k, String a, String b, String t) { kind = k; this.a = a; this.b = b; text = t; } }
    private static List<String> names(Member d) {
        List<String> l = new ArrayList<>(); String n = d.name.toLowerCase(Locale.ROOT); l.add(Pattern.quote(n)); for (String w : n.split("[^\\p{L}\\p{N}]+")) if (w.length() > 2 && !w.matches("the|my|galaxy|samsung|air|pro|latitude")) l.add(Pattern.quote(w));
        l.addAll(d.kind.equals("mac") ? Arrays.asList("mac ?book(?: air| pro)?", "mac", "imac") : d.kind.equals("windows") ? Arrays.asList("windows(?: pc| laptop| computer)?", "pc", "laptop") : Arrays.asList("phone", "mobile(?: phone)?", "android(?: phone)?", "cell ?phone")); return l;
    }
    static String last = ""; private static long at;
    private static String text(Job j) { return j != null && j.kind.matches("say|here|all") ? j.text : null; }
    /** The same as parse, but it also knows what "do that on my Mac" and "on the Dell too" mean: the last thing you asked for. */
    static Job said(String raw, List<Member> devices, String me) {
        Job j = parse(raw, devices, me); if (j == null) { Job k = parse(Rules.tidy(raw) + " instead", devices, me); if ("instead".equals(text(k))) j = k; } long now = System.currentTimeMillis();
        if (text(j) == null || !text(j).matches("(?i)^(?:(?:do|open|play|search|show|run) )?(?:that|it|this|(?:the )?same(?: thing)?|too|also|as well|instead)(?: too| also| again| as well| instead)?$")) { last = raw; at = now; return j; } if (last.isEmpty() || now - at > 600_000) return parse(raw, devices, me);
        at = now; String s = text(parse(last, devices, me)); return new Job(j.kind, j.a, j.b, s == null ? Rules.tidy(last) : s);
    }
    static Job parse(String raw, List<Member> devices, String me) {
        String t = Rules.tidy(raw).replaceAll("(?i)\\bmy(?=(?:mac(?:book)?|pc|laptop|phone|dell|mobile)\\b)", "my "); if (devices.size() < 2) return null; LinkedHashMap<String, String> w0 = new LinkedHashMap<>(); for (Member d : devices) for (String n : names(d)) w0.putIfAbsent(n, d.id);
        List<Map.Entry<String, String>> words = new ArrayList<>(w0.entrySet()); words.sort((x, y) -> y.getKey().length() - x.getKey().length()); StringBuilder s = new StringBuilder(); for (Map.Entry<String, String> e : words) s.append(s.length() > 0 ? "|" : "").append(e.getKey());
        String any = "(?:the |my |your |this )?(" + s + ")(?:'s)?", every = "(?:all|every|each)(?: of)?(?: my| the)? ?(?:devices?|computers?|screens?|things)?|everything|everywhere";
        java.util.function.Function<String, String> id = x -> { for (Map.Entry<String, String> e : words) if (x.matches("(?i)" + "(?:" + e.getKey() + ")")) return e.getValue(); return null; };
        String[] g;
        if (m(t, "(?:show |list |what are |which )?(?:me )?(?:all )?(?:my |the )?(?:linked |connected |sarathi )?devices(?: (?:are )?(?:connected|online|linked|on|in my account|do i have))?") != null) return new Job("list", null, null, "");
        if ((g = m(t, "(?:send|copy|transfer|share|give|beam|put)(?: me)? (.+?) from " + any + " (?:to|on(?:to)?|over to) " + any)) != null) { String a = id.apply(g[2]), b = id.apply(g[3]); return a.equals(b) ? null : new Job("send", a.equals(me) ? null : a, b, clean(g[1])); }
        if ((g = m(t, "(?:send|copy|transfer|share|beam)(?: me)? (.+?) (?:to|onto|over to) " + any)) != null && !g[1].toLowerCase(Locale.ROOT).matches("(?:a |an )?(?:text|message|msg|email|sms|whatsapp).*")) { String b = id.apply(g[2]); return b.equals(me) ? null : new Job("send", null, b, clean(g[1])); }
        if ((g = m(t, "(?:send|get|fetch|bring|copy|give)(?: me)? (.+?) (?:from|off) " + any + "(?: (?:to )?(?:here|me|this (?:mac|pc|phone|computer)))?")) != null && !id.apply(g[2]).equals(me)) return new Job("send", id.apply(g[2]), me, clean(g[1]));
        if ((g = m(t, "(?:take |get |grab |show |send )?(?:me )?(?:an? |the )?(?:screen ?shot|picture|photo)(?: of)?(?: the)?(?: screen)? (?:of|on|from) " + any + "(?:(?: screen)?(?: and (?:show|send|give)(?: it)?(?: to)?(?: me)?(?: it)?(?: here)?)?)")) != null || (g = m(t, "(?:show|see|what's on)(?: me)?(?: what's on)? " + any + " screen")) != null) return id.apply(g[1]).equals(me) ? null : new Job("shot", id.apply(g[1]), null, "");
        if ((g = m(t, "(?:find|ring|locate|where(?:'s| is)|make) " + any + "(?: (?:ring|beep|make a (?:sound|noise)|phone|laptop))*")) != null) return new Job("ring", id.apply(g[1]), null, "");
        if (m(t, "lock (?:" + every + ")") != null) return new Job("all", null, null, "lock");
        if ((g = m(t, "(lock|mute|unmute|restart|shut ?down|sleep) " + any)) != null) return to(id.apply(g[2]), g[1].equalsIgnoreCase("lock") ? "lock my screen" : g[1], me);
        if ((g = m(t, "(?:what's|whats|what is|how's|how is|check|show me)(?: the| my)?(?: battery)(?: level| percentage| charge)? (?:on|of|in|for|left on) " + any)) != null || (g = m(t, "(?:what's|whats|what is|how's|check) " + any + " battery(?: level| percentage)?")) != null || (g = m(t, "how much battery (?:does|is left on|is on) " + any + "(?: have(?: left)?)?")) != null) return to(id.apply(g[1]), "battery", me);
        if ((g = m(t, "(?:on|in) (?:" + every + "),? (.+)")) != null || (g = m(t, "(.+) on (?:" + every + ")")) != null) return new Job("all", null, null, g[1]);
        if ((g = m(t, "((?:open |launch |start )?(?:ms |microsoft )?paint)(?: app)?,? (?:in|on) " + any + ",?((?: and| then)+ .+)")) != null) return to(id.apply(g[2]), g[1] + g[3], me);   // "open Paint in Windows and draw a house"
        String doing = "(?:draw|sketch|doodle|do|open|launch|start|close|quit|play|pause|resume|search|google|look up|type|write|turn|set|go to|make|create|run|read|skip|switch|increase|decrease|scroll|show|find)\\b", inside = "(?:on|from|using|in (?=(?:the|my|your|this) ))";   // "open Chrome in my MacBook and search for cats"
        if ((g = m(t, "(" + doing + " .+?),? " + inside + " ?" + any + ",? ((?:and|then) .+)")) != null && m(g[3], ".+ " + inside + " ?" + any) == null) return to(id.apply(g[2]), g[1] + " " + g[3], me);
        if ((g = m(t, "(" + doing + " .+?),? " + inside + " ?" + any)) != null) return to(id.apply(g[2]), g[1], me);
        if ((g = m(t, "(?:on|in) " + any + "[,:]? (.+)")) != null || (g = m(t, "(?:tell|ask|get|make|have) " + any + " to (.+)")) != null) return to(id.apply(g[1]), g[2], me);
        if ((g = m(t, "(.+?),? (?:on|from) " + any)) != null && g[1].split(" ").length < 40) return to(id.apply(g[2]), g[1], me);
        // Only the Windows app can draw, in Paint.
        for (Member d : devices) if (d.kind.equals("windows") && m(t, "(?:open |launch |start )(?:ms |microsoft )?paint\\b.*|(?:draw|sketch|doodle) (?!(?:up|out|on|from|attention|it|that|this|conclusions?|a conclusion|the (?:curtains|line))\\b).+") != null) return to(d.id, t, me); return null;
    }
    private static Job to(String i, String s, String me) { return i.equals(me) ? new Job("here", i, null, s) : new Job("say", i, null, s); }
    static String[] m(String t, String p) { Matcher m = Pattern.compile(p, Pattern.CASE_INSENSITIVE).matcher(t); if (!m.matches()) return null; String[] g = new String[m.groupCount() + 1]; for (int n = 0; n < g.length; n++) g[n] = m.group(n) == null ? "" : m.group(n); return g; }
    private static String clean(String s) { s = s.trim(); return s.matches("(?i)(?:the |my )?clipboard") ? s : s.replaceFirst("(?i)^(?:the |my |a )?(?:files? (?:called |named )?)?", ""); }
}
