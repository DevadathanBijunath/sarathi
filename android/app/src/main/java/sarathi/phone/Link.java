package sarathi.phone;

import java.io.*;
import java.net.*;
import java.nio.file.Files;
import java.security.*;
import java.security.spec.*;
import java.util.*;
import org.json.*;

/** Your private account: your own computers and phones, joined straight to each other, with no server. The Mac's is app/Link.swift. Nothing here is Android's, so it can be tested on a computer. */
public class Link {
    static final int PORT = 47821;
    static final Link one = new Link();
    final List<Member> devices = new ArrayList<>(); String me = "", account = "", code = "", state = "", kind = "android", address; int at = PORT, joinPort = PORT; File folder;
    private KeyPair key; private final Map<String, Wire> wires = new HashMap<>(); private final Set<String> calling = new HashSet<>(); private long until; private int tries, inside; private ServerSocket ear; private String earAt = ""; private volatile boolean running;

    static class Reply { final String text; final boolean ask; Reply(String t, boolean a) { text = t; ask = a; } }
    /** What the phone itself does. */
    interface Host { Reply handle(String text, boolean sure); void arrived(File f, String name, Member from, boolean show); void say(String s); void changed(); String clip(); void setClip(String s); File picture() throws IOException; File find(String what); void ring(); boolean locked(); }
    Host host;

    boolean exists() { return !me.isEmpty(); }
    synchronized List<Member> here() { List<Member> l = new ArrayList<>(); for (Member d : devices) if (d.here()) l.add(d); return l; }
    List<Member> others() { List<Member> l = here(); l.removeIf(d -> d.id.equals(me)); return l; }
    synchronized Member by(String id) { for (Member d : devices) if (d.id.equals(id)) return d; return null; }
    Member mine() { return by(me); }
    private String myName() { Member m = mine(); return m == null ? "This phone" : m.name; }
    synchronized boolean online(String id) { return wires.containsKey(id); }
    static String cut(String s, int n) { return s.length() > n ? s.substring(0, n) : s; }
    private static double now() { return System.currentTimeMillis() / 1000.0; }
    static String name(byte[] pub) throws GeneralSecurityException { StringBuilder s = new StringBuilder(); byte[] h = Wire.hash(pub); for (int n = 0; n < 8; n++) s.append(String.format("%02x", h[n])); return s.toString(); }
    private static void sleep(long ms) { try { Thread.sleep(ms); } catch (InterruptedException e) { } }
    private static void go(Runnable r) { Thread t = new Thread(r); t.setDaemon(true); t.start(); }

