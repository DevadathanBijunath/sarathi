using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace Sarathi {
/// The genie on the desktop. Click opens the window, dragging picks it up.
public class Pet : Form {
    [StructLayout(LayoutKind.Sequential)] struct P2 { public int X, Y; public P2(int x, int y) { X = x; Y = y; } }
    [StructLayout(LayoutKind.Sequential, Pack = 1)] struct Blend { public byte Op, Flags, Alpha, Format; }
    [StructLayout(LayoutKind.Sequential)] struct Rect { public int L, T, R, B; }
    [DllImport("user32.dll")] static extern bool UpdateLayeredWindow(IntPtr w, IntPtr dst, ref P2 pos, ref P2 size, IntPtr src, ref P2 from, int key, ref Blend b, int flags);
    [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr w); [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr w, IntPtr d);
    [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr d); [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr d);
    [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr d, IntPtr o); [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr o);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr w, out Rect r); [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr w, System.Text.StringBuilder s, int n);

    readonly Life life; readonly float K; readonly Timer timer = new Timer(); readonly Random rnd = new Random();
    public Mood Mood = Mood.Stand; int dir = 1; double x, y, vx, vy, target; DateTime until = DateTime.Now, last = DateTime.Now, calm = DateTime.MinValue, chase = DateTime.MinValue, bubbleEnds, lastUse = DateTime.Now, checkedFull = DateTime.MinValue;
    DateTime? moodEnds; string bubble; bool held, dragged, covered; Point grab, start; Point lastMouse; double throwX, throwY; DateTime lastMove;
    public Action Clicked = () => { }; public Func<bool> WindowOpen = () => false; public bool Thinking;
    static readonly DateTime Zero = DateTime.Today;

    /// Nobody can see the genie or should be able to talk to it while the computer is locked, so both rest until it's unlocked.
    public static volatile bool Locked;
    public Pet(Life l, ContextMenuStrip menu, float k) {
        life = l; K = k; FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; StartPosition = FormStartPosition.Manual; TopMost = true; Text = "Sarathi"; ContextMenuStrip = menu; AutoScaleMode = AutoScaleMode.None;
        ClientSize = new Size((int)(240 * K), (int)(170 * K)); var a = Area; x = a.Left + a.Width * 0.6; y = Floor - 200 * K; timer.Interval = 33; timer.Tick += delegate { Step(); };
        menu.Opening += delegate { Stay(); };
    }
    protected override CreateParams CreateParams { get { var c = base.CreateParams; c.ExStyle |= 0x80000 | 0x80 | 0x08000000 | 8; return c; } }   // see-through, no taskbar button, never takes the keyboard
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override void OnShown(EventArgs e) { base.OnShown(e); timer.Start(); }
    float Px { get { return K * (life.S.Size == 0 ? 3f : life.S.Size == 2 ? 5f : 4f); } }
    Rectangle Area { get { return Screen.FromPoint(new Point((int)x + Width / 2, (int)y + Height / 2)).WorkingArea; } }
    double Floor { get { return Area.Bottom - Height; } }

    public void Say(string s, Mood m) { if (!Visible) return; bubble = s; bubbleEnds = DateTime.Now.AddSeconds(m == Mood.Alert ? 15 : 7); if (!held) Act(m, m == Mood.Alert || m == Mood.Dance ? 6 : 2.5); }
    /// A quiet note about what it's doing, without changing its mood.
    public void Tell(string s) { if (!Visible) return; bubble = s; bubbleEnds = DateTime.Now.AddSeconds(20); }
    public void Trick(string n) { if (held) return; if (n == "chase") { moodEnds = null; calm = DateTime.MinValue; chase = DateTime.Now.AddSeconds(20); } else Act(n == "juggle" ? Mood.Juggle : n == "trip" ? Mood.Trip : Mood.Dance, 6); }
    void Act(Mood m, double s) { Mood = m; moodEnds = DateTime.Now.AddSeconds(s); }
    void Set(Mood m, double s) { Mood = m; until = DateTime.Now.AddSeconds(s); }
    /// Pressed: stop at once and stay put for a minute. It also stays while its window is open.
    public void Stay() { calm = DateTime.Now.AddSeconds(60); chase = DateTime.MinValue; lastUse = DateTime.Now; if (!held && (Mood == Mood.Walk || Mood == Mood.Sleep)) Set(Mood.Stand, 3); }
    public bool Calm { get { return DateTime.Now < calm || !life.S.Walks || WindowOpen(); } }
    public void WalkNow() { calm = DateTime.MinValue; Walk(); }
    void Walk() { var a = Area; target = a.Left + rnd.NextDouble() * Math.Max(1, a.Width - Width); dir = target > x ? 1 : -1; Set(Mood.Walk, 14); }
    void Next() {
        if (life.Focusing) { Set(Mood.Work, 30); return; }
        if ((DateTime.Now - lastUse).TotalSeconds > 240 && Mood != Mood.Sleep && rnd.Next(2) == 0) Set(Mood.Sleep, rnd.Next(40, 90));
        else if (Calm || Mood == Mood.Walk) Set(Mood.Stand, rnd.Next(2, 7));
        else if (rnd.Next(9) == 0) Act(Mood.Juggle, 6); else Walk();
    }

    public void Step() {
        var now = DateTime.Now; double dt = Math.Min(0.1, (now - last).TotalSeconds); last = now; bool moving = false;
        if ((now - checkedFull).TotalSeconds > 1) { checkedFull = now; covered = Locked || flight == null && FullScreen(); }
        if (covered) { timer.Interval = 500; if (Opacity0 != true) { Opacity0 = true; Paint0(true); } return; } Opacity0 = false;
        if (bubble != null && now > bubbleEnds) bubble = null;
        if (held) moving = true;
        else if (flight != null) { moving = true; double k = 1 - Math.Pow(0.0002, dt); if (Math.Abs(flight.Value.X - x) > 3) dir = flight.Value.X > x ? 1 : -1; x += (flight.Value.X - x) * k; y += (flight.Value.Y - y) * k; }
        else if (y < Floor - 1 || vy < 0) { moving = true; vy += 1500 * K * dt; x += vx * dt; y += vy * dt; var a = Area; if (x < a.Left || x > a.Right - Width) vx = -vx * 0.6; if (y >= Floor) { y = Floor; if (vy > 260 * K) { vy = -vy * 0.35; vx *= 0.5; } else { vx = vy = 0; Set(Mood.Stand, 1); } } Clamp(); }
        else {
            y = Floor;
            if (moodEnds != null) { if (now > moodEnds) { moodEnds = null; Set(Mood.Stand, 0.5); } }
            else if (now < chase) { moving = true; double gap = Cursor.Position.X - (x + Width / 2.0); if (Math.Abs(gap) > 26 * K) { dir = gap > 0 ? 1 : -1; Mood = Mood.Walk; x += dir * Math.Min(190 * K, Math.Abs(gap) * 3 + 40) * dt; } else Mood = Mood.Happy; Clamp(); }
            else if (Thinking) Mood = Mood.Work;
            else if (Mood == Mood.Walk && Calm) Set(Mood.Stand, 3);
            else if (Mood == Mood.Walk) { moving = true; x += dir * 46 * K * dt; if ((target - x) * dir <= 0 || now > until) Next(); }
            else if (now > until) Next();
        }
        if ((now - burst).TotalSeconds < 1.2) moving = true; timer.Interval = moving ? 33 : 110; Paint0(false);
    }
    bool Opacity0;
    void Clamp() { var v = SystemInformation.VirtualScreen; x = Math.Max(v.Left, Math.Min(v.Right - Width, x)); }
    /// Stays out of the way of films and games.
    static bool FullScreen() {
        var w = Pc.GetForegroundWindow(); if (w == IntPtr.Zero) return false; var c = new System.Text.StringBuilder(60); GetClassName(w, c, 60); string n = c.ToString(); if (n == "Progman" || n == "WorkerW" || n == "Shell_TrayWnd") return false;
        Rect r; if (!GetWindowRect(w, out r)) return false; var s = Screen.FromHandle(w).Bounds; return r.L <= s.Left && r.T <= s.Top && r.R >= s.Right && r.B >= s.Bottom;
    }

    /// Pilot mode: hover just above a button. Null lets it float home.
    Point? flight;
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr w, int i); [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr w, int i, int v);
    public void FlyOver(Rectangle? r) {
        int ex = GetWindowLong(Handle, -20), want = r == null ? ex & ~0x20 : ex | 0x20; if (want != ex) SetWindowLong(Handle, -20, want);   // while it works, clicks go straight through the genie to the button it hovers over
        if (r == null) { if (flight != null) { flight = null; vx = vy = 0; moodEnds = null; Set(Mood.Stand, 2); } return; }
        var s = Screen.FromRectangle(r.Value).Bounds; flight = new Point(r.Value.X + r.Value.Width / 2 - Width / 2, Math.Max(s.Top + (int)(17 * Px) - Height, r.Value.Top - Height + (int)(3 * K))); moodEnds = null; covered = false; if (!held) Mood = Mood.Happy; timer.Interval = 33;
    }
    /// Off to your other device: up and out past the top corner. It drops back in with the answer.
    bool gone; public void Leave() { if (!Visible || held || flight != null || gone || Fx.Calm) return; gone = true; var s = Screen.FromPoint(new Point((int)x + Width / 2, (int)y + Height / 2)).Bounds; flight = new Point(s.Right + 40, s.Top - Height - 40); moodEnds = null; Mood = Mood.Happy; timer.Interval = 33; }
    public void Arrive() { if (!Visible || held || Fx.Calm || !gone && flight != null) return; gone = false; flight = null; var a = Area; if (x > a.Right) x = a.Right - 1; x = a.Right - Width - 60 * K; y = a.Top - Height / 2.0; vx = -300 * K; vy = 1; moodEnds = null; Mood = Mood.Happy; timer.Interval = 33; }
    /// A little jump in a burst of sparkles, when you call it or when something is finished.
    DateTime burst = DateTime.MinValue; public void Burst() { if (!Visible || held || Fx.Calm) return; burst = DateTime.Now; if (flight == null && y >= Floor - 1) { vy = -430 * K; vx = 0; } moodEnds = null; Act(Mood.Happy, 1.6); timer.Interval = 33; }
    void Sparkle(Graphics g, float s) {
        double t = (DateTime.Now - burst).TotalSeconds; if (t > 1.1) return; float cx = Width / 2f, cy = Height - 8 * s; for (int i = 0; i < 28; i++) { double a = i * 2.39996, v = (0.55 + 0.45 * ((i * 37) % 10) / 10.0) * 92 * K, far = v * (1 - Math.Pow(1 - Math.Min(1, t / 1.1), 2)); float d = s * (float)(1.1 * (1 - t / 1.1)) * (i % 3 == 0 ? 1.4f : 0.9f); using (var c = new SolidBrush(Color.FromArgb((int)(255 * Math.Max(0, 1 - t / 1.1)), Fx.At(i / 28.0)))) g.FillRectangle(c, cx + (float)(Math.Cos(a) * far) - d / 2, cy + (float)(Math.Sin(a) * far * 0.8 + 30 * K * t * t) - d / 2, d, d); }
    }
    public Point At { get { return new Point((int)x, (int)y); } }

    public Bitmap Render() {
        var bmp = new Bitmap(Width, Height, PixelFormat.Format32bppPArgb); float s = Px;
        using (var g = Graphics.FromImage(bmp)) {
            double t = Math.Floor((DateTime.Now - Zero).TotalSeconds * 8) / 8;
            // nearly invisible, so the whole genie can be clicked, not just its pixels
            using (var hit = new SolidBrush(Color.FromArgb(1, 0, 0, 0))) g.FillRectangle(hit, Width / 2f - 7 * s, Height - 16 * s, 14 * s, 16 * s);
            Sprite.Draw(g, Width / 2f - 8 * s, Height - 16 * s, s, Mood, t, dir, Sprite.Palette[Math.Abs(life.S.Tint) % 6], Sprite.Worn(life.S.Outfit), life.Focusing);
            Sparkle(g, s); string b = bubble; if (b != null) {
                g.SmoothingMode = SmoothingMode.AntiAlias; g.TextRenderingHint = TextRenderingHint.AntiAliasGridFit;
                using (var f = new Font("Segoe UI", 12 * K, GraphicsUnit.Pixel)) using (var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center, Trimming = StringTrimming.EllipsisCharacter }) {
                    var m = g.MeasureString(b, f, (int)(Width - 24 * K), sf); float h = Math.Min(m.Height + 12 * K, Height - 17.5f * s - 2), w = m.Width + 20 * K; var r = new RectangleF((Width - w) / 2, Height - 17.5f * s - h, w, h);
                    using (var p = Ui.Round(r, 9 * K)) using (var bg = new SolidBrush(Ui.Back)) using (var pen = new Pen(Ui.Line)) { g.FillPath(bg, p); g.DrawPath(pen, p); } using (var ink = new SolidBrush(Ui.Text0)) g.DrawString(b, f, ink, r, sf);
                }
            }
        }
        return bmp;
    }
    void Paint0(bool empty) {
        if (!IsHandleCreated || !Visible) return; using (var b = empty ? new Bitmap(Width, Height, PixelFormat.Format32bppPArgb) : Render()) {
            IntPtr screen = GetDC(IntPtr.Zero), dc = CreateCompatibleDC(screen), h = b.GetHbitmap(Color.FromArgb(0)), old = SelectObject(dc, h);
            try { var pos = new P2((int)x, (int)y); var size = new P2(Width, Height); var from = new P2(0, 0); var bl = new Blend { Op = 0, Flags = 0, Alpha = 255, Format = 1 }; UpdateLayeredWindow(Handle, screen, ref pos, ref size, dc, ref from, 0, ref bl, 2); }
            finally { SelectObject(dc, old); DeleteObject(h); DeleteDC(dc); ReleaseDC(IntPtr.Zero, screen); }
        }
    }

    protected override void OnMouseDown(MouseEventArgs e) { Stay(); if (e.Button != MouseButtons.Left) return; start = Cursor.Position; grab = new Point(start.X - (int)x, start.Y - (int)y); dragged = false; held = false; Capture = true; }
    protected override void OnMouseMove(MouseEventArgs e) {
        if (e.Button != MouseButtons.Left) return; var m = Cursor.Position; if (!dragged) { if (Math.Abs(m.X - start.X) + Math.Abs(m.Y - start.Y) < 6 * K) return; dragged = held = true; moodEnds = null; Mood = Mood.Held; timer.Interval = 15; lastMouse = m; lastMove = DateTime.Now; }
        double dt = Math.Max(0.008, (DateTime.Now - lastMove).TotalSeconds); throwX = throwX * 0.6 + (m.X - lastMouse.X) / dt * 0.4; throwY = throwY * 0.6 + (m.Y - lastMouse.Y) / dt * 0.4; lastMouse = m; lastMove = DateTime.Now; x = m.X - grab.X; y = m.Y - grab.Y; Paint0(false);
    }
    protected override void OnMouseUp(MouseEventArgs e) {
        if (e.Button != MouseButtons.Left) return; if (!dragged) { Clicked(); return; }
        held = dragged = false; bool still = (DateTime.Now - lastMove).TotalSeconds > 0.12; vx = still ? 0 : Math.Max(-900, Math.Min(900, throwX)); vy = still ? 1 : Math.Max(-900, Math.Min(900, throwY)); throwX = throwY = 0; Set(Mood.Stand, 1); timer.Interval = 33;
    }
}
}
