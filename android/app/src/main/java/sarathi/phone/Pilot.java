package sarathi.phone;

import android.os.SystemClock;
import java.util.*;
import java.util.function.*;

/** Does a job inside your apps. One answer from the AI holds many steps, and each is done as soon as it's written. Anything risky waits for your yes on the screen, and Stop ends it. */
final class Pilot {
    /** Writes the steps: what it's shown, and somewhere to put the answer as it grows. Null when no AI answered. */
    interface Scribe { String write(String brief, Consumer<String> soFar); }
    private final Doer doer; private final Hands h; private final Scribe scribe; private final BooleanSupplier over;
    Pilot(Doer d, Hands h, Scribe s, BooleanSupplier over) { doer = d; this.h = h; scribe = s; this.over = over; }
    private static final class Halt extends RuntimeException { Halt(String s) { super(s); } }
    private boolean stopped() { return h.stopped || over.getAsBoolean(); }
    private void rest(long ms) { long end = SystemClock.uptimeMillis() + ms; do { if (stopped()) throw new Halt("I stopped."); SystemClock.sleep(Math.max(1, Math.min(40, end - SystemClock.uptimeMillis()))); } while (SystemClock.uptimeMillis() < end); }

    String run(String app, String goal) {
        List<String> did = new ArrayList<>(); String end; h.stopped = false; h.busy = true;
        try { if (!app.isEmpty()) { h.show("Opening " + app + "\u2026", Genie.WORK); String r = doer.launch(app); if (!r.startsWith("Opened")) return r; did.add("opened " + app); rest(900); } end = work(app.isEmpty() ? goal : goal + " (in " + app + ")", did); }
        catch (Halt e) { end = e.getMessage(); } catch (RuntimeException e) { android.util.Log.w("sarathi", "pilot", e); end = "The screen changed while I was working, so I stopped."; } finally { h.busy = false; }
        int n = did.size(); return ((n == 0 ? "" : "I " + (n > 6 ? String.join(", ", did.subList(0, 5)) + " and did " + (n - 5) + " more steps" : n > 1 ? String.join(", ", did.subList(0, n - 1)) + " and " + did.get(n - 1) : did.get(0)) + ". ") + end).trim();
    }
    private String was = "";   // the page before the last tap
    /** Waits for the last tap to change the page, for up to two seconds, and then until it has stopped changing, for up to three. A page with nothing on it yet gets ten: some phones are slow. */
    private Hands.Look look() {
        Hands.Look a = h.look(); for (long end = SystemClock.uptimeMillis() + 2000; a.sign().equals(was) && SystemClock.uptimeMillis() < end; a = h.look()) rest(120); was = ""; for (int i = 0; i < 9 || a.list.isEmpty() && i < 33; i++) { rest(300); Hands.Look b = h.look(); boolean same = a.sign().equals(b.sign()); a = b; if (same && !b.list.isEmpty()) break; }
        if (doer.locked()) throw new Halt("The phone is locked."); String no = Jobs.blocked(a.pkg, a.words, a.secret); if (no != null) throw new Halt(no); return a;
    }
    private String work(String goal, List<String> did) {
        List<String> past = new ArrayList<>(did); int idle = 0, steps = 0;
        for (int turn = 0; turn < 25; turn++) {
            h.show(turn == 0 ? "Working it out\u2026" : "Looking again\u2026", Genie.WORK); Hands.Look s = look(); String q = Jobs.brief(goal, s.app, s.list, s.words, past);
            String[] all = {""}, start = {""}; int[] state = {0}; Object key = new Object(); Consumer<String> add = x -> { synchronized (key) { if (state[0] != 0) return; if (!x.startsWith(start[0])) { state[0] = 1; return; } start[0] = all[0] = x; } };   // a different start means another AI took over, so look again
            Thread ai = new Thread(() -> { String r = null; try { r = scribe.write(q, add); } catch (RuntimeException e) { android.util.Log.w("sarathi", "scribe", e); } if (r != null) add.accept(r + "\n"); synchronized (key) { if (state[0] == 0 || r == null) state[0] = r == null ? 2 : 1; } }); ai.start();
            int i = 0, n = 0;
            while (true) {
                String l = null; int now; synchronized (key) { now = state[0]; String[] ls = all[0].split("\n", -1); if (i < ls.length - 1) l = ls[i]; }
                if (l == null) { if (now == 0) { rest(50); continue; } if (now == 2 && n == 0) return did.size() > 0 && steps > 0 ? "Then the online AI stopped answering, so please check it." : "The online AI didn't answer. Try again in a minute."; break; }
                i++; Jobs.Move m = Jobs.move(l, s.list, goal); if (m == null) continue; if (m.kind.equals("look")) break; if (m.kind.equals("done")) return m.text.isEmpty() ? "That should be it. Please check it." : m.text.replaceFirst("[.]*$", ".");
                if (++steps > 40) return "That was a lot of steps, so I stopped to let you check."; String before = m.kind.equals("type") ? "" : h.look().sign(), d = act(m, s); was = before; if (d == null) { past.add("couldn't do \"" + l.trim() + "\", because it wasn't there any more"); break; }
                past.add(d); did.add(d); n++; if (past.size() > 3 && new HashSet<>(past.subList(past.size() - 4, past.size())).size() == 1) return "Then I wasn't getting any further, so please check it."; if (m.kind.equals("open") || m.kind.equals("press") && !m.text.equals("enter")) break; rest(350);
            }
            idle = n == 0 ? idle + 1 : 0; if (idle > 2) return past.isEmpty() ? "I couldn't see how to do that here." : "Then I wasn't sure what to do next, so please check it."; rest(idle > 0 ? 1200 : 300);   // a slow page may still be opening
        }
        return "That was a lot of steps, so I stopped to let you check.";
    }
    /** One step, checked again against the screen as it is now. Null when the thing has gone. */
    private String act(Jobs.Move m, Hands.Look was) {
        switch (m.kind) {
            case "open": { h.show("Opening " + m.text + "\u2026", Genie.WORK); String r = doer.launch(m.text); if (!r.startsWith("Opened")) return null; rest(900); return "opened " + m.text; }
            case "scroll": h.scroll(m.text); return "scrolled " + m.text;
            case "press": { if (m.text.equals("enter")) { Hands.Look s = check(); if (!s.search && !h.sure("Press Enter here?")) throw new Halt("I didn't press Enter."); return h.enter() ? "pressed Enter" : null; } h.press(m.text); return "went " + m.text; }
            case "tap": case "type": {
                Hands.Look s = check(); String kind = was.list.get(m.at).kind, name = was.list.get(m.at).name; Jobs.Thing t = null; for (Jobs.Thing x : s.list) if (x.kind.equals(kind) && x.name.equals(name)) { if (t == null || x.ref.equals(was.list.get(m.at).ref)) t = x; } if (t == null) return null;
                if (kind.equals("field") && m.kind.equals("type")) { h.show("Typing\u2026", Genie.WORK); return h.fill(t, m.text) ? "typed \"" + Link.cut(m.text, 40) + "\"" : null; }
                h.show("Tapping " + Link.cut(name, 40) + "\u2026", Genie.WORK); if (Jobs.risky(name, s.words) && !h.sure("Tap \"" + Link.cut(name, 60) + "\" in " + s.app + "?")) throw new Halt("I didn't tap \"" + Link.cut(name, 60) + "\"."); if (stopped()) throw new Halt("I stopped."); return h.touch(t) ? "tapped " + Link.cut(name, 40) : null;
            }
        } return null;
    }
    private Hands.Look check() { if (doer.locked()) throw new Halt("The phone is locked."); Hands.Look s = h.look(); String no = Jobs.blocked(s.pkg, s.words, s.secret); if (no != null) throw new Halt(no); return s; }
}