    // --- keeping it, in the app's own private storage
    private File file() { return new File(folder, "account.json"); }
    synchronized void load() {
        if (exists() || !file().exists()) return;
        try { JSONObject o = new JSONObject(new String(Files.readAllBytes(file().toPath()), "UTF-8")); KeyFactory f = KeyFactory.getInstance("EC"); key = new KeyPair(f.generatePublic(new X509EncodedKeySpec(Wire.un64(o.getString("pub")))), f.generatePrivate(new PKCS8EncodedKeySpec(Wire.un64(o.getString("key"))))); account = o.getString("account"); devices.clear(); JSONArray l = o.getJSONArray("devices"); for (int n = 0; n < l.length(); n++) devices.add(Member.of(l.getJSONObject(n))); me = name(Wire.raw(key.getPublic())); }
        catch (Exception e) { state = "I couldn't open your Sarathi account. Join it again."; }
    }
    private synchronized void save() {
        try { folder.mkdirs(); File t = new File(folder, "account.new"); try (FileOutputStream f = new FileOutputStream(t)) { f.write(Wire.utf(new JSONObject().put("account", account).put("key", Wire.b64(key.getPrivate().getEncoded())).put("pub", Wire.b64(key.getPublic().getEncoded())).put("devices", list()).toString())); f.getFD().sync(); } if (!t.renameTo(file())) throw new IOException(); } catch (IOException | JSONException e) { state = "I couldn't save the account. Is the phone full?"; }
    }
    private Member myself(String n) { Member m = new Member(); m.id = me; m.name = n; m.kind = kind; m.pub = Wire.b64(Wire.raw(key.getPublic())); String ip = ip(); m.addr = ip == null ? "" : ip; m.port = at; m.added = now(); return m; }
    void create(String name, String called) { try { synchronized (this) { key = Wire.pair(); me = name(Wire.raw(key.getPublic())); account = name.trim().isEmpty() ? "Sarathi" : cut(name.trim(), 40); devices.clear(); devices.add(myself(called)); } save(); start(); } catch (GeneralSecurityException e) { state = "This phone couldn't make a key."; } host.changed(); }
    void leave() { synchronized (this) { Member m = mine(); if (m != null) m.gone = now() + 1; } tell(""); sleep(300); forget(); host.changed(); }
    private void forget() { stop(); synchronized (this) { me = ""; account = ""; devices.clear(); } file().delete(); }
    void remove(Member d) { d.gone = now() + 1; save(); tell(""); sleep(200); drop(d.id); host.changed(); }
    private void drop(String id) { Wire w; synchronized (this) { w = wires.remove(id); } if (w != null) w.close(); }
    private synchronized JSONArray list() { JSONArray a = new JSONArray(); try { for (Member d : devices) a.put(d.json()); } catch (JSONException e) { } return a; }
    private void tell(String but) { JSONArray l = list(); Map<String, Wire> w; synchronized (this) { w = new HashMap<>(wires); } for (Map.Entry<String, Wire> x : w.entrySet()) if (!x.getKey().equals(but)) go(() -> { try { x.getValue().send(new JSONObject().put("do", "list").put("devices", l)); } catch (Exception e) { } }); }
    /** The newest word on each device wins, and a removal always counts until it's added again. */
    private void merge(JSONArray l, String from) {
        boolean changed = false, out; List<String> gone = new ArrayList<>(); synchronized (this) {
            for (int n = 0; n < Math.min(64, l.length()); n++) try {
                Member d = Member.of(l.getJSONObject(n)); if (d.added > now() + 86400 || !name(Wire.un64(d.pub)).equals(d.id)) continue; Member x = by(d.id); if (x == null) { devices.add(d); changed = true; continue; }
                String was = x.json().toString(); if (d.added > x.added || d.added == x.added && d.id.equals(from)) { x.name = d.name; x.kind = d.kind; x.added = d.added; if (!d.id.equals(me)) { x.addr = d.addr; x.port = d.port; } } x.gone = Math.max(x.gone, d.gone); if (!x.json().toString().equals(was)) changed = true;
            } catch (Exception e) { }
            Member m = mine(); out = m != null && !m.here(); for (Member d : devices) if (!d.here()) gone.add(d.id);
        }
        if (out) { forget(); host.say("This phone was removed from your Sarathi account."); host.changed(); return; }
        if (!changed) return; save(); tell(from); for (String g : gone) drop(g); for (Member d : others()) call(d.id); host.changed();
    }

