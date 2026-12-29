package sarathi.phone;

import android.app.ActivityManager;
import android.content.Context;
import android.net.ConnectivityManager;
import android.os.*;
import org.json.*;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.*;
import java.util.function.Consumer;

/** The AI that runs on this phone: the same free, open one the Mac and Windows apps use. It's a download, it starts when you call
 *  Sarathi, and it closes itself a few minutes after your last question. Nothing you ask it leaves the phone. */
final class Big {
    static final String URL = "https://huggingface.co/unsloth/gemma-4-E2B-it-qat-GGUF/resolve/main/gemma-4-E2B-it-qat-UD-Q4_K_XL.gguf", SHA = "e531007218dfab990486a5de7676a6932d6ea8dea233d1f698d7c21cf8a16889"; static final long SIZE = 2620370976L;
    static Big one; private final Context c; private final Handler main = new Handler(Looper.getMainLooper());
    volatile String note = ""; volatile boolean busy, stop; private java.lang.Process run; private int port; private String key; private volatile boolean up; private int asking; private long used;
    Big(Context c) { this.c = c.getApplicationContext(); }
    static synchronized Big of(Context c) { if (one == null) one = new Big(c); return one; }

    private static void tell() { Body b = Body.it; if (b != null) b.changed(); }
    private File file() { return new File(c.getFilesDir(), "brain.gguf"); } private File part() { return new File(c.getFilesDir(), "brain.part"); }
    private File server() { return new File(c.getApplicationInfo().nativeLibraryDir, "libllama-server.so"); }
    boolean ready() { return file().length() == SIZE && server().exists(); }
    private ActivityManager.MemoryInfo memory() { ActivityManager.MemoryInfo m = new ActivityManager.MemoryInfo(); c.getSystemService(ActivityManager.class).getMemoryInfo(m); return m; }
    /** Phones sold as 6 GB or more. */
    boolean fits() { return memory().totalMem > 5_200_000_000L && server().exists(); }
    boolean on() { return c.getSharedPreferences("sarathi", 0).getBoolean("big", true); }
    void on(boolean b) { c.getSharedPreferences("sarathi", 0).edit().putBoolean("big", b).apply(); if (!b) close(); }
    long done() { return part().length(); }
    void remove() { close(); file().delete(); part().delete(); File[] l = saved().listFiles(); if (l != null) for (File x : l) x.delete(); note = ""; tell(); }

