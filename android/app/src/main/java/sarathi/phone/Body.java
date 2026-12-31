package sarathi.phone;

import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.pm.*;
import android.media.*;
import android.net.*;
import android.os.*;
import android.speech.*;
import android.speech.tts.*;
import java.io.File;
import java.util.*;
import java.util.function.*;

/** Keeps Sarathi on: joined to your computers, and listening for its name if you want. There's always a notification while it runs. */
public class Body extends Service implements Link.Host {
    static volatile Body it; static final List<String[]> chat = Collections.synchronizedList(new ArrayList<>()); static Runnable changed = () -> { };
    private final Handler main = new Handler(Looper.getMainLooper()); Doer doer; private Supplier<String> pending; private TextToSpeech voice; private SpeechRecognizer ear; private volatile boolean wakeOn; private Thread wakeThread; private PowerManager.WakeLock lock; private Ringtone tone; boolean listening; String heard = ""; private boolean aloud;
    static void start(Context c) { try { c.startForegroundService(new Intent(c, Body.class)); } catch (RuntimeException e) { } }
    SharedPreferences prefs() { return getSharedPreferences("sarathi", 0); }
    @Override public IBinder onBind(Intent i) { return null; }
    @Override public void onCreate() {
        it = this; doer = new Doer(this); NotificationManager m = getSystemService(NotificationManager.class); m.createNotificationChannel(new NotificationChannel("on", "Sarathi is on", NotificationManager.IMPORTANCE_LOW)); m.createNotificationChannel(new NotificationChannel("say", "Messages from Sarathi", NotificationManager.IMPORTANCE_HIGH)); front(); lock = getSystemService(PowerManager.class).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sarathi:name");
        Link l = Link.one; l.folder = getFilesDir(); l.host = this; new Thread(() -> { l.load(); l.start(); changed(); }).start(); getSystemService(ConnectivityManager.class).registerDefaultNetworkCallback(new ConnectivityManager.NetworkCallback() { @Override public void onLinkPropertiesChanged(Network n, LinkProperties p) { new Thread(l::nudge).start(); } });
        IntentFilter f = new IntentFilter(Intent.ACTION_SCREEN_OFF); f.addAction(Intent.ACTION_SCREEN_ON); registerReceiver(new BroadcastReceiver() { @Override public void onReceive(Context c, Intent i) { wake(); if (Intent.ACTION_SCREEN_ON.equals(i.getAction())) new Thread(l::nudge).start(); } }, f);
        voice = new TextToSpeech(this, s -> { if (s == TextToSpeech.SUCCESS) voice.setLanguage(new Locale("en", "IN")); }); voice.setOnUtteranceProgressListener(new UtteranceProgressListener() { @Override public void onStart(String u) { } @Override public void onDone(String u) { if ("x".equals(u)) main.post(() -> { if (pending != null && aloud) listen(); else wake(); }); } @Override public void onError(String u) { main.post(Body.this::wake); } });
    }
    @Override public int onStartCommand(Intent i, int f, int n) { if (i != null && "pay".equals(i.getAction())) pay(); if (i != null && "stop".equals(i.getAction())) { stopRing(); if (i.getBooleanExtra("all", false)) { stopSelf(); return START_NOT_STICKY; } } front(); wake(); return START_STICKY; }
    @Override public void onDestroy() { it = null; wakeOn = false; turns.incrementAndGet(); Link.one.stop(); Big.of(this).close(); if (voice != null) voice.shutdown(); if (ear != null) ear.destroy(); stopRing(); }
    private boolean mic() { return doer.can(Manifest.permission.RECORD_AUDIO); }
    /** Payment apps won't run while an app can read the screen and tap, so this really switches that off. Only you can switch it back on. */
    String pay() {
        Hands h = Hands.it; if (h != null) { h.stopped = true; prefs().edit().putBoolean("paused", true).apply(); main.post(() -> { h.hide(); h.disableSelf(); Hands.it = null; front(); changed(); }); }
        return (h == null ? "Control is already off" : "Control is off") + ", so your payment app can run. Close it fully and open it again. To switch Control back on afterwards, pull down Sarathi's notification and tap Control back on.";
    }
    /** The notification, and the microphone only when you've switched on "Hey Sarathi". */
    void front() {
        List<Member> o = Link.one.others(); StringBuilder s = new StringBuilder(); for (Member d : o) if (Link.one.online(d.id)) s.append(s.length() > 0 ? ", " : "Connected to ").append(d.name); PendingIntent open = PendingIntent.getActivity(this, 0, new Intent(this, Main.class), PendingIntent.FLAG_IMMUTABLE), off = PendingIntent.getService(this, 1, new Intent(this, Body.class).setAction("stop").putExtra("all", true), PendingIntent.FLAG_IMMUTABLE);
        boolean paused = Hands.it == null && prefs().getBoolean("paused", false); Notification.Action hands = Hands.it != null ? new Notification.Action.Builder(null, "Pay", PendingIntent.getService(this, 3, new Intent(this, Body.class).setAction("pay"), PendingIntent.FLAG_IMMUTABLE)).build() : new Notification.Action.Builder(null, "Control back on", PendingIntent.getActivity(this, 4, new Intent(android.provider.Settings.ACTION_ACCESSIBILITY_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE)).build();
        Notification.Builder made = new Notification.Builder(this, "on").setSmallIcon(R.drawable.lamp).setContentTitle(wakeOn ? "Sarathi is on, listening for its name" : "Sarathi is on").setContentText(paused ? "Control is off, so payment apps can run" : s.length() > 0 ? s : o.isEmpty() ? "Not joined to your computers yet" : "Your computers aren't reachable").setContentIntent(open).setOngoing(true).addAction(new Notification.Action.Builder(null, "Turn off", off).build()); if (Hands.it != null || paused) made.addAction(hands); Notification n = made.build(); boolean m = mic() && prefs().getBoolean("wake", false);   // kept between hearing its name and hearing you: without it, Android hands over silence
        try { startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE | (m && Build.VERSION.SDK_INT >= 30 ? ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE : 0)); } catch (RuntimeException e) { try { startForeground(1, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE); } catch (RuntimeException x) { } }
    }