    // --- adding a device
    static final String LETTERS = "ABCDEFGHJKMNPQRSTUVWXYZ234567890";
    static String pack(String ip, byte[] secret) throws GeneralSecurityException {
        byte[] b = new byte[9]; String[] p = ip.split("\\."); for (int n = 0; n < 4; n++) b[n] = (byte) Integer.parseInt(p[n]); System.arraycopy(secret, 0, b, 4, 5); byte[] all = Wire.join(b, new byte[]{Wire.hash(b)[0]}); StringBuilder s = new StringBuilder();
        for (int n = 0; n < 75; n += 5) { if (n == 25 || n == 50) s.append('-'); int v = 0; for (int k = n; k < n + 5; k++) v = v << 1 | all[k / 8] >> (7 - k % 8) & 1; s.append(LETTERS.charAt(v)); } return s.toString();
    }
    /** The address and the secret in a code, or null when it was mistyped. */
    static Object[] unpack(String t) throws GeneralSecurityException {
        int[] v = t.toUpperCase(Locale.ROOT).chars().map(LETTERS::indexOf).filter(n -> n >= 0).toArray(); if (v.length != 15) return null; byte[] b = new byte[10]; for (int k = 0; k < 75; k++) if ((v[k / 5] >> (4 - k % 5) & 1) == 1) b[k / 8] |= (byte) (1 << (7 - k % 8));
        byte[] a = Arrays.copyOf(b, 9); if (((Wire.hash(a)[0] ^ b[9]) & 0xE0) != 0) return null; return new Object[]{(a[0] & 255) + "." + (a[1] & 255) + "." + (a[2] & 255) + "." + (a[3] & 255), Arrays.copyOfRange(a, 4, 9)};
    }
    static byte[] stretch(byte[] secret) throws GeneralSecurityException {   // PBKDF2 with SHA-256, one block
        javax.crypto.Mac m = javax.crypto.Mac.getInstance("HmacSHA256"); m.init(new javax.crypto.spec.SecretKeySpec(secret, "HmacSHA256")); byte[] u = m.doFinal(Wire.join(Wire.utf("sarathi join"), new byte[]{0, 0, 0, 1})), o = u.clone(); for (int n = 1; n < 60000; n++) { u = m.doFinal(u); for (int k = 0; k < 32; k++) o[k] ^= u[k]; } return o;
    }
    void invite() { String ip = ip(); if (ip == null) { state = "I can't find this phone's network address. Is Wi-Fi or Tailscale on?"; host.changed(); return; } state = ""; byte[] s = new byte[5]; new SecureRandom().nextBytes(s); try { code = pack(ip, s); } catch (GeneralSecurityException e) { } until = System.currentTimeMillis() + 600000; tries = 0; listen(); host.changed(); }
    void cancel() { code = ""; host.changed(); }
    private static Socket dial(String ip, int port) throws IOException { Socket s = new Socket(); try { s.connect(new InetSocketAddress(ip, port), 8000); return s; } catch (IOException e) { s.close(); throw e; } }
    static final String UNREACHED = "I couldn't reach that device. Is it on, with Tailscale connected on both?";
    /** Joins the account whose code this is. Null when it worked. */
    String join(String text, String called) {
        Wire w = null; try {
            Object[] c = unpack(text); if (c == null) return "That code isn't right. Check each letter."; String ip = (String) c[0]; KeyPair k = Wire.pair(); byte[] pub = Wire.raw(k.getPublic()), q = stretch((byte[]) c[1]); w = new Wire(dial(ip, joinPort)); w.patience(15);
            w.writePlain(new JSONObject().put("v", 1).put("join", Wire.b64(pub)).put("name", called).put("kind", kind).put("proof", Wire.b64(Wire.mac(q, pub, Wire.utf(called + "|" + kind))))); JSONObject a = w.readPlain(); if (a.has("no")) return a.getString("no");
            byte[] b = Wire.un64(a.optString("pub")); if (b.length != 64 || !MessageDigest.isEqual(Wire.un64(a.optString("proof")), Wire.mac(q, b, pub))) return "That device didn't prove it knows the code.";
            Member d = new Member(); d.id = name(b); d.name = a.optString("name", "Device"); d.kind = a.optString("kind"); d.pub = Wire.b64(b); d.addr = ip; d.port = joinPort; d.added = a.optDouble("added", 0);
            synchronized (this) { key = k; me = name(pub); account = a.optString("account", "Sarathi"); devices.clear(); devices.add(myself(called)); devices.add(d); } save(); start(); host.changed(); return null;
        } catch (IOException e) { return UNREACHED; } catch (Exception e) { return "That didn't work. Get a new code and try again."; } finally { if (w != null) w.close(); }
    }
    private void welcome(Wire w, JSONObject o) throws Exception {
        JSONObject a = new JSONObject(); String joined = null; synchronized (this) {
            Object[] c = code.isEmpty() ? null : unpack(code);
            if (c == null || System.currentTimeMillis() > until || tries > 4) { code = ""; a.put("no", "There's no code waiting. Press Add a device to get a new one."); } else {
                byte[] pub = Wire.un64(o.optString("join")), q = stretch((byte[]) c[1]); String n = o.optString("name"), k = o.optString("kind");
                if (pub.length != 64 || !MessageDigest.isEqual(Wire.un64(o.optString("proof")), Wire.mac(q, pub, Wire.utf(n + "|" + k)))) { if (++tries > 4) code = ""; a.put("no", "That code is wrong or has run out."); }
                else { code = ""; Member d = new Member(); d.id = name(pub); d.name = cut(n, 30); d.kind = k; d.pub = Wire.b64(pub); d.added = now(); devices.removeIf(x -> x.id.equals(d.id)); devices.add(d); joined = d.name; byte[] p = Wire.raw(key.getPublic()); a.put("pub", Wire.b64(p)).put("proof", Wire.b64(Wire.mac(q, p, pub))).put("account", account).put("name", myName()).put("kind", kind).put("added", mine().added); }
            } }
        if (joined != null) { save(); tell(""); host.say(joined + " joined your Sarathi account."); } host.changed(); w.writePlain(a); sleep(200);
    }