    /** Carries on from where it stopped, and keeps only the exact file this version was tested with. Uses Wi-Fi unless you've said mobile data is fine. */
    void get(boolean anyNetwork) {
        if (busy || ready()) return; if (!anyNetwork && c.getSystemService(ConnectivityManager.class).isActiveNetworkMetered()) { note = "You're not on Wi-Fi. Join Wi-Fi first: this is 2.6 GB."; tell(); return; }
        if (c.getFilesDir().getUsableSpace() < SIZE - part().length() + 1_000_000_000L) { note = "There isn't enough free storage. It needs about 3.6 GB."; tell(); return; }
        busy = true; stop = false; note = "Starting the download\u2026"; tell(); PowerManager.WakeLock lock = c.getSystemService(PowerManager.class).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sarathi:get"); lock.acquire(3 * 3600_000L);
        new Thread(() -> { String end = ""; try { for (int tries = 0; part().length() < SIZE && !stop; tries++) try { long before = part().length(); fetch(anyNetwork); if (part().length() > before) tries = 0; } catch (IOException e) { if (tries > 5) throw e; Thread.sleep(3000); }
                if (stop) end = "Stopped. Press Get again to carry on from there."; else { say("Checking the download\u2026"); if (!hash().equals(SHA)) { part().delete(); end = "The download was damaged, so I threw it away. Try again."; } else if (!part().renameTo(file())) end = "I couldn't save it."; }
            } catch (IOException | InterruptedException e) { end = "The download stopped. Press Get again to carry on from there."; }
            busy = false; say(end); if (lock.isHeld()) lock.release(); }).start();
    }
    private void say(String s) { if (!s.equals(note)) { note = s; tell(); } }
    private void fetch(boolean any) throws IOException {
        long have = part().length(); HttpURLConnection h = (HttpURLConnection) new URL(URL).openConnection(); h.setConnectTimeout(20000); h.setReadTimeout(30000); if (have > 0) h.setRequestProperty("Range", "bytes=" + have + "-");
        try { int code = h.getResponseCode(); if (code != 200 && code != 206) throw new IOException("" + code); if (code == 200) have = 0;
            try (InputStream i = h.getInputStream(); FileOutputStream o = new FileOutputStream(part(), have > 0)) { byte[] b = new byte[1 << 17]; int n; long at = have, look = 0; while (!stop && (n = i.read(b)) > 0) { o.write(b, 0, n); at += n; if (at > SIZE) { o.close(); part().delete(); throw new IOException("too big"); } say("Getting it, " + at * 100 / SIZE + "%"); if (at - look > 20_000_000) { look = at; if (!any && c.getSystemService(ConnectivityManager.class).isActiveNetworkMetered()) { stop = true; } } } }
        } finally { h.disconnect(); }
    }
    private String hash() throws IOException { try { MessageDigest d = MessageDigest.getInstance("SHA-256"); try (InputStream i = new FileInputStream(part())) { byte[] b = new byte[1 << 20]; int n; while ((n = i.read(b)) > 0) d.update(b, 0, n); } StringBuilder s = new StringBuilder(); for (byte x : d.digest()) s.append(String.format("%02x", x)); return s.toString(); } catch (java.security.NoSuchAlgorithmException e) { throw new IOException(e); } }

    /** The fast half of the phone's processor. Using the slow half as well makes it slower. */
    private static int[] cores() { int n = Runtime.getRuntime().availableProcessors(), mask = 0, many = 0; long low = Long.MAX_VALUE; long[] f = new long[n]; for (int i = 0; i < n; i++) { try (BufferedReader r = new BufferedReader(new FileReader("/sys/devices/system/cpu/cpu" + i + "/cpufreq/cpuinfo_max_freq"))) { f[i] = Long.parseLong(r.readLine().trim()); } catch (IOException | RuntimeException e) { return new int[]{Math.max(2, n / 2), 0}; } low = Math.min(low, f[i]); } for (int i = 0; i < n; i++) if (f[i] > low) { mask |= 1 << i; many++; } return many < 2 || many > 6 ? new int[]{Math.max(2, n / 2), 0} : new int[]{many, mask}; }
    private synchronized boolean alive() { return run != null && run.isAlive(); }
    /** Starts it when you call me, so it's ready by the time you've finished asking. */
    void warm() { if (!Cloud.of(c).ready()) begin(); }
    private synchronized void begin() {
        if (!on() || !ready()) return; later(); if (alive()) return; ActivityManager.MemoryInfo m = memory(); if (m.lowMemory || m.availMem < 1_800_000_000L) return;
        try (ServerSocket s = new ServerSocket(0, 1, InetAddress.getByName("127.0.0.1"))) { port = s.getLocalPort(); } catch (IOException e) { return; }
        up = false; saved().mkdirs(); key = UUID.randomUUID().toString(); String lib = c.getApplicationInfo().nativeLibraryDir; int[] k = cores(); List<String> a = new ArrayList<>(Arrays.asList(server().getPath(), "-m", file().getPath(), "--host", "127.0.0.1", "--port", "" + port, "-c", "2048", "-np", "1", "-t", "" + k[0], "--jinja", "--cache-ram", "0", "--no-webui", "--slot-save-path", saved().getPath() + "/")); if (k[1] != 0) a.addAll(Arrays.asList("-C", "0x" + Integer.toHexString(k[1]), "--cpu-strict", "1"));
        ProcessBuilder b = new ProcessBuilder(a).directory(new File(lib)).redirectErrorStream(true).redirectOutput(new File("/dev/null")); b.environment().put("LD_LIBRARY_PATH", lib); b.environment().put("LLAMA_API_KEY", key); b.environment().put("TMPDIR", c.getCacheDir().getPath());
        try { run = b.start(); } catch (IOException e) { run = null; return; } java.lang.Process p = run; int at = port; String k0 = key;
        new Thread(() -> { for (int i = 0; i < 300 && p.isAlive(); i++) { try { HttpURLConnection h = (HttpURLConnection) new URL("http://127.0.0.1:" + at + "/health").openConnection(); h.setConnectTimeout(1000); h.setReadTimeout(1000); int code = h.getResponseCode(); h.disconnect(); if (code == 200) { learn(at, k0); synchronized (Big.this) { if (run == p) up = true; } return; } } catch (IOException e) { } SystemClock.sleep(200); } if (!up) p.destroy(); }).start();
    }
    private void later() { used = SystemClock.elapsedRealtime(); main.removeCallbacks(rest); main.postDelayed(rest, 240_000); }
    private final Runnable rest = () -> { synchronized (Big.this) { if (asking == 0) close(); else later(); } };
    synchronized void close() { up = false; if (run != null) run.destroy(); run = null; }
    /** True when something can answer: a bigger AI online, if you've set that up, or the one on this phone. */
    boolean can(int seconds) { return Cloud.of(c).ready() || soon(seconds); }
    /** True when it can answer now, or within this many seconds. */
    boolean soon(int seconds) { if (!on() || !ready()) return false; begin(); long end = SystemClock.elapsedRealtime() + seconds * 1000L; while (!(up && alive()) && SystemClock.elapsedRealtime() < end) { if (!alive()) return false; SystemClock.sleep(100); } return up && alive(); }

