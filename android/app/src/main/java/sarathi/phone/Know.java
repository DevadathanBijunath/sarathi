package sarathi.phone;

import java.io.*;
import java.net.*;
import java.util.*;
import org.json.*;

/** Weather, news, facts and memory, on the phone by itself: no computer, no key and no AI. Tested by tests/know.txt. */
final class Know {
    /** Where the phone keeps what you told it. */
    interface Store { String get(String k); void put(String k, String v); }
    private static final String AT = "(?:weather|forecast|temperature)";
    /** What's being asked: a kind, then a place, a topic or something to keep. Null for anything else. */
    static String[] parse(String raw) {
        String t = Rules.tidy(raw).replaceFirst("[?]+$", ""); String[] g;
        if ((g = Where.m(t, "(?:my (?:home )?(?:city|town) is|i live in|set my (?:home )?(?:city|town) to) (.+)")) != null) return new String[]{"city", g[1]};
        if ((g = Where.m(t, "(?:remember|don't forget) that (.+)|remember (my .+ (?:is|are) .+|i (?:parked|left|put|kept|like|love|hate|prefer|am) .+)")) != null) return new String[]{"keep", g[1] + g[2]};
        if (Where.m(t, "what do you (?:remember|know)(?: about me)?|what have i told you|show (?:me )?(?:your|my) memor(?:y|ies)") != null) return new String[]{"list", ""};
        if (Where.m(t, "forget everything(?: about me)?|clear your memory") != null) return new String[]{"forget", ""};
        if ((g = Where.m(t, "forget (?:that |about |what i said about )(.+)")) != null) return new String[]{"forget", g[1]};
        if (Where.m(t, "good morning|(?:give me |show me |what's |tell me )?(?:my |the )?(?:(?:morning |daily )(?:update|summary)|(?:morning |daily )?brief(?:ing)?)|brief me|(?:how's|what's) my day(?: look(?:ing)?)?(?: like)?") != null) return new String[]{"brief", ""};
        if ((g = Where.m(t, "(?:(?:what's|what is|how's|how is|show|check|tell me|give me)(?: me)? )?(?:the |today's |tomorrow's )?" + AT + "(?: like)?(?: (?:today|tomorrow|now|outside|right now))?(?: (?:in|at|for) (.+?))?(?: (?:today|tomorrow|now|right now|like))?")) != null) return new String[]{"weather", g[1]};
        if (Where.m(t, "(?:will|is) it (?:going to |gonna )?(?:rain|raining|be hot|be cold|hot|cold)(?: outside)?(?: (?:today|tomorrow|now|tonight))?|do i need an umbrella(?: (?:today|tomorrow))?") != null) return new String[]{"weather", ""};
        if (Where.m(t, "(?:(?:what's|what is|show|tell|give|read)(?: me)? )?(?:the |today's |latest |top |some )*(?:news|headlines)(?: today)?|what's happening(?: in the world)?(?: today)?") != null) return new String[]{"news", ""};
        return null;
    }
    /** A general question that can be looked up. Anything about you, or somebody you know, stays on the phone. */
    static boolean fact(String t) { return Rules.has(t, "^(?:who|what|where|when|which|how (?:tall|big|far|old|long|deep|high|many|much|fast|heavy))\\b") && !Rules.has(t, "\\b(?:i|i'm|my|me|mine|we|our|us|you|your|he|she|his|her|him|they|them|their)\\b") && !Rules.fresh(t) && Rules.parse(t) == null; }

    private static final Set<String> SKIP = new HashSet<>(Arrays.asList("the and for are was were did does what where when who which how that this there with from have has my your about you tell know".split(" ")));
    static Set<String> keys(String s) { Set<String> o = new LinkedHashSet<>(); for (String w : s.toLowerCase(Locale.ROOT).split("[^\\p{L}\\p{N}]+")) if (w.length() > 2 && !SKIP.contains(w)) o.add(w.length() > 4 && w.endsWith("ed") ? w.substring(0, w.length() - 2) : w.length() > 3 && w.endsWith("s") ? w.substring(0, w.length() - 1) : w); return o; }
    /** "Where did I park" finds "I parked on level 3". Only for questions about you. */
    static String recall(String t, List<String> all) {
        if (!Rules.has(t, "^(?:where|what|when|which|who|how|do)\\b.*\\b(?:i|my)\\b")) return null; Set<String> k = keys(t); if (k.isEmpty()) return null; String best = null; int most = 0;
        for (String m : all) { Set<String> h = keys(m); h.retainAll(k); if (h.size() >= Math.max(1, (k.size() + 1) / 2) && h.size() >= most) { most = h.size(); best = m; } } return best;
    }
    static boolean secret(String s) { return Rules.has(s, "\\b(?:password|passcode|passphrase|pin|otp|cvv|(?:secret|api|private|recovery) (?:key|phrase|code))\\b") || !Rules.hide(s).equals(s); }