    // --- connecting
    /** This phone's Tailscale address, or its home network one. */
    String ip() {
        if (address != null) return address; String home = null; try { for (NetworkInterface n : Collections.list(NetworkInterface.getNetworkInterfaces())) if (n.isUp()) for (InetAddress a : Collections.list(n.getInetAddresses())) if (a instanceof Inet4Address) { byte[] b = a.getAddress(); int x = b[0] & 255, y = b[1] & 255; if (x == 100 && y >= 64 && y < 128 && !n.getName().startsWith("rmnet")) return a.getHostAddress(); if (n.getName().startsWith("wlan") && (x == 10 || x == 192 && y == 168 || x == 172 && y >= 16 && y < 32)) home = a.getHostAddress(); } } catch (SocketException e) { } return home;
    }
    void start() {
        if (!exists() || running) return; running = true; listen(); for (Member d : others()) call(d.id);
        go(() -> { while (running) { sleep(25000); check(); List<Wire> w; synchronized (this) { w = new ArrayList<>(wires.values()); } for (Wire x : w) try { x.send(new JSONObject().put("do", "ping")); } catch (Exception e) { } } });
    }
    private volatile int nudges;
    /** You picked the phone up or it changed network, so try every device again now. */
    void nudge() { nudges++; check(); }
    /** The phone moved to another network, or Tailscale came on. */
    void check() { if (!running) return; String ip = ip(); Member m = mine(); if (ip == null || m == null) return; if (!m.addr.equals(ip)) { synchronized (this) { m.addr = ip; m.added = now(); } save(); tell(""); } if (!earAt.equals(ip) || ear == null || ear.isClosed()) listen(); }
    void stop() { running = false; code = ""; try { if (ear != null) ear.close(); } catch (IOException e) { } ear = null; List<Wire> w; synchronized (this) { w = new ArrayList<>(wires.values()); wires.clear(); } for (Wire x : w) x.close(); }
    private boolean again; private volatile long lostAt;
    /** Is it there? Just after the phone changed network, gives it a few seconds to come back. */
    boolean soon(String id) { for (int n = 0; n < 24 && !online(id) && lostAt != 0 && System.nanoTime() - lostAt < 40_000_000_000L; n++) sleep(500); return online(id); }
    /** Android closes this when the phone changes network. Without opening it again, nobody could reach the phone. */
    private void lost(ServerSocket e) { synchronized (this) { if (!running || ear != e) return; ear = null; again = true; lostAt = System.nanoTime(); } try { e.close(); } catch (IOException x) { } go(() -> { for (int n = 0; n < 10 && running && ear == null; n++) { sleep(1500); check(); } }); }
    private synchronized void listen() {
        String ip = ip(); if (ip == null || ear != null && !ear.isClosed() && earAt.equals(ip)) return; try { if (ear != null) ear.close(); ServerSocket e = new ServerSocket(); e.setReuseAddress(true); e.bind(new InetSocketAddress(ip, at), 16); ear = e; earAt = ip; if (again) { again = false; Member m = mine(); if (m != null) { m.added = now(); save(); tell(""); } }   // so the others call back now
            go(() -> { while (true) { Socket s; try { s = e.accept(); } catch (IOException x) { lost(e); return; } synchronized (this) { if (inside > 23) { try { s.close(); } catch (IOException x) { } continue; } inside++; } go(() -> { try { answer(new Wire(s)); } catch (Exception x) { try { s.close(); } catch (IOException y) { } } finally { synchronized (this) { inside--; } } }); } });
        } catch (IOException e) { ear = null; }
    }
    private Member known(String id) { Member d = by(id); return d != null && d.here() && !id.equals(me) ? d : null; }
    private void answer(Wire w) throws Exception {
        try { w.patience(15); JSONObject o = w.readPlain(); if (o.has("join")) { welcome(w, o); return; } String from = o.optString("from"); Member d = known(from); byte[] e = Wire.un64(o.optString("eph")); if (d == null || !o.optString("to").equals(me)) return;
            KeyPair mine = Wire.pair(); byte[] mp = Wire.raw(mine.getPublic()), fresh = Wire.shared(mine, e); w.writePlain(new JSONObject().put("eph", Wire.b64(mp))); w.agree(Wire.shared(key, Wire.un64(d.pub)), fresh, e, mp, from, me, false); use(w);
        } finally { w.close(); }
    }
    /** Keeps trying to reach a device that listens, a little less often each time. */
    private void call(String id) {
        Member d0 = known(id); if (!running || d0 == null || d0.port <= 0 || d0.addr.isEmpty()) return; synchronized (calling) { if (!calling.add(id)) return; }
        go(() -> { double wait = 2; try { while (running) { Member d = known(id); if (d == null || d.port <= 0) break;
            if (!online(id)) { Wire w = null; try { w = new Wire(dial(d.addr, d.port)); w.patience(15); KeyPair mine = Wire.pair(); byte[] mp = Wire.raw(mine.getPublic()); w.writePlain(new JSONObject().put("v", 1).put("from", me).put("to", id).put("eph", Wire.b64(mp))); byte[] e = Wire.un64(w.readPlain().optString("eph")); w.agree(Wire.shared(key, Wire.un64(d.pub)), Wire.shared(mine, e), mp, e, me, id, true); wait = 2; use(w); } catch (Exception e) { } finally { if (w != null) w.close(); } }
            int was = nudges; for (int n = 0; n < wait && running && nudges == was; n++) sleep(1000); wait = nudges == was ? Math.min(120, wait * 1.6) : 2; } } finally { synchronized (calling) { calling.remove(id); } } });
    }
    private void use(Wire w) throws Exception {
        w.send(new JSONObject().put("do", "list").put("devices", list())); boolean first = true; try { while (running) {
            JSONObject o = w.receive(); if (first) { first = false; w.patience(120); synchronized (this) { if (known(w.peer) == null) return; wires.put(w.peer, w); } host.changed(); }
            if (o.has("re")) { w.answered(o); continue; } String s = o.optString("do"); if (s.equals("list")) { JSONArray l = o.optJSONArray("devices"); if (l != null) merge(l, w.peer); } else if (s.equals("ping")) w.send(new JSONObject().put("do", "pong")); else if (!s.isEmpty() && !s.equals("pong")) {
                Runnable r = () -> { try { JSONObject a; try { a = serve(s, o, w.peer); } catch (Exception e) { a = text("That didn't work on " + myName() + "."); } w.send(a.put("re", o.optInt("id"))); } catch (Exception e) { } }; if (s.equals("file")) r.run(); else go(r); }
        } } finally { boolean was; synchronized (this) { was = wires.remove(w.peer, w); } if (was) host.changed(); }
    }

