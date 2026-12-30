package sarathi.phone;

import android.content.*;
import android.security.keystore.*;
import android.util.Base64;
import org.json.*;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.util.*;
import java.util.function.Consumer;
import javax.crypto.*;
import javax.crypto.spec.GCMParameterSpec;

/** The online brain: a much bigger AI than one that fits on a phone, through your own free keys. It's off until you turn it on.
 *  When one service is busy or used up, the next one answers, and with none left the AI on this phone does. The Mac and Windows apps have the same thing. */
final class Cloud {
    static final class Shop { final String id, name, url, page, model; Shop(String i, String n, String u, String p, String m) { id = i; name = n; url = u; page = p; model = m; } }
    static final Shop[] SHOPS = {
        new Shop("openrouter", "OpenRouter", "https://openrouter.ai/api/v1", "https://openrouter.ai/settings/keys", "openrouter/free"),
        new Shop("groq", "Groq", "https://api.groq.com/openai/v1", "https://console.groq.com/keys", "openai/gpt-oss-120b"),
        new Shop("gemini", "Google Gemini", "https://generativelanguage.googleapis.com/v1beta/openai", "https://aistudio.google.com/apikey", "gemini-flash-latest")};
    private static Cloud one; private final SharedPreferences p; private final Map<String, Long> rest = new HashMap<>(); private List<String> list; private long listed; volatile String used = "", trouble = "";
    private final Shop pretend;   // a stand-in on the testing computer. Only in test builds, which are never released.
    private Cloud(Context c) { pretend = (c.getApplicationInfo().flags & android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0 ? new Shop("test", "Test", "http://10.0.2.2:18431/phone", "", "x") : null; p = c.getApplicationContext().getSharedPreferences("cloud", 0); }
    static synchronized Cloud of(Context c) { if (one == null) one = new Cloud(c); return one; }

    boolean on() { return p.getBoolean("on", false); } void on(boolean b) { p.edit().putBoolean("on", b).apply(); }
    /** Some free AIs keep what they're sent, to learn from. They're left out unless you say they're fine. */
    boolean keepers() { return p.getBoolean("keepers", false); } void keepers(boolean b) { p.edit().putBoolean("keepers", b).apply(); synchronized (rest) { rest.clear(); } trouble = ""; }
    boolean has(String id) { return p.contains("key-" + id); }
    /** The key is locked with one that never leaves this phone's own safe. */
    private static SecretKey lock() throws GeneralSecurityException, IOException { KeyStore k = KeyStore.getInstance("AndroidKeyStore"); k.load(null); if (k.containsAlias("cloud")) return (SecretKey) k.getKey("cloud", null); KeyGenerator g = KeyGenerator.getInstance("AES", "AndroidKeyStore"); g.init(new KeyGenParameterSpec.Builder("cloud", KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT).setBlockModes("GCM").setEncryptionPaddings("NoPadding").build()); return g.generateKey(); }
    boolean save(String id, String key) {
        synchronized (rest) { rest.clear(); } if (key.isEmpty()) { p.edit().remove("key-" + id).apply(); return true; }
        try { Cipher c = Cipher.getInstance("AES/GCM/NoPadding"); c.init(Cipher.ENCRYPT_MODE, lock()); byte[] b = c.doFinal(key.getBytes(StandardCharsets.UTF_8)); p.edit().putString("key-" + id, Base64.encodeToString(c.getIV(), 2) + ":" + Base64.encodeToString(b, 2)).apply(); return true; } catch (GeneralSecurityException | IOException e) { return false; }
    }
    private String key(String id) { try { String[] s = p.getString("key-" + id, "").split(":"); Cipher c = Cipher.getInstance("AES/GCM/NoPadding"); c.init(Cipher.DECRYPT_MODE, lock(), new GCMParameterSpec(128, Base64.decode(s[0], 2))); return new String(c.doFinal(Base64.decode(s[1], 2)), StandardCharsets.UTF_8); } catch (GeneralSecurityException | IOException | RuntimeException e) { return null; } }

    /** Groq gives each of its AIs its own free limit, so when the best one is used up the next has a go. */
    private static Shop groq(String model) { return new Shop("groq", "Groq", SHOPS[1].url, SHOPS[1].page, model); }
    private List<Shop> open() { List<Shop> o = new ArrayList<>(); if (pretend != null) { o.add(pretend); return o; } if (on()) for (Shop s : new Shop[]{SHOPS[1], groq("qwen/qwen3.8-27b"), groq("openai/gpt-oss-20b"), SHOPS[0], SHOPS[2]}) synchronized (rest) { Long t = rest.get(s.id + s.model); if (has(s.id) && (t == null || t < System.currentTimeMillis())) o.add(s); } return o; }
    boolean ready() { return !open().isEmpty(); }
    private static double number(String s) { try { return Double.parseDouble(s); } catch (RuntimeException e) { return -1; } }
    /** Leaves a service alone for a while after it says no, for as long as it asks when it says how long. */
    private void tired(Shop s, int code, HttpURLConnection h) {
        long now = System.currentTimeMillis(), until = now + 60_000; double a = h == null ? -1 : number(h.getHeaderField("X-RateLimit-Reset")), b = h == null ? -1 : number(h.getHeaderField("Retry-After")); if (a > 1e9) until = (long) (a > 1e11 ? a : a * 1000); else if (b >= 0) until = now + (long) (b * 1000); if (code == 401 || code == 403) until = now + 3600_000; until = Math.min(Math.max(until, now + 5000), now + 86400_000L);
        synchronized (rest) { rest.put(s.id + s.model, until); } String t = java.text.DateFormat.getTimeInstance(java.text.DateFormat.SHORT).format(new Date(until));
        trouble = code == 429 ? s.name + "'s free limit is used up until " + t + "." : code == 401 || code == 403 ? s.name + " didn't accept the key. Remove it and paste it again." : code == 404 ? s.name + " has no free AI that promises not to keep what you send right now." : s.name + " isn't answering. I'll try it again at " + t + ".";
    }
    private static final String[] GOOD = {"glm", "intellect", "flint", "deepseek", "qwen", "gpt-oss-120b", "kimi", "nemotron-3.5-super", "llama", "gemma-4-31b", "gemma"};
    /** The best free AIs change every few weeks, so it reads the public list once a day and picks from what's there. */
    private List<String> models(Shop s) {
        if (!s.id.equals("openrouter")) return Collections.singletonList(s.model); if (list != null && System.currentTimeMillis() - listed < 86400_000L) return list; HttpURLConnection h = null;
        try { h = (HttpURLConnection) new URL(s.url + "/models").openConnection(); h.setConnectTimeout(4000); h.setReadTimeout(5000); h.setInstanceFollowRedirects(false); ByteArrayOutputStream o = new ByteArrayOutputStream(); try (InputStream i = h.getInputStream()) { byte[] b = new byte[1 << 16]; int n; while ((n = i.read(b)) > 0) o.write(b, 0, n); }
            JSONArray all = new JSONObject(o.toString("UTF-8")).getJSONArray("data"); List<String> out = new ArrayList<>();
            for (String g : GOOD) for (int i = 0; i < all.length() && out.size() < 2; i++) { JSONObject m = all.getJSONObject(i), c = m.optJSONObject("pricing"), a = m.optJSONObject("architecture"); String id = m.optString("id"); if (id.endsWith(":free") && !id.startsWith("~") && id.contains(g) && !out.contains(id) && c != null && number(c.optString("prompt")) == 0 && number(c.optString("completion")) == 0 && a != null && "[\"text\"]".equals(String.valueOf(a.optJSONArray("output_modalities")))) out.add(id); }
            out.add("openrouter/free"); list = out; listed = System.currentTimeMillis(); return out;
        } catch (IOException | JSONException e) { return Collections.singletonList(s.model); } finally { if (h != null) h.disconnect(); }
    }
    /** Asks each service in turn until one answers, or gives back null. Card numbers, long codes and email addresses are taken out first. */
    String ask(JSONArray talk, int most, Consumer<HttpURLConnection> now, java.util.function.BooleanSupplier over, Consumer<String> part) {
        List<Shop> line = open(); for (int at = 0, waits = 0; at < line.size(); at++) { Shop s = line.get(at);
            String k = s == pretend ? "test" : key(s.id); if (k == null) { trouble = "This phone couldn't unlock the " + s.name + " key. Remove it and paste it again."; continue; } HttpURLConnection h = null; long start = System.currentTimeMillis();
            try {
                JSONArray said = new JSONArray(); for (int i = 0; i < talk.length(); i++) { JSONObject m = talk.getJSONObject(i); said.put(new JSONObject().put("role", m.getString("role")).put("content", m.getString("role").equals("system") ? m.getString("content") : Rules.hide(m.getString("content")))); }
                List<String> m = models(s); JSONObject b = new JSONObject().put("model", m.get(0)).put("messages", said).put("temperature", 0.3).put("max_tokens", most + 1500).put("stream", true);   // room for it to think first
                if (s.id.equals("openrouter")) { if (m.size() > 1) b.put("models", new JSONArray(m)); b.put("reasoning", new JSONObject().put("effort", "low")).put("provider", new JSONObject().put("data_collection", keepers() ? "allow" : "deny")); } else { b.put("reasoning_effort", "low"); if (s.model.startsWith("qwen/")) b.put("reasoning_format", "hidden"); }   // Qwen puts its thinking in the answer unless told not to
                h = (HttpURLConnection) new URL(s.url + "/chat/completions").openConnection(); now.accept(h); h.setConnectTimeout(6000); h.setReadTimeout(10000); h.setInstanceFollowRedirects(false); h.setDoOutput(true); h.setRequestProperty("Content-Type", "application/json"); h.setRequestProperty("Authorization", "Bearer " + k); try (OutputStream o = h.getOutputStream()) { o.write(b.toString().getBytes(StandardCharsets.UTF_8)); }
                int code = h.getResponseCode(); double soon = number(h.getHeaderField("Retry-After"));
                if (code == 429 && soon >= 0 && soon <= (line.size() - at > 1 ? 4 : 15) && waits < 3) { waits++; at--; for (int i = 0; i < soon * 10 + 5; i++) { if (over.getAsBoolean()) return ""; Thread.sleep(100); } continue; }   // "try again in three seconds" is worth waiting for
                if (code != 200) { tired(s, code, h); continue; } StringBuilder o = new StringBuilder();
                try (BufferedReader r = new BufferedReader(new InputStreamReader(h.getInputStream(), StandardCharsets.UTF_8))) { String l; while ((l = r.readLine()) != null && !over.getAsBoolean()) { if (System.currentTimeMillis() - start > 40_000) break; if (o.length() == 0 && System.currentTimeMillis() - start > 10_000) throw new IOException("too slow"); if (!l.startsWith("data: {")) continue; JSONObject d = new JSONObject(l.substring(6)); if (d.has("error")) throw new IOException("cut off"); if (o.length() == 0 && d.has("model")) { String n = d.getString("model"); used = n.substring(n.lastIndexOf('/') + 1).replace(":free", "") + ", " + s.name; } JSONArray c = d.optJSONArray("choices"); JSONObject e = c == null || c.length() == 0 ? null : c.getJSONObject(0).optJSONObject("delta"); if (e == null || e.isNull("content")) continue; o.append(e.optString("content")); part.accept(o.toString()); } }
                if (over.getAsBoolean() || o.toString().trim().length() > 0) { trouble = ""; return o.toString(); } tired(s, 0, null);
            } catch (UnknownHostException e) { trouble = "There's no internet, so I'm using the AI on this phone."; } catch (InterruptedException e) { return ""; } catch (IOException | JSONException | RuntimeException e) { if (over.getAsBoolean()) return ""; tired(s, 0, null); } finally { if (h != null) h.disconnect(); }
        } return null;
    }
}