    static String sky(int c) { return c == 0 ? "clear" : c <= 2 ? "partly cloudy" : c == 3 ? "cloudy" : c <= 48 ? "foggy" : c <= 57 ? "drizzle" : c == 61 || c == 80 ? "light rain" : c == 65 || c == 67 || c == 82 ? "heavy rain" : c <= 67 || c == 81 ? "rain" : c <= 77 || c == 85 || c == 86 ? "snow" : "thunderstorms"; }
    static String forecast(String place, JSONObject d) throws JSONException {
        JSONObject c = d.getJSONObject("current"), y = d.getJSONObject("daily"); String s = place + ": " + Math.round(c.getDouble("temperature_2m")) + "\u00b0 and " + sky(c.getInt("weather_code")) + " now."; String[] day = {" Today ", " Tomorrow "};
        for (int i = 0; i < 2; i++) s += day[i] + Math.round(y.getJSONArray("temperature_2m_min").getDouble(i)) + "\u2013" + Math.round(y.getJSONArray("temperature_2m_max").getDouble(i)) + "\u00b0, " + sky(y.getJSONArray("weather_code").getInt(i)) + ", " + y.getJSONArray("precipitation_probability_max").optInt(i) + "% chance of rain."; return s;
    }
    private static JSONObject get(String u, String... q) throws IOException, JSONException {
        StringBuilder s = new StringBuilder(u); for (int i = 0; i < q.length; i += 2) s.append(i == 0 ? "?" : "&").append(q[i]).append("=").append(URLEncoder.encode(q[i + 1], "UTF-8"));
        HttpURLConnection c = (HttpURLConnection) new URL(s.toString()).openConnection(); c.setConnectTimeout(6000); c.setReadTimeout(8000); c.setRequestProperty("User-Agent", "Sarathi");
        try (InputStream in = c.getInputStream()) { ByteArrayOutputStream o = new ByteArrayOutputStream(); byte[] b = new byte[8192]; for (int n; (n = in.read(b)) > 0 && o.size() < 3000000; ) o.write(b, 0, n); return new JSONObject(o.toString("UTF-8")); } finally { c.disconnect(); }
    }
    static String weather(String place, String country) throws IOException, JSONException {
        String[] p = place.split(" *, *"); JSONArray r = get("https://geocoding-api.open-meteo.com/v1/search", "name", p[0], "count", "10", "language", "en").optJSONArray("results"); JSONObject best = null; double top = -1;
        for (int i = 0; r != null && i < r.length(); i++) { JSONObject x = r.getJSONObject(i); double s = (x.optDouble("population", 0) + 1) * (x.optString("country_code").equals(country) ? 20 : 1) + (p.length > 1 && (x.optString("country") + x.optString("admin1")).toLowerCase(Locale.ROOT).contains(p[1].toLowerCase(Locale.ROOT)) ? 1e12 : 0); if (s > top) { top = s; best = x; } }
        if (best == null) return "I couldn't find a place called \u201c" + place + "\u201d.";
        return forecast(best.getString("name") + ", " + best.optString("country"), get("https://api.open-meteo.com/v1/forecast", "latitude", "" + best.getDouble("latitude"), "longitude", "" + best.getDouble("longitude"), "current", "temperature_2m,weather_code", "daily", "temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code", "timezone", "auto", "forecast_days", "2"));
    }
    static String stories(JSONObject d, int most) { JSONArray n = d.optJSONArray("news"); StringBuilder o = new StringBuilder(); for (int i = 0; n != null && i < Math.min(most, n.length()); i++) { String s = n.optJSONObject(i).optString("story").replaceAll("(?s)<!--.*?-->|<[^>]+>", "").replace("&nbsp;", " ").replace("&amp;", "&").replaceAll(" *\\([^)]*pictured\\)", "").replaceAll("\\s+", " ").trim(); if (!s.isEmpty()) o.append(o.length() > 0 ? "\n" : "").append("\u2022 ").append(s); } return o.toString(); }
    static String news(int most) throws IOException, JSONException { for (int back = 0; back < 2; back++) { String s = stories(get("https://en.wikipedia.org/api/rest_v1/feed/featured/" + new java.text.SimpleDateFormat("yyyy/MM/dd", Locale.US).format(new Date(System.currentTimeMillis() - back * 86400000L))), most); if (!s.isEmpty()) return s; } return ""; }
    /** The question without its small words: "who was Marie Curie" looks for "Marie Curie". */
    static String topic(String q) { StringBuilder o = new StringBuilder(); for (String w : q.replaceAll("[?!.,]+", " ").trim().split("\\s+")) if (!w.toLowerCase(Locale.ROOT).matches("is|a|an|of|in|on|to|the|and|for|are|was|were|did|does|do|what|where|when|who|which|how|what's|who's|where's")) o.append(o.length() > 0 ? " " : "").append(w); return o.length() == 0 ? q : o.toString(); }
    /** The first lines of the page that fits, or null when none clearly does. */
    static String lookup(String q) throws IOException, JSONException {
        JSONObject d = get("https://en.wikipedia.org/w/api.php", "action", "query", "generator", "search", "gsrsearch", topic(q), "gsrlimit", "3", "prop", "extracts", "exintro", "1", "explaintext", "1", "exsentences", "3", "exlimit", "3", "format", "json").optJSONObject("query"); return d == null ? null : page(q, d.getJSONObject("pages"));
    }
    static String page(String q, JSONObject pages) throws JSONException {
        Set<String> k = keys(q); JSONObject best = null; double top = 0;
        for (Iterator<String> i = pages.keys(); i.hasNext(); ) { JSONObject x = pages.getJSONObject(i.next()); Set<String> t = keys(x.optString("title")), h = new HashSet<>(t); h.retainAll(k); double s = t.isEmpty() ? 0 : (double) h.size() / t.size() + 0.1 / Math.max(1, x.optInt("index", 9)); if (s > top && x.optString("extract").length() > 20) { top = s; best = x; } }
        if (top < 0.6) return null; Set<String> left = new HashSet<>(k), has = keys(best.getString("title") + " " + best.getString("extract")); left.removeAll(has); left.removeIf(w -> w.matches("tall|big|far|old|long|deep|high|many|much|fast|heavy|mean")); if (!left.isEmpty()) return null;   // the page has to be about the whole question
        return best.getString("extract").replaceAll("\\s+", " ").trim() + "\nFrom Wikipedia: " + best.getString("title");
    }

