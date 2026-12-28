package sarathi.phone;

import android.content.Context;
import android.graphics.*;
import android.os.SystemClock;
import android.view.View;

/** Sarathi's genie, drawn from the same little rectangles as on the computers. */
public class Genie extends View {
    static final int STAND = 0, LISTEN = 1, WORK = 2, HAPPY = 3; private int mood; private long since; private final Paint p = new Paint();
    static final int COLOR = 0xFF8C6BE0, SKIN = 0xFFC3B2EF, INK = 0xFF241C1F, GOLD = 0xFFF7C43D, RED = 0xFFDB3852, TEAL = 0xFF1A9E99, BLUSH = 0xFFFF859E;
    Genie(Context c) { super(c); }
    void mood(int m) { mood = m; since = SystemClock.uptimeMillis(); invalidate(); }
    private interface Add { void r(double x, double y, double w, double h, int c); }
    @Override protected void onDraw(Canvas c) {
        double t = SystemClock.uptimeMillis() / 1000.0; if (mood == HAPPY && SystemClock.uptimeMillis() - since > 1800) mood = STAND; float s = Math.min(getWidth() / 16f, getHeight() / 18f), ox = (getWidth() - 16 * s) / 2, oy = (getHeight() - 18 * s) / 2 + 1.8f * s;
        paint((x, y, w, h, col) -> { p.setColor(col); c.drawRect((float) (ox + x * s), (float) (oy + y * s), (float) (ox + (x + w) * s + .3), (float) (oy + (y + h) * s + .3), p); }, t, mood); if (isShown()) postInvalidateDelayed(33);
    }
    private static void paint(Add a, double t, int mood) {
        double b = Math.sin(t * 2.6) * .5 - .5, ly = 9.4, ry = 9.4; boolean lu = false, ru = false; int step = (int) (t * 8);
        if (mood == HAPPY) { b = -Math.abs(Math.sin(t * 6)) * 1.5; lu = ru = true; ly = ry = 8.6; } if (mood == LISTEN) { ru = true; ry = 8.4; } if (mood == WORK) { ly = step % 2 == 0 ? 9 : 9.5; ry = step % 2 == 0 ? 9.5 : 9; }
        double w = Math.sin(t * 3) * .5; a.r(5.2, 12 + b, 5.6, 1, SKIN); a.r(6 + w * .3, 13 + b, 4, .9, SKIN); a.r(7 + w * .6, 13.9 + b, 2.4, .8, SKIN); a.r(8 + w, 14.7 + b, 2, .7, SKIN); a.r(9.8 + w, 14 + b, .8, .9, SKIN);
        a.r(4.6, 9.4 + b, 6.8, 2.2, SKIN); a.r(4.6, 9.4 + b, 1.9, 2.2, COLOR); a.r(9.5, 9.4 + b, 1.9, 2.2, COLOR); a.r(4.4, 11.4 + b, 7.2, .9, GOLD); a.r(7.4, 11.4 + b, 1.2, .9, RED);
        a.r(4.4, 4.4 + b, 7.2, .7, SKIN); a.r(3.6, 5 + b, 8.8, 4, SKIN); a.r(4.4, 9 + b, 7.2, .6, SKIN); a.r(2.9, 6.6 + b, .7, 1.4, SKIN); a.r(12.4, 6.6 + b, .7, 1.4, SKIN); a.r(2.9, 8 + b, .7, .7, GOLD); a.r(12.4, 8 + b, .7, .7, GOLD);
        a.r(8.7 + w * .4, -.6 + b, 1, 2.2, TEAL); a.r(9.2 + w * .6, -1.3 + b, 1.3, 1.4, TEAL); a.r(9.5 + w * .6, -1 + b, .6, .6, GOLD); a.r(5.4, 1.2 + b, 5.2, .9, COLOR); a.r(4, 2 + b, 8, 1.3, COLOR); a.r(3.2, 3.2 + b, 9.6, 1.6, COLOR);
        int sh = 0x29000000; a.r(4.6, 2.5 + b, 2.6, .5, sh); a.r(9, 2.5 + b, 2.4, .5, sh); a.r(3.6, 3.9 + b, 2.8, .5, sh); a.r(9.6, 3.9 + b, 2.8, .5, sh); a.r(7.2, 2.6 + b, 1.6, 1.6, GOLD); a.r(7.65, 3.05 + b, .7, .7, RED);
        for (int k = 0; k < 2; k++) { double x = k == 0 ? 3.1 : 11.6, y = (k == 0 ? ly : ry) + b; boolean up = k == 0 ? lu : ru; a.r(x, y, 1.3, 1.6, SKIN); a.r(x - .1, up ? y - .6 : y + 1.6, 1.5, .6, GOLD); a.r(x, up ? y - 1.6 : y + 2.2, 1.3, 1, SKIN); }
        boolean closed = t % 3.7 < .14; for (double x : new double[]{5.1, 9.5}) { if (closed) a.r(x, 7.2 + b, 1.4, .4, INK); else if (mood == HAPPY) { a.r(x, 6.8 + b, .5, .8, INK); a.r(x + .45, 6.4 + b, .55, .5, INK); a.r(x + .95, 6.8 + b, .5, .8, INK); } else { a.r(x, 6 + b, 1.4, 1.9, INK); a.r(x + .2, 6.2 + b, .6, .6, -1); a.r(x + .8, 7.2 + b, .35, .35, -1); } }
        a.r(4, 8 + b, 1.2, .6, BLUSH); a.r(10.8, 8 + b, 1.2, .6, BLUSH); a.r(7.1, 8.3 + b, 1.8, .4, INK); a.r(6.8, 8 + b, .4, .4, INK); a.r(8.8, 8 + b, .4, .4, INK);
        if (Math.sin(t * 2) > .3) { a.r(1, 3, .4, 1.2, GOLD); a.r(.6, 3.4, 1.2, .4, GOLD); } if (Math.sin(t * 2 + 2.4) > .3) { a.r(14.2, 6, .4, 1.2, GOLD); a.r(13.8, 6.4, 1.2, .4, GOLD); }
    }
}