    // --- your words
    void submit(String text, boolean spoken) {
        if (running.get() > 0 && text.trim().matches("(?i)(?:please )?(?:stop|cancel|wait|enough|quiet|be quiet|shut up|never ?mind|forget it|stop (?:it|that|talking))[.!]?")) { for (Turn t : new Turn[]{newest, thinker}) if (t != null) t.over = true; running.set(0); Big.of(this).drop(); voice.stop(); add("me", text); add("it", "Stopped."); work(false); return; }
        Turn n = new Turn(), was = newest; n.aloud = spoken; newest = n; if (was != null) was.aloud = false; add("me", text); running.incrementAndGet(); work(true);
        new Thread(() -> {
            mine.set(n); String r; try { r = answer(text.trim()); } catch (RuntimeException e) { r = "That didn't work."; } String x = r;
            if (n.over) { if (n.live != null) changed(); return; }   // you stopped it, or asked something else
            if (n.live != null) n.live[1] = x; else if (n.did != null) add("it", x, n.did); else add("it", x); if (running.updateAndGet(k -> Math.max(0, k - 1)) == 0) work(false); else changed(); Hands h = Hands.it; if (h != null && Main.showing == null) h.show(x, Genie.HAPPY); if (n.aloud) main.post(() -> say2(n, x));
        }).start();
    }
    /** One thing you asked. Several can be going at once, so each keeps its own answer. */
    private static class Turn { volatile String[] live; volatile String did; volatile int spokenTo; volatile boolean aloud, over, thinking; long drawn; }
    private volatile Turn newest, thinker; private final ThreadLocal<Turn> mine = ThreadLocal.withInitial(Turn::new); private final java.util.concurrent.atomic.AtomicInteger running = new java.util.concurrent.atomic.AtomicInteger();
    /** Asks the AI. A newer question takes over from the one before it. Things that don't need the AI happen straight away, beside it. */
    private String think(Big big, String q) {
        Turn t = mine.get(); synchronized (this) { Turn o = thinker; if (o != null && o != t && o.thinking) { o.over = true; if (o.live != null) o.live[1] += "\u2026"; running.updateAndGet(k -> Math.max(0, k - 1)); big.drop(); } thinker = t; t.thinking = true; }
        try { String a = big.ask(before(), q, () -> t.over, this::soFar); return t.over ? "" : a; } finally { t.thinking = false; }
    }
    /** Shows an answer as it's being written, and says each sentence as soon as it's finished. */
    private void soFar(String t) {
        Turn n = mine.get(); if (n.over) return; if (n.live == null) { n.live = new String[]{"it", t}; chat.add(n.live); } else n.live[1] = t; long now = SystemClock.elapsedRealtime(); if (now - n.drawn > 250) { n.drawn = now; main.post(changed); Hands h = Hands.it; if (h != null && Main.showing == null) h.show(t, Genie.WORK); }
        if (n.aloud) { int e = Rules.sentence(t, n.spokenTo); if (e > n.spokenTo) { String s = t.substring(n.spokenTo, e).trim(); boolean first = n.spokenTo == 0; n.spokenTo = e; main.post(() -> voice.speak(s, first ? TextToSpeech.QUEUE_FLUSH : TextToSpeech.QUEUE_ADD, null, "part")); } }
    }
    private static final long TALK = 10 * 60_000; private long asked;
    /** The last few things you said to each other, if it's the same talk. */
    private List<String[]> before() { List<String[]> o = new ArrayList<>(); long now = SystemClock.elapsedRealtime(); if (asked > 0 && now - asked < TALK) synchronized (chat) { int n = chat.size() - 1; for (int i = Math.max(0, n - 6); i < n; i++) o.add(chat.get(i)); } while (!o.isEmpty() && !o.get(0)[0].equals("me")) o.remove(0); asked = now; return o; }
    boolean working; private void work(boolean b) { working = b; changed(); Hands h = Hands.it; if (b && h != null && Main.showing == null) h.show("\u2026", Genie.WORK); }
    private void add(String... l) { chat.add(l); while (chat.size() > 60) chat.remove(0); changed(); }
    private void say2(Turn n, String t) { int k = Math.min(n.spokenTo, t.length()); boolean more = k > 0; String rest = Link.cut(t.substring(k).trim(), 600); if (voice.speak(rest.isEmpty() ? " " : rest, more ? TextToSpeech.QUEUE_ADD : TextToSpeech.QUEUE_FLUSH, null, "x") != TextToSpeech.SUCCESS) wake(); }
    private final Know.Store facts = new Know.Store() { @Override public String get(String k) { return prefs().getString("know-" + k, ""); } @Override public void put(String k, String v) { prefs().edit().putString("know-" + k, v).apply(); } };
    @SuppressWarnings("unchecked") private String answer(String t) {
        Supplier<String> p = pending; pending = null; if (p != null) { if (t.matches("(?i)(?:yes|yeah|yep|yup|sure|ok|okay|do it|go ahead|confirm)\\b.*")) return p.get(); if (t.matches("(?i)(?:no|nope|don't|cancel|stop|never ?mind)\\b.*")) return "OK, I left it."; }
        Link l = Link.one; if (l.exists()) { Where.Job j = Where.said(t, l.here(), l.me); if (j != null && j.kind.equals("here")) t = j.text; else if (j != null) return away(j, t); }
        if (t.matches("(?i)(?:please )?(?:(?:turn |switch )?(?:on )?payment mode(?: on)?|(?:turn|switch) (?:off )?(?:your )?control(?: off)?|(?:i want to|i need to|let me) (?:pay|make a payment|use bhim)(?: .{0,40})?)[.!]?")) return pay();
        String q = t, known = Know.answer(q, facts, Locale.getDefault().getCountry()); if (known != null) return known; Link.Reply r = doer.handle(q, false, true); if (r != null && r.text.startsWith("I opened Settings. I don't know a page") && prefs().getBoolean("pilot", false)) { String[] more = Jobs.wants(q); if (more != null) return pilot(more, q); }   // no such page, so it looks for it
        if (r != null) { mine.get().did = q; if (r.ask) { pending = () -> doer.handle(q, true, true).text; return r.text + " Say yes to go ahead."; } return r.text; }
        if (q.matches("(?i)(?:turn |switch )?(?:on |off )?pilot(?: mode)?(?: on| off)?[.!]?")) { boolean on = !q.toLowerCase(Locale.ROOT).contains("off"); prefs().edit().putBoolean("pilot", on).apply(); return on ? "Pilot mode is on. Try: open YouTube and find lofi music. I ask before anything risky, and Stop ends it." : "Pilot mode is off."; }
        String[] job = Jobs.wants(q); if (job != null && (job[0].isEmpty() || doer.installed(job[0]))) return pilot(job, q);
        Big big = Big.of(this); boolean fresh = Rules.fresh(q); if (!fresh && big.can(40)) { String a = think(big, q); if (mine.get().over) return ""; if (a != null) return act(a, q); }
        for (String k : new String[]{"mac", "windows"}) for (Member d : l.others()) if (d.kind.equals(k) && l.online(d.id)) { Link.Reply x = l.tell(d, q, false); if (x.ask) { pending = () -> l.tell(d, q, true).text; return x.text + " Say yes to go ahead."; } return x.text; }   // your computer has the bigger brain
        if (fresh && big.can(40) && !Rules.today(q)) { String a = think(big, q); if (mine.get().over) return ""; if (a != null) return act(a, q); }
        if (Know.fact(q)) try { String a = Know.lookup(q); if (a != null) return a; } catch (java.io.IOException | org.json.JSONException e) { android.util.Log.w("sarathi", "lookup", e); }
        return doer.handle("google " + q, false, true).text + (big.ready() || fresh ? "" : big.fits() ? " For real answers, get the AI in Set up." : " For real answers, join me to your computer.");
    }

