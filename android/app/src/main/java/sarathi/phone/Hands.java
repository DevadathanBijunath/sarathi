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
    @Override protected void onServiceConnected() { it = this; } @Override public boolean onUnbind(Intent i) { it = null; return false; } @Override public void onDestroy() { it = null; } @Override public void onAccessibilityEvent(AccessibilityEvent e) { } @Override public void onInterrupt() { }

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

    /** The genie pops up over whatever is open. */
    void show(String text, int mood) { main.post(() -> {
        main.removeCallbacks(away); if (bubble == null) { float d = getResources().getDisplayMetrics().density; int p = (int) (14 * d); bubble = new LinearLayout(this); bubble.setGravity(Gravity.CENTER_VERTICAL); bubble.setPadding(p, p, p, p); GradientDrawable g = new GradientDrawable(); g.setColor(0xF5231B40); g.setCornerRadius(24 * d); g.setStroke((int) d, 0x40FFFFFF); bubble.setBackground(g); genie = new Genie(this); bubble.addView(genie, new LinearLayout.LayoutParams((int) (64 * d), (int) (72 * d)));
            words = new TextView(this); words.setTextColor(-1); words.setTextSize(16); words.setMaxLines(7); words.setPadding(p, 0, 0, 0); bubble.addView(words, new LinearLayout.LayoutParams(0, -2, 1)); bubble.setOnClickListener(v -> { hide(); startActivity(new Intent(this, Main.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); }); WindowManager.LayoutParams l = new WindowManager.LayoutParams(getResources().getDisplayMetrics().widthPixels - 2 * p, -2, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY, WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN, PixelFormat.TRANSLUCENT); l.gravity = Gravity.BOTTOM; l.y = (int) (56 * d); try { ((WindowManager) getSystemService(WINDOW_SERVICE)).addView(bubble, l); } catch (RuntimeException e) { bubble = null; return; } }
        words.setText(text); genie.mood(mood); if (mood != Genie.LISTEN && mood != Genie.WORK) main.postDelayed(away, 3500 + Math.min(8000, text.length() * 50L)); }); }
    void hide() { main.post(() -> { if (bubble != null) { try { ((WindowManager) getSystemService(WINDOW_SERVICE)).removeView(bubble); } catch (RuntimeException e) { } bubble = null; } }); }
}
