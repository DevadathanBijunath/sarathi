package sarathi.phone;

import android.content.Context;
import android.graphics.*;
import android.os.*;
import android.provider.Settings;
import android.view.*;

/** The showy part: light around the edge of the screen while it listens, and the genie flying off to your other device and back.
 *  It's drawn over everything, never takes a touch, and does nothing if you've turned animations off. */
final class Fx extends View {
    private static final int GLOW = 0, OUT = 1, IN = 2; private static final long FLY = 950; private static final Handler main = new Handler(Looper.getMainLooper()); private static Fx on;
    private static final int[] COLORS = {0xFF8C6BE0, 0xFF35C9C2, 0xFFF7C43D, 0xFFFF6FA5, 0xFF8C6BE0};
    private int mode; private final long born = SystemClock.uptimeMillis(); private long ending; private float want, level; private final Paint p = new Paint(Paint.ANTI_ALIAS_FLAG); private final RectF r = new RectF(); private final Matrix turn = new Matrix(); private SweepGradient sweep;
    private Fx(Context c, int mode) { super(c); this.mode = mode; }

    private static void start(int mode) { main.post(() -> {
        Hands h = Hands.it; if (h == null || Settings.Global.getFloat(h.getContentResolver(), Settings.Global.ANIMATOR_DURATION_SCALE, 1) == 0 || !h.getSystemService(PowerManager.class).isInteractive()) return; drop(on); Fx f = new Fx(h, mode);
        WindowManager.LayoutParams l = new WindowManager.LayoutParams(-1, -1, WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY, WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE | WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED, PixelFormat.TRANSLUCENT); l.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
        try { ((WindowManager) h.getSystemService(Context.WINDOW_SERVICE)).addView(f, l); on = f; } catch (RuntimeException e) { } if (mode != GLOW) main.postDelayed(() -> drop(f), FLY + 80); else main.postDelayed(() -> drop(f), 30_000); }); }
    private static void drop(Fx f) { if (f == null) return; if (on == f) on = null; try { ((WindowManager) f.getContext().getSystemService(Context.WINDOW_SERVICE)).removeView(f); } catch (RuntimeException e) { } }
    /** Light around the edge while it listens. */
    static void glow() { start(GLOW); }
    /** How loud you are, from the phone's speech recognition. */
    static void loud(float db) { Fx f = on; if (f != null) f.want = Math.max(0, Math.min(1, (db + 2) / 12)); }
    static void dark() { main.post(() -> { Fx f = on; if (f != null && f.mode == GLOW && f.ending == 0) { f.ending = SystemClock.uptimeMillis(); main.postDelayed(() -> drop(f), 350); } }); }
    static void leave() { start(OUT); } static void arrive() { start(IN); }

    private static float ease(float u) { return u * u * (3 - 2 * u); }
    @Override protected void onDraw(Canvas c) { long now = SystemClock.uptimeMillis(); float t = (now - born) / 1000f; if (mode == GLOW) edge(c, t, ending == 0 ? Math.min(1, t / .3f) : Math.max(0, 1 - (now - ending) / 300f)); else fly(c, Math.min(1, (now - born) / (float) FLY)); postInvalidateOnAnimation(); }
    private void edge(Canvas c, float t, float a) {
        float d = getResources().getDisplayMetrics().density, w = getWidth(), h = getHeight(); level += (want - level) * .18f; if (sweep == null) sweep = new SweepGradient(w / 2, h / 2, COLORS, null); turn.setRotate(t * 110, w / 2, h / 2); sweep.setLocalMatrix(turn); p.setShader(sweep); p.setStyle(Paint.Style.STROKE);
        float fat = (1 + .12f * (float) Math.sin(t * 3)) * (.55f + level); float[] size = {46, 30, 17, 8, 3}; int[] see = {22, 34, 60, 120, 255}; for (int i = 0; i < size.length; i++) { p.setStrokeWidth(size[i] * d * (i < 4 ? fat : 1)); p.setAlpha((int) (see[i] * a)); r.set(0, 0, w, h); c.drawRoundRect(r, 30 * d, 30 * d, p); } p.setShader(null);
    }
    private void fly(Canvas c, float u) {
        float d = getResources().getDisplayMetrics().density, w = getWidth(), h = getHeight(), k = mode == OUT ? u : 1 - u; p.setStyle(Paint.Style.FILL);
        for (int i = 34; i > 0; i--) { float back = k - i * .013f * (mode == OUT ? 1 : -1); if (back < 0 || back > 1) continue; float[] q = at(back, w, h), f = {(float) Math.sin(i * 12.9 + 3) * i * .8f * d, (float) Math.cos(i * 7.3) * i * .8f * d}; p.setColor(COLORS[i % 4]); p.setAlpha((int) (210 * (1 - i / 36f))); float s = (i % 3 == 0 ? 3.4f : 2) * d * (1 - i / 60f); c.save(); c.translate(q[0] + f[0], q[1] + f[1]); c.rotate(45); c.drawRect(-s, -s, s, s, p); c.restore(); }
        float puff = mode == OUT ? u / .5f : (u - .62f) / .38f; if (puff > 0 && puff < 1) { float[] q = at(0, w, h); for (int i = 0; i < 12; i++) { double g = i * Math.PI / 6 + i % 2 * .3; float o = (26 + 84 * ease(puff)) * d * (i % 2 == 0 ? 1 : .72f); p.setColor(i % 3 == 0 ? 0xFFC3B2EF : 0xFFE9E1FF); p.setAlpha((int) (150 * (1 - puff))); c.drawCircle(q[0] + (float) Math.cos(g) * o, q[1] + (float) Math.sin(g) * o * .7f, (20 - 9 * puff) * d, p); } }
        float[] q = at(k, w, h); float s = (6.2f - 4.4f * ease(k)) * d, spin = (float) Math.sin(k * Math.PI) * 26; if (k >= 1) return; c.save(); c.translate(q[0], q[1]); c.rotate(spin); p.setAlpha(255); Genie.paint((x, y, a, b, col) -> { p.setColor(col); c.drawRect((float) (x - 8) * s, (float) (y - 8) * s, (float) (x + a - 8) * s + .5f, (float) (y + b - 8) * s + .5f, p); }, SystemClock.uptimeMillis() / 1000.0, Genie.HAPPY); c.restore();
    }
    /** From the bottom of the screen, round a curve, and out past the top corner. */
    private static float[] at(float k, float w, float h) { k = k * k * (1.6f - .6f * k); float a = (1 - k) * (1 - k), b = 2 * k * (1 - k), e = k * k; return new float[]{a * w * .5f + b * w * .02f + e * w * 1.12f, a * h * .74f + b * h * .42f + e * h * -.08f}; }
}