    /** Uses an app for you, one tap at a time. The thinking is done by the online brain, here or on your own computer. */
    private String pilot(String[] job, String q) {
        if (!prefs().getBoolean("pilot", false)) return "I can do that by using the app for you. To let me, say: pilot mode on"; Hands h = Hands.it; if (h == null) return Hands.OFF; if (h.busy) return "I'm already busy with something. Press Stop first.";
        Cloud c = Cloud.of(this); Link l = Link.one; Member pc = null; if (!c.ready()) for (String k : new String[]{"mac", "windows"}) for (Member d : l.others()) if (pc == null && d.kind.equals(k) && l.online(d.id)) pc = d; if (!c.ready() && pc == null) return "To use apps for you, I need the online brain. Add a free key in Set up, or join me to a computer that has one.";
        Turn t = mine.get(); t.did = q; Member brain = pc; String[] no = {null}; BooleanSupplier over = () -> t.over;
        Pilot p = new Pilot(doer, h, (brief, part) -> { if (brain != null) return l.think(brain, Jobs.RULES, brief, no); try { return c.ask(new org.json.JSONArray().put(new org.json.JSONObject().put("role", "system").put("content", Jobs.RULES)).put(new org.json.JSONObject().put("role", "user").put("content", brief)), 900, x -> { }, over, part); } catch (org.json.JSONException e) { return null; } }, over);
        String r = p.run(job[0], job[1]); String why = no[0] != null ? no[0] : c.trouble; return r.contains("online AI") && !why.isEmpty() ? r + " " + why : r;
    }
    /** Does it on another device. The genie flies there, and comes back with the answer. */
    @SuppressWarnings("unchecked") private String away(Where.Job j, String said) { mine.get().did = said; Link l = Link.one; boolean fly = !j.kind.equals("list") && (j.kind.equals("all") ? !l.others().isEmpty() : j.a != null && l.online(j.a) || j.b != null && l.online(j.b)); if (fly) Fx.leave(); Supplier<String>[] s = new Supplier[1]; long t = SystemClock.elapsedRealtime(); String r = l.far(j, this, s); if (fly && SystemClock.elapsedRealtime() - t > 1000) Fx.arrive(); pending = s[0]; return r; }
    /** What the AI made of it: an answer, or a command in your own words, which goes through the same rules and the same questions as if you'd said it that way. */
    private String act(String a, String q) {
        if (!Rules.maybe(a)) return a; String k = Rules.command(a, q); if (k == null) return "I didn't catch that. Try saying it a shorter way."; Link l = Link.one; Where.Job j = l.exists() ? Where.parse(k, l.here(), l.me) : null; String what = j == null ? k : j.text;
        if (j == null || j.kind.matches("say|here|all")) { if (!Rules.yours(what, q)) return j != null && j.kind.equals("say") && Rules.has(what, "^(?:open|play|search|pause|mute|close)\\b") && Rules.yours("open " + what.replaceFirst("^\\w+ ?", ""), q) ? away(j, k) : "I'm not sure what you want me to do. Try saying it a shorter way."; }
        if (j != null && !j.kind.equals("here")) return away(j, k); Link.Reply r = doer.handle(what, false, true); if (r == null) return "I can't do that one yet."; mine.get().did = what; if (r.ask) { pending = () -> doer.handle(what, true, true).text; return r.text + " Say yes to go ahead."; } return r.text;
    }