    private String devices() { StringBuilder s = new StringBuilder(); for (Member d : Link.one.others()) if (!d.kind.equals("android")) s.append(s.length() > 0 ? ", " : "").append(d.name.replaceAll("[^\\p{L}\\p{N} '-]", "")); return s.toString(); }
    private JSONArray start() throws JSONException { JSONArray m = new JSONArray().put(say("system", Rules.job(devices()))); for (String[] s : Rules.SHOWN) m.put(say("user", s[0])).put(say("assistant", s[1])); return m; }
    private static JSONObject say(String who, String s) throws JSONException { return new JSONObject().put("role", who).put("content", s); }
    private static JSONObject body(JSONArray m, int most) throws JSONException { return new JSONObject().put("messages", m).put("temperature", 0).put("max_tokens", most).put("chat_template_kwargs", new JSONObject().put("enable_thinking", false)); }
    private boolean post(int at, String k, String path, JSONObject o, int seconds) { HttpURLConnection h = null; try { h = (HttpURLConnection) new URL("http://127.0.0.1:" + at + path).openConnection(); h.setConnectTimeout(3000); h.setReadTimeout(seconds * 1000); h.setDoOutput(true); h.setRequestProperty("Content-Type", "application/json"); h.setRequestProperty("Authorization", "Bearer " + k); try (OutputStream w = h.getOutputStream()) { w.write(o.toString().getBytes(StandardCharsets.UTF_8)); } int code = h.getResponseCode(); try (InputStream i = code == 200 ? h.getInputStream() : h.getErrorStream()) { byte[] b = new byte[4096]; while (i != null && i.read(b) > 0) { } } return code == 200; } catch (IOException e) { return false; } finally { if (h != null) h.disconnect(); } }
    /** Its instructions take a while to read, so it reads them once, keeps the result in a file, and picks that up each time it starts. */
    private void learn(int at, String k) {
        try { File d = saved(); d.mkdirs(); String all = SHA + c.getPackageManager().getPackageInfo(c.getPackageName(), 0).getLongVersionCode() + start(), n = Integer.toHexString(all.hashCode()) + "-" + all.length() + ".kv"; File f = new File(d, n); if (f.exists()) { if (post(at, k, "/slots/0?action=restore", new JSONObject().put("filename", n), 20)) return; f.delete(); }
            if (post(at, k, "/v1/chat/completions", body(start().put(say("user", "hi")), 1), 90)) { File[] old = d.listFiles(); if (old != null) for (File x : old) x.delete(); post(at, k, "/slots/0?action=save", new JSONObject().put("filename", n), 20); }
        } catch (JSONException | android.content.pm.PackageManager.NameNotFoundException e) { }
    }
    private File saved() { return new File(c.getFilesDir(), "read"); }

