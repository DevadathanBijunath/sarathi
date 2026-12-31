package sarathi.phone;

import android.accessibilityservice.*;
import android.content.*;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.hardware.HardwareBuffer;
import android.os.*;
import android.view.*;
import android.view.accessibility.*;
import android.widget.*;
import java.io.*;
import java.util.*;
import java.util.concurrent.*;

/** Sarathi's hands on the phone: taps, typing, scrolling and pictures of the screen, only when asked. */
public class Hands extends AccessibilityService {
    static volatile Hands it; static final String OFF = "On the phone, open Sarathi, Set up, and switch on Control first."; private final Handler main = new Handler(Looper.getMainLooper()); private LinearLayout bubble; private TextView words; private Genie genie; private final Runnable away = this::hide;
    @Override protected void onServiceConnected() { it = this; getSharedPreferences("sarathi", 0).edit().remove("paused").apply(); Body b = Body.it; if (b != null) b.front(); } @Override public boolean onUnbind(Intent i) { it = null; return false; } @Override public void onDestroy() { it = null; } @Override public void onAccessibilityEvent(AccessibilityEvent e) { } @Override public void onInterrupt() { }

    /** Bank and payment apps, and anywhere there's a password. */
    private static boolean money(CharSequence pkg) { return pkg != null && pkg.toString().toLowerCase(Locale.ROOT).matches(".*(?:bank|paytm|phonepe|paisa|walletnfcrel|spay|upi|bhim|payment|paypal|venmo|\\.pay\\b|wallet|groww|zerodha|coinbase|binance).*"); }
    static final String MONEY = "I stay out of bank and payment apps. Do that one yourself.";
    private List<AccessibilityNodeInfo> roots() { List<AccessibilityNodeInfo> l = new ArrayList<>(); AccessibilityNodeInfo a = getRootInActiveWindow(); if (a != null && !getPackageName().contentEquals(String.valueOf(a.getPackageName()))) l.add(a); for (AccessibilityWindowInfo w : getWindows()) if (w.getType() != AccessibilityWindowInfo.TYPE_ACCESSIBILITY_OVERLAY) { AccessibilityNodeInfo r = w.getRoot(); if (r != null && !r.equals(a)) l.add(r); } return l; }
    boolean private_() { for (AccessibilityNodeInfo r : roots()) if (money(r.getPackageName())) return true; return false; }
    private interface See { void at(AccessibilityNodeInfo n); }
    private static void walk(AccessibilityNodeInfo n, See f, int depth) { if (n == null || depth > 60) return; if (n.isVisibleToUser()) f.at(n); for (int k = 0; k < n.getChildCount(); k++) walk(n.getChild(k), f, depth + 1); }
    private static String label(AccessibilityNodeInfo n) { CharSequence t = n.getText(); if (t == null || t.length() == 0) t = n.getContentDescription(); if ((t == null || t.length() == 0) && n.getHintText() != null) t = n.getHintText(); return t == null ? "" : t.toString().trim(); }