    // --- listening
    /** Listens for its name while that's switched on. */
    private final java.util.concurrent.atomic.AtomicInteger turns = new java.util.concurrent.atomic.AtomicInteger();
    private final Runnable again = this::wake;
    void wake() {
        boolean talking = voice != null && voice.isSpeaking(); main.removeCallbacks(again); if (talking) main.postDelayed(again, 1000);   // looks again once it has finished speaking
        boolean want = prefs().getBoolean("wake", false) && mic() && !listening && !talking && (prefs().getBoolean("always", false) || getSystemService(PowerManager.class).isInteractive()); if (want == wakeOn && (!want || wakeThread != null && wakeThread.isAlive())) return; wakeOn = want; int turn = turns.incrementAndGet(); front(); if (!want) return; Thread old = wakeThread;
        wakeThread = new Thread(() -> { AudioRecord a = null; boolean called = false; try { if (old != null) old.join(2000); if (prefs().getBoolean("always", false)) lock.acquire(); Wake w = new Wake(getAssets()::open); a = new AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION, 16000, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, 32000); a.startRecording(); short[] b = new short[1280]; while (turns.get() == turn && !called) { int n = a.read(b, 0, b.length); if (n <= 0) break; called = w.add(b, n); } } catch (Exception e) { android.util.Log.w("sarathi", "wake", e); } finally { if (a != null) a.release(); if (lock.isHeld()) lock.release(); }
            boolean heard = called; main.post(() -> { if (turns.get() != turn) return; wakeOn = false; if (heard) { byName = true; listen(); } else main.postDelayed(again, 3000); });   // only the newest listener may say it has stopped; if the microphone dropped, it tries again
        }); wakeThread.start();
    }
    private boolean byName;   // it may have misheard, so until there are real words it wakes nothing big and asks nothing
    private boolean spoke, asking;   // it heard you but not the words, so it asks once more
    void listen() {
        if (listening) return; if (!mic()) byName = false; if (!mic() || !SpeechRecognizer.isRecognitionAvailable(this)) { add("it", mic() ? "This phone has no speech recognition. Type to me instead." : "Allow the microphone in Set up first."); return; } listening = true; wakeOn = false; turns.incrementAndGet(); if (!byName) Big.of(this).warm(); heard = ""; if (voice != null) voice.stop(); changed(); Hands h = Hands.it; Fx.glow(); if (h != null && Main.showing == null && !byName) h.show(asking ? "Sorry, say that again?" : "I'm listening\u2026", Genie.LISTEN);
        if (ear == null) { ear = SpeechRecognizer.createSpeechRecognizer(this); ear.setRecognitionListener(new RecognitionListener() {
            private String first(Bundle b) { ArrayList<String> l = b.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION); return l == null || l.isEmpty() ? "" : l.get(0); } private void done(String t) { Fx.dark(); listening = false; heard = ""; boolean ask = t.trim().isEmpty() && spoke && !asking && !byName; byName = false; spoke = false; asking = ask; if (ask) { listen(); return; } Hands h = Hands.it; if (t.trim().isEmpty()) { if (h != null) h.hide(); changed(); wake(); } else submit(t, true); }
            @Override public void onResults(Bundle b) { done(first(b)); } @Override public void onPartialResults(Bundle b) { if (heard.isEmpty() && !first(b).isEmpty()) Big.of(Body.this).warm(); heard = first(b); changed(); Hands h = Hands.it; if (h != null && Main.showing == null && !heard.isEmpty()) h.show(heard, Genie.LISTEN); } @Override public void onError(int e) { done(""); } @Override public void onReadyForSpeech(Bundle b) { } @Override public void onBeginningOfSpeech() { spoke = true; } @Override public void onRmsChanged(float f) { Fx.loud(f); } @Override public void onBufferReceived(byte[] b) { } @Override public void onEndOfSpeech() { } @Override public void onEvent(int t, Bundle b) { } }); }
        main.postDelayed(() -> { if (listening) ear.startListening(new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM).putExtra(RecognizerIntent.EXTRA_LANGUAGE, "en-IN").putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)); }, 150);
    }
    void stopListening() { spoke = false; if (listening && ear != null) ear.stopListening(); }

    // --- what your other devices can ask for
    @Override public Link.Reply handle(String t, boolean sure) { if (!Rules.has(t, "screen|picture|photo|\\block\\b")) Fx.arrive(); Link.Reply r = doer.handle(t, sure, false); if (r == null) return new Link.Reply("I can't do that on the phone yet.", false); if (!r.ask) { add("it", "Your computer asked: " + Link.cut(t, 80)); if (Main.showing == null) note("Your computer asked: " + Link.cut(t, 80), new Intent(this, Main.class), "on"); } return r; }
    @Override public void arrived(File f, String name, Member d, boolean show) { try { boolean pic = name.toLowerCase(Locale.ROOT).matches(".*\\.(?:png|jpe?g|webp|gif|heic)"); Uri u = doer.save(f, name, pic); String s = show ? "Here's " + d.name + "'s screen." : name + " arrived from " + d.name + ". It's in " + (pic ? "Pictures" : "Downloads") + ", Sarathi."; chat.add(pic ? new String[]{"it", s, u.toString()} : new String[]{"it", s}); changed(); note(s, new Intent(Intent.ACTION_VIEW).setDataAndType(u, getContentResolver().getType(u)).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)); } catch (java.io.IOException | RuntimeException e) { say("I couldn't save " + name + "."); } finally { f.delete(); } }
    @Override public void say(String s) { add("it", s); if (Main.showing == null) note(s, new Intent(this, Main.class)); }
    private void note(String s, Intent i) { note(s, i, "say"); }
    private void note(String s, Intent i, String how) { getSystemService(NotificationManager.class).notify(2, new Notification.Builder(this, how).setSmallIcon(R.drawable.lamp).setContentTitle("Sarathi").setContentText(s).setStyle(new Notification.BigTextStyle().bigText(s)).setAutoCancel(true).setContentIntent(PendingIntent.getActivity(this, s.hashCode(), i, PendingIntent.FLAG_IMMUTABLE)).build()); }
    @Override public void changed() { main.post(() -> { if (it != null) front(); changed.run(); }); }
    @Override public String clip() { if (Main.showing == null) return null; ClipData d = getSystemService(ClipboardManager.class).getPrimaryClip(); if (d == null || d.getItemCount() == 0 || Build.VERSION.SDK_INT >= 33 && d.getDescription().getExtras() != null && d.getDescription().getExtras().getBoolean(ClipDescription.EXTRA_IS_SENSITIVE)) return null; CharSequence t = d.getItemAt(0).coerceToText(this); return t == null ? null : t.toString(); }
    @Override public void setClip(String s) { main.post(() -> getSystemService(ClipboardManager.class).setPrimaryClip(ClipData.newPlainText("Sarathi", s))); }
    @Override public File picture() throws java.io.IOException { return doer.picture(); } @Override public File find(String w) { return doer.find(w); } @Override public boolean locked() { return doer.locked(); }
    /** Rings out loud even on silent, for 30 seconds or until you touch it. */
    @Override public void ring() { main.post(() -> { stopRing(); AudioManager a = getSystemService(AudioManager.class); try { a.setStreamVolume(AudioManager.STREAM_ALARM, a.getStreamMaxVolume(AudioManager.STREAM_ALARM), 0); } catch (SecurityException e) { } tone = RingtoneManager.getRingtone(this, RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)); if (tone == null) return; tone.setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build()); tone.setLooping(true); tone.play(); main.postDelayed(this::stopRing, 30000); getSystemService(NotificationManager.class).notify(3, new Notification.Builder(this, "say").setSmallIcon(R.drawable.lamp).setContentTitle("Here I am!").setContentText("Tap to stop the sound").setAutoCancel(true).setContentIntent(PendingIntent.getService(this, 3, new Intent(this, Body.class).setAction("stop"), PendingIntent.FLAG_IMMUTABLE)).build()); }); }
    void stopRing() { if (tone != null) { tone.stop(); tone = null; } }
}