    // --- what another device can ask for
    private static class Coming { FileOutputStream f; File file; String name; long at; } private final Map<String, Coming> coming = new HashMap<>();
    private static JSONObject text(String s) throws JSONException { return new JSONObject().put("text", s); } private static JSONObject no(String s) throws JSONException { return new JSONObject().put("no", s); }
    private JSONObject serve(String s, JSONObject o, String from) throws Exception {
        Member d = known(from); if (d == null) return text("This device isn't in the account.");
        switch (s) {
            case "say": { Reply r = host.handle(cut(o.optString("text"), 1000), o.optBoolean("sure")); return new JSONObject().put(r.ask ? "ask" : "text", r.text); }
            case "shot": { File f; try { f = host.picture(); } catch (IOException e) { return text(e.getMessage()); } try { String r = give(f, f.getName(), d, true); return text(r.startsWith("Sent") ? "Here's " + myName() + "'s screen." : r); } finally { f.delete(); } }
            case "send": { Member t = known(o.optString("to")); return text(t == null ? "I don't know that device." : send(o.optString("what"), t)); }
            case "ring": host.ring(); return text(myName() + " is ringing.");
            case "clip": host.setClip(cut(o.optString("text"), 100000)); host.say("Copied from " + d.name + ". Paste it anywhere."); return text("It's on " + myName() + "'s clipboard.");
            case "file": {
                String n = clean(o.optString("name")), k = from + o.optString("tag"); byte[] b = Wire.un64(o.optString("data")); long at = o.optLong("at"); if (b.length == 0) return no("That file didn't arrive properly."); Coming c;
                synchronized (coming) { if (at == 0) { if (coming.size() > 7) return no("Too many files at once."); c = new Coming(); File dir = new File(folder, "coming"); dir.mkdirs(); c.file = File.createTempFile("coming", ".part", dir); c.f = new FileOutputStream(c.file); c.name = n; coming.put(k, c); } c = coming.get(k); if (c == null || c.at != at) return no("Part of the file went missing."); }
                try { c.f.write(b); c.at += b.length; if (o.optBoolean("last")) { c.f.close(); synchronized (coming) { coming.remove(k); } host.arrived(c.file, c.name, d, o.optBoolean("show")); } } catch (IOException e) { c.f.close(); c.file.delete(); synchronized (coming) { coming.remove(k); } return no("I couldn't save the file. The phone may be full."); } return new JSONObject().put("ok", true);
            }
            default: return text(myName() + " needs a newer Sarathi for that.");
        }
    }
    static String clean(String n) { n = n.substring(Math.max(n.lastIndexOf('/'), n.lastIndexOf('\\')) + 1).replaceAll("[\\x00-\\x1f:*?\"<>|]", "").replaceAll("^[. ]+|[. ]+$", ""); if (n.length() > 120) n = n.substring(n.length() - 120); return n.isEmpty() ? "file" : n; }

