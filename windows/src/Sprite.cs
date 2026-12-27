using System;
using System.Collections.Generic;
using System.Drawing;

namespace Sarathi {
public enum Mood { Stand, Walk, Work, Sleep, Happy, Alert, Held, Dance, Juggle, Trip }

/// Sarathi, a small genie with a turban and a wispy tail, as rectangles on a 16 x 16 grid.
/// The same drawing as app/Sprite.swift on the Mac.
public static class Sprite {
    public static readonly string[] Outfits = { "auto", "none", "santa", "party", "wizard", "crown", "cap", "shades", "scarf" };
    public static readonly Color[] Palette = { C(139,108,224), C(92,156,219), C(115,179,120), C(228,125,170), C(230,173,77), C(84,176,176) };
    static readonly Color Ink = C(36,28,31), Cloth = C(255,237,178), Gold = C(247,196,61), Red = C(204,41,46), White = C(245,245,245), Shade = Color.FromArgb(41, 0, 0, 0);
    static Color C(int r, int g, int b) { return Color.FromArgb(r, g, b); }

    public static string Worn(string o) {
        if (o != "auto") return o;
        var d = DateTime.Now;
        if ((d.Month == 12 && d.Day == 31) || (d.Month == 1 && d.Day == 1)) return "party";
        if (d.Month == 12) return "santa"; if (d.Month <= 2) return "scarf"; if (d.Month == 10 && d.Day >= 20) return "wizard"; if (d.Month >= 4 && d.Month <= 6) return "shades";
        return "none";
    }

