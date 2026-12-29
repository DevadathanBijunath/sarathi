using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Linq;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace Sarathi {
/// Light around the edge of the screen while it listens. It gets wider as you get louder, never takes a click, and stays off if you've turned animations off in Windows.
public static class Fx {
    static readonly Color[] Colors = { Color.FromArgb(140, 107, 224), Color.FromArgb(53, 201, 194), Color.FromArgb(247, 196, 61), Color.FromArgb(255, 111, 165) };
    public static volatile float Loud;   // how loud you are, 0 to 1
    static readonly List<Strip> strips = new List<Strip>(); static Timer timer; static DateTime born, ending; static float level;
    [DllImport("user32.dll")] static extern bool SystemParametersInfo(int a, int b, out bool on, int c);
    public static bool Calm { get { bool on; return SystemParametersInfo(0x1042, 0, out on, 0) && !on; } }
    /// Call it from the window's thread.
    public static void Glow(bool on) {
        if (!on) { if (timer != null && ending == DateTime.MaxValue) ending = DateTime.Now; return; } if (timer != null) { ending = DateTime.MaxValue; return; } if (Calm) return;
        var b = Screen.FromPoint(Cursor.Position).Bounds; int w = (int)(34 * Ui.K), all = 2 * (b.Width + b.Height); level = 0; born = DateTime.Now; ending = DateTime.MaxValue;
        strips.Add(new Strip(new Rectangle(b.X, b.Y, b.Width, w), 0, 0, all)); strips.Add(new Strip(new Rectangle(b.Right - w, b.Y, w, b.Height), 1, b.Width, all)); strips.Add(new Strip(new Rectangle(b.X, b.Bottom - w, b.Width, w), 2, b.Width + b.Height, all)); strips.Add(new Strip(new Rectangle(b.X, b.Y, w, b.Height), 3, 2 * b.Width + b.Height, all));
        foreach (var s in strips) s.Show(); timer = new Timer { Interval = 50 }; timer.Tick += delegate { Step(); }; timer.Start(); Step();
    }
    static void Step() {
        double t = (DateTime.Now - born).TotalSeconds; if (t > 40 && ending == DateTime.MaxValue) ending = DateTime.Now;   // never left on by accident
        double a = Math.Min(1, t / 0.25); if (ending != DateTime.MaxValue) a = Math.Max(0, 1 - (DateTime.Now - ending).TotalSeconds / 0.3); if (a <= 0 && t > 0.1) { timer.Dispose(); timer = null; foreach (var s in strips) s.Dispose(); strips.Clear(); return; }
        level += (Loud - level) * 0.35f; foreach (var s in strips) s.Paint(t, (float)a, level);
    }
    /// The colour at a place along the edge, 0 to 1.
    internal static Color At(double u) { u = (u - Math.Floor(u)) * Colors.Length; int i = (int)u; double f = u - i; Color a = Colors[i % Colors.Length], b = Colors[(i + 1) % Colors.Length]; return Color.FromArgb((int)(a.R + (b.R - a.R) * f), (int)(a.G + (b.G - a.G) * f), (int)(a.B + (b.B - a.B) * f)); }

    /// A see-through window that's always on top and never takes a click.
    public class Sheet : Form {
        [StructLayout(LayoutKind.Sequential)] struct P2 { public int X, Y; } [StructLayout(LayoutKind.Sequential, Pack = 1)] struct Blend { public byte Op, Flags, Alpha, Format; }
        [DllImport("user32.dll")] static extern bool UpdateLayeredWindow(IntPtr w, IntPtr dst, ref P2 pos, ref P2 size, IntPtr src, ref P2 from, int key, ref Blend b, int flags); [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr w); [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr w, IntPtr d);
        [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr d); [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr d); [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr d, IntPtr o); [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);
        public readonly Rectangle At;
        public Sheet(Rectangle r) { At = r; FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; TopMost = true; StartPosition = FormStartPosition.Manual; AutoScaleMode = AutoScaleMode.None; Bounds = r; Text = "Sarathi"; }
        protected override CreateParams CreateParams { get { var c = base.CreateParams; c.ExStyle |= 0x80000 | 0x20 | 0x80 | 0x08000000 | 8; return c; } } protected override bool ShowWithoutActivation { get { return true; } }
        public void Put(Bitmap b) { var at = At; IntPtr screen = GetDC(IntPtr.Zero), dc = CreateCompatibleDC(screen), h = b.GetHbitmap(Color.FromArgb(0)), old = SelectObject(dc, h); try { var pos = new P2 { X = at.X, Y = at.Y }; var size = new P2 { X = at.Width, Y = at.Height }; var from = new P2(); var bl = new Blend { Alpha = 255, Format = 1 }; UpdateLayeredWindow(Handle, screen, ref pos, ref size, dc, ref from, 0, ref bl, 2); } finally { SelectObject(dc, old); DeleteObject(h); DeleteDC(dc); ReleaseDC(IntPtr.Zero, screen); } }
    }
    /// One side of the screen.
    class Strip : Sheet {
        readonly int side, start, all; readonly Rectangle at;
        public Strip(Rectangle r, int side, int start, int all) : base(r) { at = r; this.side = side; this.start = start; this.all = all; }
        public void Paint(double t, float a, float level) {
            bool flat = side % 2 == 0; int len = flat ? at.Width : at.Height, deep = flat ? at.Height : at.Width; var see = new float[deep]; float soft = deep * (0.13f + 0.30f * level) * (1 + 0.12f * (float)Math.Sin(t * 3)); for (int i = 0; i < deep; i++) see[i] = a * (i < 3 ? 1 : 0.75f * (float)Math.Exp(-i / soft) * (1 - i / (float)deep));
            var px = new int[at.Width * at.Height]; for (int k = 0; k < len; k++) { int along = side < 2 ? start + k : start + len - 1 - k; Color c = At(along / (double)all * 2 + t * 0.3); for (int d = 0; d < deep; d++) { float v = see[d]; int x = flat ? k : side == 1 ? deep - 1 - d : d, y = flat ? (side == 0 ? d : deep - 1 - d) : k; px[y * at.Width + x] = (int)(v * 255) << 24 | (int)(c.R * v) << 16 | (int)(c.G * v) << 8 | (int)(c.B * v); } }
            using (var b = new Bitmap(at.Width, at.Height, PixelFormat.Format32bppPArgb)) { var l = b.LockBits(new Rectangle(0, 0, b.Width, b.Height), ImageLockMode.WriteOnly, b.PixelFormat); Marshal.Copy(px, 0, l.Scan0, px.Length); b.UnlockBits(l);
                Put(b); }
        }
    }
}
}