    /** The answer, or null when it's about something else. Only the place, or the question, ever leaves the phone. */
    static String answer(String t, Store s, String country) {
        try {
            JSONArray kept = new JSONArray(s.get("kept").isEmpty() ? "[]" : s.get("kept")); List<String> all = new ArrayList<>(); for (int i = 0; i < kept.length(); i++) all.add(kept.getString(i));
            String[] a = parse(t); String city = s.get("city"); if (a == null) { String m = recall(t, all); return m == null ? null : "You told me: \u201c" + m + "\u201d."; }
            switch (a[0]) {
                case "city": s.put("city", a[1]); return "OK, your city is " + a[1] + ".";
                case "keep": if (secret(a[1])) return "I don't keep passwords, codes or card numbers. A password app is safer."; all.removeIf(x -> x.equalsIgnoreCase(a[1])); all.add(a[1]); while (all.size() > 200) all.remove(0); s.put("kept", new JSONArray(all).toString()); return "I'll remember: " + a[1] + ".";
                case "list": return all.isEmpty() ? "Nothing yet. Tell me something, like: remember that I parked on level 3" : "\u2022 " + String.join("\n\u2022 ", all.subList(Math.max(0, all.size() - 20), all.size()));
                case "forget": { if (a[1].isEmpty()) { s.put("kept", ""); return "Forgotten. I remember nothing you told me."; } Set<String> k = keys(a[1]); int n = all.size(); all.removeIf(x -> !k.isEmpty() && keys(x).containsAll(k)); s.put("kept", new JSONArray(all).toString()); return n == all.size() ? "I don't remember anything about " + a[1] + "." : "Forgotten."; }
                case "weather": { String p = a[1].isEmpty() ? city : a[1]; return p.isEmpty() ? "Which city? Tell me once, like: my city is Kochi" : weather(p, country); }
                case "news": { String n = news(5); return n.isEmpty() ? "I couldn't get the news just now." : n + "\nFrom Wikipedia's front page"; }
                default: { String w = city.isEmpty() ? "For the weather, tell me your city, like: my city is Kochi" : weather(city, country), n = news(3); return "Here's your day.\n" + w + (n.isEmpty() ? "" : "\nIn the news:\n" + n); }
            }
        } catch (IOException e) { return "I can't reach the internet for that just now."; } catch (JSONException e) { return "The answer that came back didn't make sense, so I left it."; }
    }
}