    public static void Draw(Graphics g, float ox, float oy, float s, Mood mood, double t, int dir, Color color, string outfit, bool headphones) {
        var brushes = new Dictionary<Color, SolidBrush>();
        int step = (int)(t * 8 % 100000);
        double sway = mood == Mood.Dance ? (step / 2 % 2 == 0 ? -1 : 1) : 0;
        Action<double, double, double, double, Color> add = (x, y, wd, ht, c) => {
            SolidBrush br; if (!brushes.TryGetValue(c, out br)) brushes[c] = br = new SolidBrush(c);
            float x0 = (float)Math.Round(ox + (x + sway) * s), y0 = (float)Math.Round(oy + y * s), x1 = (float)Math.Round(ox + (x + sway + wd) * s), y1 = (float)Math.Round(oy + (y + ht) * s);
            g.FillRectangle(br, x0, y0, Math.Max(1, x1 - x0), Math.Max(1, y1 - y0));
        };
        double b = Math.Sin(t * 2.6) * 0.5 - 0.5, leftY = 9.4, rightY = 9.4; bool leftUp = false, rightUp = false;   // it floats
        switch (mood) {
            case Mood.Happy: b = -Math.Abs(Math.Sin(t * 6)) * 1.5; leftUp = rightUp = true; leftY = rightY = 8.6; break;
            case Mood.Held: leftUp = rightUp = true; leftY = rightY = 8.6; break;
            case Mood.Alert: b = -Math.Abs(Math.Sin(t * 7)) * 1.2; rightUp = true; rightY = step % 2 == 0 ? 8 : 8.7; break;
            case Mood.Sleep: b = Math.Sin(t * 1.6) > 0 ? 3.4 : 3.1; break;
            case Mood.Work: b = 0; leftY = step % 2 == 0 ? 9 : 9.5; rightY = step % 2 == 0 ? 9.5 : 9; break;
            case Mood.Dance: b = step % 2 == 0 ? 0 : -1; leftUp = step / 2 % 2 == 0; rightUp = !leftUp; leftY = leftUp ? 8.4 : 9.4; rightY = rightUp ? 8.4 : 9.4; break;
            case Mood.Juggle: b = 0; leftUp = rightUp = true; leftY = step % 4 < 2 ? 8.4 : 9; rightY = step % 4 < 2 ? 9 : 8.4;
                for (int i = 0; i < 3; i++) { double v = t * 0.9 + i / 3.0, f = v - Math.Floor(v); bool there = (long)Math.Floor(v) % 2 == 0; add(there ? 1.6 + 11.4 * f : 13 - 11.4 * f, 5.5 - 30 * f * (1 - f), 1.5, 1.5, Palette[(i * 2 + 1) % 6]); } break;
            case Mood.Trip: b = 0.6; break;
        }
        double look = mood == Mood.Walk ? dir * 0.8 : 0; bool napping = mood == Mood.Sleep, dizzy = mood == Mood.Trip, wide = dizzy, joyful = mood == Mood.Happy || mood == Mood.Dance || mood == Mood.Juggle, closed = napping || t % 3.7 < 0.14, hat = Array.IndexOf(new[] { "santa", "party", "wizard", "crown", "cap" }, outfit) >= 0;
        Color skin = C(color.R + (255 - color.R) * 48 / 100, color.G + (255 - color.G) * 48 / 100, color.B + (255 - color.B) * 48 / 100), dark = C(184, 133, 31), teal = C(26, 158, 153), blush = C(255, 133, 158);
        // a wispy tail instead of legs, or the lamp while napping
        double w = Math.Sin(t * 3) * 0.5;
        if (napping) {
            add(5.4, 15 , 5.2, 0.7, dark); add(3.6, 12.6, 8.8, 2.4, Gold); add(12, 12.2, 2, 1.2, Gold); add(13.6, 11.5, 1.3, 1, Gold);
            add(1.7, 12.6, 1.9, 0.6, Gold); add(1.7, 13.2, 0.6, 1.2, Gold); add(2.3, 14.2, 1.3, 0.6, Gold); add(4.4, 13, 3, 0.5, Cloth);
        } else {
            add(5.2, 12 + b, 5.6, 1, skin); add(6 + w * 0.3, 13 + b, 4, 0.9, skin); add(7 + w * 0.6, 13.9 + b, 2.4, 0.8, skin);
            add(8 + w, 14.7 + b, 2, 0.7, skin); add(9.8 + w, 14 + b, 0.8, 0.9, skin);
            add(4.6, 9.4 + b, 6.8, 2.2, skin); add(4.6, 9.4 + b, 1.9, 2.2, color); add(9.5, 9.4 + b, 1.9, 2.2, color); add(4.4, 11.4 + b, 7.2, 0.9, Gold); add(7.4, 11.4 + b, 1.2, 0.9, Red);
        }
        // a big round head with gold earrings
        add(4.4, 4.4 + b, 7.2, 0.7, skin); add(3.6, 5 + b, 8.8, 4, skin); add(4.4, 9 + b, 7.2, 0.6, skin);
        add(2.9, 6.6 + b, 0.7, 1.4, skin); add(12.4, 6.6 + b, 0.7, 1.4, skin); add(2.9, 8 + b, 0.7, 0.7, Gold); add(12.4, 8 + b, 0.7, 0.7, Gold);
        // turban with a jewel and a feather; a hat takes its place
        if (!hat) {
            add(8.7 + w * 0.4, -0.6 + b, 1, 2.2, teal); add(9.2 + w * 0.6, -1.3 + b, 1.3, 1.4, teal); add(9.5 + w * 0.6, -1 + b, 0.6, 0.6, Gold);
            add(5.4, 1.2 + b, 5.2, 0.9, color); add(4, 2 + b, 8, 1.3, color); add(3.2, 3.2 + b, 9.6, 1.6, color);
            add(4.6, 2.5 + b, 2.6, 0.5, Shade); add(9, 2.5 + b, 2.4, 0.5, Shade); add(3.6, 3.9 + b, 2.8, 0.5, Shade); add(9.6, 3.9 + b, 2.8, 0.5, Shade);
            add(7.2, 2.6 + b, 1.6, 1.6, Gold); add(7.65, 3.05 + b, 0.7, 0.7, Red);
        }
        // arms with gold cuffs
        if (!napping) {
            foreach (bool left in new[] { true, false }) {
                double x = left ? 3.1 : 11.6, y = (left ? leftY : rightY) + b; bool up = left ? leftUp : rightUp;
                if (wide) { add(left ? 2 : 11.6, 10 + b, 2.4, 1.2, skin); add(left ? 1.4 : 14, 9.9 + b, 0.6, 1.4, Gold); add(left ? 0.4 : 14.6, 10 + b, 1, 1.2, skin); }
                else { add(x, y, 1.3, 1.6, skin); add(x - 0.1, up ? y - 0.6 : y + 1.6, 1.5, 0.6, Gold); add(x, up ? y - 1.6 : y + 2.2, 1.3, 1, skin); }
            }
        }
        // big eyes, pink cheeks and a small smile
        foreach (double x in new[] { 5.1 + look, 9.5 + look }) {
            if (closed) { add(x, 7.2 + b, 1.4, 0.4, Ink); }
            else if (dizzy) { add(x, 6.4 + b, 0.5, 0.5, Ink); add(x + 0.9, 6.4 + b, 0.5, 0.5, Ink); add(x + 0.45, 6.85 + b, 0.5, 0.5, Ink); add(x, 7.3 + b, 0.5, 0.5, Ink); add(x + 0.9, 7.3 + b, 0.5, 0.5, Ink); }
            else if (joyful) { add(x, 6.8 + b, 0.5, 0.8, Ink); add(x + 0.45, 6.4 + b, 0.55, 0.5, Ink); add(x + 0.95, 6.8 + b, 0.5, 0.8, Ink); }
            else { add(x, 6 + b, 1.4, 1.9, Ink); add(x + 0.2, 6.2 + b, 0.6, 0.6, White); add(x + 0.8, 7.2 + b, 0.35, 0.35, White); }
        }
        add(4 + look * 0.6, 8 + b, 1.2, 0.6, blush); add(10.8 + look * 0.6, 8 + b, 1.2, 0.6, blush);
        add(7.1 + look, 8.3 + b, 1.8, 0.4, Ink); add(6.8 + look, 8 + b, 0.4, 0.4, Ink); add(8.8 + look, 8 + b, 0.4, 0.4, Ink);
        // two sparkles that come and go
        if (Math.Sin(t * 2) > 0.3) { add(1, 3, 0.4, 1.2, Gold); add(0.6, 3.4, 1.2, 0.4, Gold); }
        if (Math.Sin(t * 2 + 2.4) > 0.3) { add(14.2, 6, 0.4, 1.2, Gold); add(13.8, 6.4, 1.2, 0.4, Gold); }
        Color navy = C(61, 61, 140), pink = C(237, 89, 153), blue = C(56, 115, 204), grey = C(153, 153, 153);
        switch (outfit) {
            case "santa": add(4, 3 + b, 8, 2, Red); add(5.2, 1.6 + b, 6.4, 1.6, Red); add(7, 0.4 + b, 5, 1.4, Red); add(11.6, 0.6 + b, 1.9, 1.9, White); add(3.4, 4.5 + b, 9.2, 1.4, White); break;
            case "party": add(5, 3.8 + b, 6, 1.4, pink); add(5.8, 2.4 + b, 4.4, 1.5, Gold); add(6.6, 1 + b, 2.8, 1.5, pink); add(7.4, -0.4 + b, 1.2, 1.5, Gold); break;
            case "wizard": add(2.4, 4.4 + b, 11.2, 1, navy); add(4.4, 2.8 + b, 7.2, 1.7, navy); add(5.6, 1.2 + b, 5, 1.7, navy); add(7, -0.4 + b, 3.6, 1.7, navy); add(6.2, 3 + b, 1, 1, Gold); add(8.8, 1.7 + b, 0.8, 0.8, Gold); break;
            case "crown": add(4, 3.4 + b, 8, 1.9, Gold); add(4, 1.9 + b, 1.5, 1.6, Gold); add(7.25, 1.5 + b, 1.5, 2, Gold); add(10.5, 1.9 + b, 1.5, 1.6, Gold); add(7.5, 3.9 + b, 1, 1, Red); add(5, 3.9 + b, 0.8, 0.8, blue); add(10.2, 3.9 + b, 0.8, 0.8, blue); break;
            case "cap": add(4.4, 2.8 + b, 7.2, 2.4, blue); add(look < 0 ? 0.8 : 11, 4.3 + b, 4.2, 0.9, blue); add(7.4, 2.2 + b, 1.2, 0.7, White); break;
            case "shades": add(3.4, 6.1 + b, 9.2, 0.6, Ink); add(4.5 + look, 6.1 + b, 3, 1.9, Ink); add(8.6 + look, 6.1 + b, 3, 1.9, Ink); add(5 + look, 6.5 + b, 0.7, 0.5, grey); add(9.1 + look, 6.5 + b, 0.7, 0.5, grey); break;
            case "scarf": add(3.9, 9.2 + b, 8.2, 1.2, Red); add(9.2, 10.2 + b, 1.7, 2, Red); add(9.2, 11.6 + b, 1.7, 0.4, White); add(5.4, 9.2 + b, 0.6, 1.2, White); add(8, 9.2 + b, 0.6, 1.2, White); break;
        }
        if (headphones) { Color d = C(56, 56, 56), m = C(140, 140, 140); add(2.2, 5.8 + b, 1.5, 3, d); add(12.3, 5.8 + b, 1.5, 3, d); add(1.8, 6.4 + b, 0.6, 1.8, m); add(13.6, 6.4 + b, 0.6, 1.8, m); }
        if (mood == Mood.Work) { add(4, 10.4, 8, 3.2, C(204, 204, 204)); add(3.4, 13.6, 9.2, 0.6, C(158, 158, 158)); add(7.5, 11.6, 1, 0.9, White); }
        foreach (var x in brushes.Values) x.Dispose();
        // little marks that float up from the head
        string[] marks = mood == Mood.Sleep ? new[] { "z", "z" } : mood == Mood.Happy ? new[] { "\u2665", "\u2665" } : mood == Mood.Alert ? new[] { "!" } : mood == Mood.Dance ? new[] { "\u266A", "\u266B" } : new string[0];
        if (marks.Length > 0) using (var f = new Font("Segoe UI Symbol", Math.Max(6, s * 2.6f), FontStyle.Bold, GraphicsUnit.Pixel)) for (int i = 0; i < marks.Length; i++) {
            double v = t * 0.45 + (double)i / marks.Length, k = v - Math.Floor(v);
            using (var br = new SolidBrush(Color.FromArgb((int)(Math.Sin(k * Math.PI) * 215), mood == Mood.Happy ? C(255, 80, 120) : mood == Mood.Alert ? C(255, 140, 0) : C(130, 130, 140)))) g.DrawString(marks[i], f, br, ox + s * (float)(12 + Math.Sin(k * 5 + i) * 1.2 + i * 1.5), oy + s * (float)(1 - k * 4));
        }
    }
}
}