    /** A page that was only just opened needs a moment, so look again for a few seconds. */
    private String patient(java.util.function.Supplier<String> f) { String r = null; long end = SystemClock.uptimeMillis() + 5000; for (int n = 0; n < 9 && SystemClock.uptimeMillis() < end; n++) { r = f.get(); if (r != null) return r; SystemClock.sleep(350); } return null; }
    String tap(String what) { String r = patient(() -> tapNow(what)); return r == null ? "I can't see \"" + what + "\" on the screen." : r; }
    String type(String text) { String r = patient(() -> typeNow(text)); return r == null ? "Tap where the words should go first." : r; }
    String read() { String r = patient(this::readNow); return r == null ? "I can't read anything on this screen." : r; }
    private String tapNow(String what) {
        if (private_()) return MONEY; String w = what.toLowerCase(Locale.ROOT); AccessibilityNodeInfo[] best = new AccessibilityNodeInfo[1]; int[] score = {0};
        for (AccessibilityNodeInfo r : roots()) walk(r, n -> { String l = label(n).toLowerCase(Locale.ROOT); int s = l.isEmpty() ? 0 : l.equals(w) ? 4 : l.startsWith(w) && l.length() < w.length() + 25 ? 3 : l.contains(w) && l.length() < w.length() + 40 ? 2 : 0; if (s > 0 && n.isClickable()) s = s * 2 + 1; else s *= 2; if (s > score[0]) { score[0] = s; best[0] = n; } }, 0);
        AccessibilityNodeInfo n = best[0]; if (n == null) return null; for (AccessibilityNodeInfo p = n; p != null; p = p.getParent()) if (p.isClickable() && p.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return "Tapped " + label(n) + ".";
        Rect b = new Rect(); n.getBoundsInScreen(b); return stroke(b.exactCenterX(), b.exactCenterY(), b.exactCenterX(), b.exactCenterY(), 60) ? "Tapped " + label(n) + "." : "I couldn't tap that.";
    }
    private String typeNow(String text) {
        if (private_()) return MONEY; AccessibilityNodeInfo n = null; for (AccessibilityNodeInfo r : roots()) { n = r.findFocus(AccessibilityNodeInfo.FOCUS_INPUT); if (n != null) break; }
        if (n == null || !n.isEditable()) { AccessibilityNodeInfo[] f = new AccessibilityNodeInfo[1]; for (AccessibilityNodeInfo r : roots()) walk(r, x -> { if (f[0] == null && x.isEditable()) f[0] = x; }, 0); n = f[0]; } if (n == null) return null; if (n.isPassword()) return "I don't type passwords. Do that one yourself.";
        String had = n.getText() == null || n.isShowingHintText() ? "" : n.getText().toString(); Bundle b = new Bundle(); b.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, had.isEmpty() ? text : had + (had.endsWith(" ") ? "" : " ") + text); return n.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, b) ? "Typed it." : "This app won't let me type there.";
    }
    String scroll(String way) { Point p = new Point(); ((WindowManager) getSystemService(WINDOW_SERVICE)).getDefaultDisplay().getRealSize(p); float x = p.x / 2f, a = p.y * .72f, b = p.y * .30f; return stroke(x, way.equals("up") ? b : a, x, way.equals("up") ? a : b, 320) ? "Scrolled " + way + "." : "I couldn't scroll."; }
    private boolean stroke(float x, float y, float x2, float y2, int ms) { android.graphics.Path p = new android.graphics.Path(); p.moveTo(x, y); if (x != x2 || y != y2) p.lineTo(x2, y2); CountDownLatch l = new CountDownLatch(1); boolean[] ok = {false}; if (!dispatchGesture(new GestureDescription.Builder().addStroke(new GestureDescription.StrokeDescription(p, 0, ms)).build(), new GestureResultCallback() { @Override public void onCompleted(GestureDescription d) { ok[0] = true; l.countDown(); } @Override public void onCancelled(GestureDescription d) { l.countDown(); } }, main)) return false; try { l.await(3, TimeUnit.SECONDS); } catch (InterruptedException e) { } return ok[0]; }
    String press(String key) { int k = key.equals("home") ? GLOBAL_ACTION_HOME : key.equals("back") ? GLOBAL_ACTION_BACK : key.equals("recents") ? GLOBAL_ACTION_RECENTS : key.equals("quick") ? GLOBAL_ACTION_QUICK_SETTINGS : key.equals("lock") ? GLOBAL_ACTION_LOCK_SCREEN : GLOBAL_ACTION_NOTIFICATIONS; return performGlobalAction(k) ? key.equals("lock") ? "Locked." : "Done." : "The phone didn't let me."; }
    private String readNow() { if (private_()) return MONEY; StringBuilder o = new StringBuilder(); Set<String> seen = new HashSet<>(); AccessibilityNodeInfo r = getRootInActiveWindow(); if (r == null) return null; walk(r, n -> { String l = n.isPassword() ? "" : label(n); if (!l.isEmpty() && o.length() < 1500 && seen.add(l)) o.append(o.length() > 0 ? "\n" : "").append(l); }, 0); return o.length() == 0 ? null : o.toString(); }
    void picture(File f) throws IOException {
        if (Build.VERSION.SDK_INT < 30) throw new IOException("Screenshots need Android 11 or newer."); if (private_()) throw new IOException(MONEY); CompletableFuture<Object> r = new CompletableFuture<>();
        takeScreenshot(Display.DEFAULT_DISPLAY, Executors.newSingleThreadExecutor(), new TakeScreenshotCallback() { @Override public void onSuccess(ScreenshotResult s) { try (HardwareBuffer b = s.getHardwareBuffer()) { r.complete(Bitmap.wrapHardwareBuffer(b, s.getColorSpace()).copy(Bitmap.Config.ARGB_8888, false)); } catch (Exception e) { r.complete(e); } } @Override public void onFailure(int code) { r.complete(code); } });
        try { Object o = r.get(8, TimeUnit.SECONDS); if (!(o instanceof Bitmap)) throw new IOException(Integer.valueOf(3).equals(o) ? "Wait a second, then ask again." : "The phone didn't let me take that picture."); try (FileOutputStream s = new FileOutputStream(f)) { ((Bitmap) o).compress(Bitmap.CompressFormat.PNG, 100, s); } } catch (InterruptedException | ExecutionException | TimeoutException e) { throw new IOException("The phone didn't answer."); }
    }

    // --- for Pilot
    /** What's on the screen: the things that can be used, and the words beside them. */
    static final class Look { String app = "", pkg = "", words = ""; boolean secret, search; final List<Jobs.Thing> list = new ArrayList<>(); String sign() { StringBuilder o = new StringBuilder(pkg); for (Jobs.Thing t : list) o.append('|').append(t.name).append(t.value).append(t.on); return o.toString(); } }
    volatile boolean busy, stopped;
    Look look() {
        Look s = new Look(); AccessibilityNodeInfo a = getRootInActiveWindow(); if (a == null || getPackageName().contentEquals(String.valueOf(a.getPackageName()))) { a = null; for (AccessibilityNodeInfo r : roots()) if (!"com.android.systemui".contentEquals(String.valueOf(r.getPackageName()))) { a = r; break; } } if (a == null) return s;
        s.pkg = String.valueOf(a.getPackageName()); try { s.app = getPackageManager().getApplicationLabel(getPackageManager().getApplicationInfo(s.pkg, 0)).toString(); } catch (android.content.pm.PackageManager.NameNotFoundException | RuntimeException e) { s.app = s.pkg; }
        StringBuilder w = new StringBuilder(); Set<String> seen = new HashSet<>(); gather(a, s, w, seen, false, 0, SystemClock.uptimeMillis() + 2500); for (AccessibilityNodeInfo r : roots()) if (money(r.getPackageName())) s.pkg = String.valueOf(r.getPackageName()); s.words = w.toString(); return s;
    }
    private static void gather(AccessibilityNodeInfo n, Look s, StringBuilder w, Set<String> seen, boolean inside, int depth, long end) {
        if (n == null || depth > 60 || SystemClock.uptimeMillis() > end || s.list.size() >= 120) return;
        if (n.isVisibleToUser()) {
            if (n.isPassword()) s.secret = true;
            else if (n.isEditable()) { String hint = n.getHintText() == null ? "" : n.getHintText().toString().trim(), d = n.getContentDescription() == null ? "" : n.getContentDescription().toString().trim(), id = n.getViewIdResourceName() == null ? "" : n.getViewIdResourceName().replaceFirst(".*/", "").replace('_', ' '); Jobs.Thing t = new Jobs.Thing("field", !hint.isEmpty() ? hint : !d.isEmpty() ? d : !id.isEmpty() ? id : "text box"); t.value = n.getText() == null || n.isShowingHintText() ? "" : n.getText().toString(); t.ref = n; s.list.add(t); if (n.isFocused() && (t.name + " " + id).toLowerCase(Locale.ROOT).matches(".*\\b(?:search|find|query|address|url)\\b.*")) s.search = true; }
            else if (n.isClickable() || n.isCheckable()) { StringBuilder o = new StringBuilder(label(n)); if (o.length() == 0) inner(n, o, 0); String name = o.toString().replaceAll("\\s+", " ").trim(); if (!name.isEmpty() && n.isEnabled()) { Jobs.Thing t = new Jobs.Thing(n.isCheckable() ? "switch" : "button", Link.cut(name, 120)); if (n.isCheckable()) t.on = n.isChecked(); t.ref = n; if (seen.add(t.kind + t.name)) s.list.add(t); } inside = true; }
            else { String l = label(n); if (!inside && !l.isEmpty() && w.length() < 1500 && seen.add("text" + l)) w.append(w.length() > 0 ? " / " : "").append(l); }
        }
        for (int k = 0; k < n.getChildCount(); k++) gather(n.getChild(k), s, w, seen, inside, depth + 1, end);
    }
    /** A row with no name of its own is called by the words in it, unless they belong to a button of their own. */
    private static void inner(AccessibilityNodeInfo n, StringBuilder o, int depth) { for (int k = 0; k < n.getChildCount() && o.length() < 110 && depth < 8; k++) { AccessibilityNodeInfo c = n.getChild(k); if (c == null || c.isClickable() || c.isPassword()) continue; String l = label(c); if (!l.isEmpty()) o.append(o.length() > 0 ? ", " : "").append(l); else inner(c, o, depth + 1); } }
    boolean touch(Jobs.Thing t) { AccessibilityNodeInfo n = (AccessibilityNodeInfo) t.ref; if (n.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return true; Rect b = new Rect(); n.getBoundsInScreen(b); return !b.isEmpty() && stroke(b.exactCenterX(), b.exactCenterY(), b.exactCenterX(), b.exactCenterY(), 60); }
    /** Adds to what's there. Only a search box is replaced. */
    boolean fill(Jobs.Thing t, String text) { AccessibilityNodeInfo n = (AccessibilityNodeInfo) t.ref; n.performAction(AccessibilityNodeInfo.ACTION_FOCUS); boolean fresh = t.value.isEmpty() || t.name.toLowerCase(Locale.ROOT).matches(".*\\b(?:search|find|address|url)\\b.*"); Bundle b = new Bundle(); b.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, fresh ? text : t.value + (t.value.endsWith(" ") ? "" : " ") + text); return n.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, b); }
    boolean enter() { if (Build.VERSION.SDK_INT < 30) return false; AccessibilityNodeInfo r = getRootInActiveWindow(), n = r == null ? null : r.findFocus(AccessibilityNodeInfo.FOCUS_INPUT); return n != null && n.performAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.getId()); }
    /** Asks on the screen, over whatever is open. No answer in a minute means no. */
    boolean sure(String q) {
        CountDownLatch l = new CountDownLatch(1); boolean[] yes = {false}; show(q, Genie.LISTEN); main.post(() -> { if (bubble == null) { l.countDown(); return; } buttons.removeAllViews(); buttons.addView(chip("Yes", 0xFF9E78FF, () -> { yes[0] = true; l.countDown(); })); buttons.addView(chip("No", 0x40FFFFFF, l::countDown)); });
        long end = SystemClock.uptimeMillis() + 60_000; try { while (!stopped && SystemClock.uptimeMillis() < end) if (l.await(100, TimeUnit.MILLISECONDS)) break; } catch (InterruptedException e) { } show("OK\u2026", Genie.WORK); return yes[0];
    }
    private LinearLayout buttons;
    private TextView chip(String s, int color, Runnable f) { float d = getResources().getDisplayMetrics().density; TextView t = new TextView(this); t.setText(s); t.setTextColor(-1); t.setTextSize(15); t.setGravity(Gravity.CENTER); t.setMinWidth((int) (64 * d)); t.setPadding((int) (14 * d), (int) (12 * d), (int) (14 * d), (int) (12 * d)); GradientDrawable g = new GradientDrawable(); g.setColor(color); g.setCornerRadius(20 * d); t.setBackground(g); t.setOnClickListener(v -> f.run()); LinearLayout.LayoutParams l = new LinearLayout.LayoutParams(-2, -2); l.leftMargin = (int) (6 * d); t.setLayoutParams(l); return t; }

    /** The genie pops up over whatever is open. */
    void show(String text, int mood) { main.post(() -> {
        main.removeCallbacks(away); if (bubble == null) { float d = getResources().getDisplayMetrics().density; int p = (int) (14 * d); bubble = new LinearLayout(this); bubble.setGravity(Gravity.CENTER_VERTICAL); bubble.setPadding(p, p, p, p); GradientDrawable g = new GradientDrawable(); g.setColor(0xF5231B40); g.setCornerRadius(24 * d); g.setStroke((int) d, 0x40FFFFFF); bubble.setBackground(g); genie = new Genie(this); bubble.addView(genie, new LinearLayout.LayoutParams((int) (64 * d), (int) (72 * d)));
            words = new TextView(this); words.setTextColor(-1); words.setTextSize(16); words.setMaxLines(7); words.setPadding(p, 0, 0, 0); bubble.addView(words, new LinearLayout.LayoutParams(0, -2, 1)); buttons = new LinearLayout(this); bubble.addView(buttons); bubble.setOnClickListener(v -> { if (busy) return; hide(); startActivity(new Intent(this, Main.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); }); WindowManager.LayoutParams l = new WindowManager.LayoutParams(getResources().getDisplayMetrics().widthPixels - 2 * p, -2, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY, WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN, PixelFormat.TRANSLUCENT); l.gravity = Gravity.BOTTOM; l.y = (int) (56 * d); try { ((WindowManager) getSystemService(WINDOW_SERVICE)).addView(bubble, l); } catch (RuntimeException e) { bubble = null; return; } }
        words.setText(text); genie.mood(mood); buttons.removeAllViews(); if (busy && mood == Genie.WORK) buttons.addView(chip("Stop", 0xFFE0567A, () -> stopped = true)); if (mood != Genie.LISTEN && mood != Genie.WORK) main.postDelayed(away, 3500 + Math.min(8000, text.length() * 50L)); }); }
    void hide() { main.post(() -> { if (bubble != null) { try { ((WindowManager) getSystemService(WINDOW_SERVICE)).removeView(bubble); } catch (RuntimeException e) { } bubble = null; } }); }
}