    /** Answers a few words at a time, or gives back a command that starts with DO: and isn't shown. Null means it couldn't. */
    private volatile HttpURLConnection now;
    /** Leaves the answer it's writing. */
    void drop() { HttpURLConnection h = now; now = null; if (h != null) new Thread(h::disconnect).start(); }
    String ask(List<String[]> before, String q, java.util.function.BooleanSupplier over, Consumer<String> part) {
        if (Cloud.of(c).ready()) { try { boolean t = Rules.telling(q); JSONArray m = t ? new JSONArray().put(say("system", Rules.TELLER)) : start(); if (!t) for (String[] s : before) m.put(say(s[0].equals("me") ? "user" : "assistant", s.length > 2 ? "DO: " + Link.cut(s[2], 120) : Link.cut(s[1], 500)));
                String s = Cloud.of(c).ask(m.put(say("user", q)), t ? 1200 : 700, h -> now = h, over, x -> { if (!Rules.maybe(x)) part.accept(Rules.plain(x)); }); if (s != null) return Rules.plain(s); } catch (JSONException e) { } finally { now = null; } if (!soon(40)) return null; }   // nobody online could answer, so this phone does
        synchronized (this) { asking++; later(); } HttpURLConnection h = null; boolean tell = Rules.telling(q);
        try { JSONArray m = tell ? new JSONArray().put(say("system", Rules.TELLER)) : start(); if (!tell) for (String[] s : before) m.put(say(s[0].equals("me") ? "user" : "assistant", s.length > 2 ? "DO: " + Link.cut(s[2], 120) : Link.cut(s[1], 350))); m.put(say("user", q));
            byte[] b = body(m, tell ? 400 : 260).put("stream", true).toString().getBytes(StandardCharsets.UTF_8);
            h = (HttpURLConnection) new URL("http://127.0.0.1:" + port + "/v1/chat/completions").openConnection(); now = h; h.setConnectTimeout(3000); h.setReadTimeout(60000); h.setDoOutput(true); h.setRequestProperty("Content-Type", "application/json"); h.setRequestProperty("Authorization", "Bearer " + key); try (OutputStream o = h.getOutputStream()) { o.write(b); } if (h.getResponseCode() != 200) return null;
            StringBuilder o = new StringBuilder(); try (BufferedReader r = new BufferedReader(new InputStreamReader(h.getInputStream(), StandardCharsets.UTF_8))) { String l; while ((l = r.readLine()) != null) { if (!l.startsWith("data: {")) continue; JSONArray k = new JSONObject(l.substring(6)).optJSONArray("choices"); JSONObject d = k == null || k.length() == 0 ? null : k.getJSONObject(0).optJSONObject("delta"); if (d == null || d.isNull("content")) continue; o.append(d.optString("content")); if (!Rules.maybe(o.toString())) part.accept(Rules.plain(o.toString())); } }
            String s = Rules.plain(o.toString()); return s.isEmpty() ? null : s;
        } catch (IOException | JSONException e) { return null; } finally { if (h != null) h.disconnect(); synchronized (this) { asking--; later(); } if (tell) { int at = port; String k = key; new Thread(() -> learn(at, k)).start(); } }   // picks its command instructions up again
    }
}