    // --- asking another device
    private String away(Member d) { return "I can't reach " + d.name + ". Is it on and awake, with Sarathi open" + (d.addr.startsWith("100.") ? " and Tailscale connected" : "") + "?"; }
    private Wire to(Member d) { soon(d.id); synchronized (this) { return wires.get(d.id); } }
    Reply tell(Member d, String text, boolean sure) { Wire w = to(d); if (w == null) return new Reply(away(d), false); try { JSONObject r = w.ask(new JSONObject().put("do", "say").put("text", text).put("sure", sure), 75); return r == null ? new Reply(d.name + " didn't answer.", false) : r.has("ask") ? new Reply(r.optString("ask"), true) : new Reply(r.optString("text", "Done."), false); } catch (JSONException e) { return new Reply("", false); } }
    String ask(Member d, int seconds, String... kv) { Wire w = to(d); if (w == null) return away(d); try { JSONObject o = new JSONObject(); for (int n = 0; n < kv.length; n += 2) o.put(kv[n], kv[n + 1]); JSONObject r = w.ask(o, seconds); return r == null ? d.name + " didn't answer." : r.optString("text", "Done."); } catch (JSONException e) { return ""; } }
    /** Asks the online brain on another of your devices. Null when it can't, and then no[0] says why. */
    String think(Member d, String rules, String q, String[] no) { Wire w = to(d); if (w == null) { no[0] = away(d); return null; } try { JSONObject r = w.ask(new JSONObject().put("do", "think").put("rules", cut(rules, 6000)).put("text", cut(q, 14000)), 60); if (r == null || !r.has("text")) { no[0] = r == null || !r.has("no") ? d.name + " needs Sarathi 2.3 and the online brain." : r.optString("no"); return null; } return r.optString("text"); } catch (JSONException e) { return null; } }
    String give(File f, String n, Member d, boolean show) {
        Wire w = to(d); if (w == null) return away(d); String tag = UUID.randomUUID().toString(); long size = f.length(), at = 0; if (size == 0) return n + " is empty.";
        try (DataInputStream s = new DataInputStream(new FileInputStream(f))) { while (at < size) { byte[] b = new byte[(int) Math.min(512 * 1024, size - at)]; s.readFully(b); JSONObject r = w.ask(new JSONObject().put("do", "file").put("name", n).put("tag", tag).put("at", at).put("data", Wire.b64(b)).put("last", at + b.length >= size).put("show", show), 60); if (r == null) return d.name + " disconnected before all of it arrived."; if (!r.optBoolean("ok")) return r.optString("no", d.name + " couldn't save it."); at += b.length; } } catch (IOException | JSONException e) { return "I can't open " + n + "."; } return "Sent " + n + " to " + d.name + ".";
    }
    String send(String what, Member d) {
        if (what.toLowerCase(Locale.ROOT).matches("this|that|it|(?:the |my )?clipboard|what i(?:'ve)? (?:just )?copied|this text|this link")) { String t = host.clip(); return t == null || t.isEmpty() ? "Copy it first, then open Sarathi and ask me to send it." : ask(d, 30, "do", "clip", "text", t); }
        File f = host.find(what); return f == null ? "I couldn't find \"" + what + "\" on " + myName() + "." : give(f, f.getName(), d, false);
    }
    /** Carries out what Where worked out. When it needs a yes first, sure[0] does it. */
    String far(Where.Job j, Host h, java.util.function.Supplier<String>[] sure) {
        Member a = j.a == null ? null : by(j.a), b = j.b == null ? null : by(j.b);
        switch (j.kind) {
            case "list": { StringBuilder s = new StringBuilder(); for (Member d : here()) s.append(s.length() > 0 ? "\n" : "").append(d.name).append(": ").append(d.id.equals(me) ? "this one" : online(d.id) ? "connected" : "not reachable"); return s.toString(); }
            case "shot": return ask(a, 75, "do", "shot");
            case "ring": if (a.id.equals(me)) { h.ring(); return "Here I am!"; } return ask(a, 20, "do", "ring");
            case "send": return a != null ? ask(a, 600, "do", "send", "what", j.text, "to", b.id) : send(j.text, b);
            case "say": { Reply r = tell(a, j.text, false); if (r.ask) { sure[0] = () -> tell(a, j.text, true).text; return r.text + " Say yes to go ahead."; } return r.text; }
            case "all": { StringBuilder s = new StringBuilder(); for (Member d : others()) { Reply r = tell(d, j.text.equals("lock") && d.kind.equals("mac") ? "lock my screen" : j.text, false); s.append(d.name).append(": ").append(r.ask ? "that needs a yes. Ask it on its own." : r.text).append("\n"); } return s + myName() + ": " + h.handle(j.text, false).text; }
            default: return h.handle(j.text, true).text;
        }
    }
}
