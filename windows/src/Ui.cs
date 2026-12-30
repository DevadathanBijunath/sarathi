using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Linq;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace Sarathi {
public static class Ui {
    public static bool Dark; public static Color Back, Card, Line, Text0, Soft, Accent; public static float K = 1;
    public static void Theme(int tint) {
        try { Dark = Convert.ToInt32(Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 1) ?? 1) == 0; } catch (Exception) { }
        Back = Dark ? Color.FromArgb(32, 32, 36) : Color.FromArgb(250, 250, 252); Card = Dark ? Color.FromArgb(45, 45, 51) : Color.FromArgb(238, 238, 243); Line = Dark ? Color.FromArgb(70, 70, 78) : Color.FromArgb(214, 214, 222); Text0 = Dark ? Color.FromArgb(240, 240, 244) : Color.FromArgb(28, 28, 34); Soft = Dark ? Color.FromArgb(165, 165, 176) : Color.FromArgb(98, 98, 110); Accent = Sprite.Palette[Math.Abs(tint) % 6];
    }
    public static Font F(float size, bool bold = false) { return new Font(bold ? "Segoe UI Semibold" : "Segoe UI", size * K, GraphicsUnit.Pixel); }
    public static int S(double v) { return (int)Math.Round(v * K); }
    public static GraphicsPath Round(RectangleF r, float d) { var p = new GraphicsPath(); d *= 2; p.AddArc(r.X, r.Y, d, d, 180, 90); p.AddArc(r.Right - d, r.Y, d, d, 270, 90); p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90); p.AddArc(r.X, r.Bottom - d, d, d, 90, 90); p.CloseFigure(); return p; }
    public static Color Mix(Color a, Color b, double k) { return Color.FromArgb((int)(a.R + (b.R - a.R) * k), (int)(a.G + (b.G - a.G) * k), (int)(a.B + (b.B - a.B) * k)); }
}

/// A rounded button. Works with the keyboard and screen readers like any other button.
class Pill : Button {
    public bool On; public Action<Graphics> Extra; bool over; readonly float r;
    public Pill(string t, Action a, float size = 12, float round = 8) { Text = t; r = round; Font = Ui.F(size); FlatStyle = FlatStyle.Flat; FlatAppearance.BorderSize = 0; SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true); Click += delegate { a(); }; Cursor = Cursors.Hand; Height = Ui.S(28); var m = TextRenderer.MeasureText(t, Font); Width = m.Width + Ui.S(14); }
    protected override void OnMouseEnter(EventArgs e) { over = true; Invalidate(); base.OnMouseEnter(e); }
    protected override void OnMouseLeave(EventArgs e) { over = false; Invalidate(); base.OnMouseLeave(e); }
    protected override void OnPaint(PaintEventArgs e) {
        var g = e.Graphics; g.Clear(Parent.BackColor); g.SmoothingMode = SmoothingMode.AntiAlias; var c = On ? Ui.Mix(Ui.Card, Ui.Accent, 0.45) : Ui.Card; if (over) c = Ui.Mix(c, Ui.Text0, 0.08);
        using (var p = Ui.Round(new RectangleF(1, 1, Width - 3, Height - 3), r * Ui.K)) using (var b = new SolidBrush(c)) { g.FillPath(b, p); if (Focused && ShowFocusCues) using (var pen = new Pen(Ui.Accent, 2)) g.DrawPath(pen, p); }
        TextRenderer.DrawText(g, Text, Font, ClientRectangle, Ui.Text0, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPrefix);
        if (Extra != null) Extra(g);
    }
}

/// Anything drawn by hand: the genie, the timer ring, chat bubbles.
class Art : Control {
    readonly Action<Graphics, Art> draw;
    public Art(Action<Graphics, Art> d) { draw = d; SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true); TabStop = false; }
    protected override void OnPaint(PaintEventArgs e) { e.Graphics.Clear(Parent.BackColor); e.Graphics.SmoothingMode = SmoothingMode.AntiAlias; draw(e.Graphics, this); }
}

public class Main : Form {
    readonly Life life; readonly Pet pet; readonly int W = Ui.S(470), P = Ui.S(14); readonly TextBox ask = new TextBox(); readonly Panel chat = new Panel(), page = new Panel(); readonly System.Windows.Forms.Timer tick = new System.Windows.Forms.Timer { Interval = 500 };
    Art face, ring; string tab = "Today"; Art thinking; string aiState = ""; int row; bool asking; string stamp = "";
    public bool Pinned;   // stays open during tests

    public Main(Life l, Pet p) {
        life = l; pet = p; Cloud.On = life.S.Cloud; Cloud.Keepers = life.S.CloudKeepers; Cloud.Own = life.S.CloudOwn ?? ""; PilotAi.Model = life.S.PilotModel ?? ""; Text = "Sarathi"; FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; TopMost = true; StartPosition = FormStartPosition.Manual; KeyPreview = true; AutoScaleMode = AutoScaleMode.None; BackColor = Ui.Back; ForeColor = Ui.Text0; Width = W;
        face = new Art((g, a) => { g.SmoothingMode = SmoothingMode.None; Sprite.Draw(g, Ui.S(1), Ui.S(4), 2.2f * Ui.K, asking ? Mood.Work : Mood.Stand, Math.Floor(DateTime.Now.TimeOfDay.TotalSeconds * 8) / 8, 1, Ui.Accent, Sprite.Worn(life.S.Outfit), false); }) { Bounds = new Rectangle(P, P - Ui.S(4), Ui.S(38), Ui.S(42)) };
        ask.BorderStyle = BorderStyle.None; ask.Font = Ui.F(18); ask.BackColor = Ui.Back; ask.ForeColor = Ui.Text0; ask.Bounds = new Rectangle(P + Ui.S(46), P + Ui.S(5), W - 2 * P - Ui.S(82), Ui.S(28)); ask.AccessibleName = "Ask Sarathi, or say what to do"; ask.MaxLength = 2000;
        ask.HandleCreated += delegate { SendMessage(ask.Handle, 0x1501, (IntPtr)1, "Ask, or say what to do"); };
        ask.KeyDown += (s, e) => { if (e.KeyCode == Keys.Enter) { e.SuppressKeyPress = true; Submit(ask.Text); ask.Text = ""; } };
        var shut = new Pill("\u2715", Hide, 11) { Width = Ui.S(28), AccessibleName = "Close" }; shut.Location = new Point(W - P - shut.Width, P);
        chat.AutoScroll = true; chat.Bounds = new Rectangle(P, Ui.S(58), W - 2 * P, 0); page.Width = W - 2 * P; page.Left = P; page.BackColor = chat.BackColor = Ui.Back; Controls.AddRange(new Control[] { ask, face, shut, chat, page });
        Activated += delegate { byVoice = false; }; KeyDown += (s, e) => { if (e.KeyCode == Keys.Escape) Hide(); }; Deactivate += delegate { if (!Pinned) Hide(); };
        tick.Tick += delegate { if (!Visible) return; face.Invalidate(); if (ring != null) ring.Invalidate(); if (Stamp() != stamp) Build(); }; tick.Start(); Build();
    }
    [System.Runtime.InteropServices.DllImport("user32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)] static extern IntPtr SendMessage(IntPtr h, int m, IntPtr w, string l);
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
    protected override CreateParams CreateParams { get { var c = base.CreateParams; c.ExStyle |= 0x80; c.ClassStyle |= 0x20000; return c; } }
    protected override void OnPaint(PaintEventArgs e) { using (var p = new Pen(Ui.Line)) e.Graphics.DrawRectangle(p, 0, 0, Width - 1, Height - 1); }
    string Stamp() { return life.S.Phase + life.S.Todos.Count + "/" + life.S.Todos.Count(x => x.Done) + "/" + life.S.Reminders.Count + tab + aiState + Ai.Ready + Ai.Powerful; }

    public void Toggle() { if (Visible) Hide(); else Open(); }
    bool opened;
    // Opens when you call me. It doesn't take the keyboard from the app you're in, stays while I listen and answer, and then closes by itself.
    bool byVoice; Point mouse; DateTime idleAt; System.Windows.Forms.Timer away; protected override bool ShowWithoutActivation { get { return byVoice; } }
    public void Pop() {
        idleAt = DateTime.Now; if (Visible) return; byVoice = true; mouse = Cursor.Position; Place(); Show(); byVoice = true;
        if (away == null) { away = new System.Windows.Forms.Timer { Interval = 250 }; away.Tick += delegate { if (!byVoice || !Visible) { away.Stop(); return; } var m = Cursor.Position; bool near = m != mouse && Bounds.Contains(m); mouse = m; if (asking || hearing != null || Voice.Talking || near) idleAt = DateTime.Now; if ((DateTime.Now - idleAt).TotalSeconds > 5) { away.Stop(); Hide(); } }; } away.Start();
    }
    [System.Runtime.InteropServices.DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    /// SARATHI.exe --pop : does the window come up without taking over the keyboard, stay while I listen, and close when it's done?
    public void PopTest(Action done) {
        IntPtr front = GetForegroundWindow(); Action<string> state = n => Console.WriteLine(n + " | open " + Visible + " | took the keyboard " + (GetForegroundWindow() == Handle)); hearing = ""; Pop(); state("after the name"); DateTime t0 = DateTime.Now; int step = 0;
        var t = new System.Windows.Forms.Timer { Interval = 100 }; t.Tick += delegate {
            double s = (DateTime.Now - t0).TotalSeconds; if (step == 0 && s > 7) { state("7s, still listening"); step = 1; hearing = null; Submit("what is 15% of 240", false); } else if (step == 1 && s > 9) { state("2s after the answer"); step = 2; }
            else if (step == 2 && (!Visible || s > 25)) { state("closed itself after " + (s - 7).ToString("0.0") + "s"); step = 3; Pop(); Activate(); state("called again and clicked"); } else if (step == 3 && s > 34) { state("clicked, stays open"); t.Dispose(); done(); }
        }; t.Start();
    }
    public void Open() { byVoice = false; Place(); Show(); Activate(); SetForegroundWindow(Handle); ask.Focus(); }
    void Place() { if (!opened) { opened = true; if (chat.Controls.Count == 0) foreach (var t in Past.Shown()) { Bubble(t.Q, true); if (t.A != "") Bubble(t.A, false); } }
        var a = Screen.FromPoint(Cursor.Position).WorkingArea; if (Stamp() != stamp) Build(); Location = new Point(a.Left + (a.Width - W) / 2, a.Top + (int)(a.Height * 0.14)); }

    // --- the page under the ask box
    T Put<T>(T c, int x, int w, int h) where T : Control { c.Bounds = new Rectangle(x, row, w, h); page.Controls.Add(c); return c; }
    void Title(string s) { row += Ui.S(6); Put(new Label { Text = s, Font = Ui.F(13, true), ForeColor = Ui.Text0 }, 0, page.Width, Ui.S(22)); row += Ui.S(24); }
    int Pills(int x, params Pill[] p) { foreach (var b in p) { if (x + b.Width > page.Width) { x = 0; row += Ui.S(33); } b.Location = new Point(x, row); page.Controls.Add(b); x += b.Width + Ui.S(6); } return x; }
    void Build() {
        stamp = Stamp(); page.SuspendLayout(); foreach (Control c in page.Controls.Cast<Control>().ToArray()) { page.Controls.Remove(c); c.Dispose(); } page.AutoScroll = false; page.Width = Inside; row = 0; ring = null;
        Pills(0, new[] { "Today", "Style", "AI", "Pilot", "Setup" }.Select(t => new Pill(t, () => { tab = t; Build(); }) { On = tab == t, Width = (page.Width - Ui.S(24)) / 5 }).ToArray()); row += Ui.S(36);
        if (tab == "Today") Today(); else if (tab == "Style") Look(); else if (tab == "Pilot") PilotPage(); else if (tab == "Setup") { DevicePart(); PostPart(); PhonePart(); } else AiPage();
        full = row + Ui.S(6); page.ResumeLayout(); Fit();
    }
    int full; int Inside { get { return W - 2 * P - Ui.S(4); } }
    void Fit() { chat.Height = chat.Controls.Count == 0 ? 0 : Math.Min(Ui.S(250), chat.Controls.Cast<Control>().Max(c => c.Bottom - chat.AutoScrollPosition.Y) + Ui.S(4)); page.Top = chat.Bottom + (chat.Height > 0 ? Ui.S(8) : 0);
        int room = Math.Max(Ui.S(200), (int)(Screen.FromPoint(Cursor.Position).WorkingArea.Height * 0.85) - page.Top - P); bool tall = full > room;   // a page that's taller than the screen scrolls
        page.Height = Math.Min(full, room); page.Width = Inside + (tall ? SystemInformation.VerticalScrollBarWidth : 0); if (page.AutoScroll != tall) page.AutoScroll = tall; Height = page.Bottom + P; Invalidate(); }

    void Today() {
        bool off = life.S.Phase == "off";
        ring = Put(new Art((g, a) => {
            float t = 7 * Ui.K; var r = new RectangleF(t, t, a.Width - 2 * t, a.Height - 2 * t); using (var p = new Pen(Ui.Card, t)) g.DrawEllipse(p, r);
            if (life.S.Phase != "off") using (var p = new Pen(life.Focusing ? Ui.Accent : Color.MediumSeaGreen, t)) g.DrawArc(p, r, -90, 360f * (1 - life.Left / Math.Max(1f, life.S.Length * 60f)));
            TextRenderer.DrawText(g, life.S.Phase == "off" ? life.Minutes(DateTime.Now).ToString() : life.Clock, Ui.F(19, true), new Rectangle(0, 0, a.Width, a.Height - Ui.S(12)), Ui.Text0, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter); TextRenderer.DrawText(g, life.S.Phase == "off" ? "min today" : life.Focusing ? "focus" : "break", Ui.F(10), new Rectangle(0, Ui.S(18), a.Width, a.Height - Ui.S(18)), Ui.Soft, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
        }), 0, Ui.S(92), Ui.S(92));
        int top = row; row += Ui.S(12); int x = Ui.S(106);
        Put(new Label { Text = off ? (life.Streak > 0 ? "Focus time. " + life.Streak + "-day streak!" : "Focus time") : life.Focusing ? (life.S.Task == "" ? "Focusing" : life.S.Task) : "Stretch, drink some water", Font = Ui.F(14, true), ForeColor = Ui.Text0, AutoEllipsis = true, UseMnemonic = false }, x, page.Width - x, Ui.S(24)); row += Ui.S(32);
        if (off) Pills(x, new[] { 15, 25, 50 }.Select(m => new Pill(m + " min", () => { life.Focus(m, ""); Build(); })).ToArray()); else Pills(x, new Pill("+5 min", () => life.Extend(5)), new Pill("Stop", () => { life.Stop(); Build(); }));
        row = top + Ui.S(98); Title("To-dos");
        var box = new TextBox { Font = Ui.F(13), BorderStyle = BorderStyle.FixedSingle, BackColor = Ui.Card, ForeColor = Ui.Text0, AccessibleName = "Add a to-do" }; box.HandleCreated += delegate { SendMessage(box.Handle, 0x1501, (IntPtr)1, "Add something"); };
        box.KeyDown += (s, e) => { if (e.KeyCode == Keys.Enter && box.Text.Trim() != "") { e.SuppressKeyPress = true; life.S.Todos.Add(new Todo { Text = box.Text.Trim() }); life.Save(); Build(); page.Controls.OfType<TextBox>().First().Focus(); } }; Put(box, 0, page.Width, Ui.S(26)); row += Ui.S(32);
        foreach (var t in life.S.Todos.OrderBy(k => k.Done).Take(7).ToArray()) { var k = t; var c = new CheckBox { Text = k.Text, Checked = k.Done, Font = Ui.F(13), ForeColor = k.Done ? Ui.Soft : Ui.Text0, AutoEllipsis = true, UseMnemonic = false }; c.CheckedChanged += delegate { k.Done = c.Checked; life.Save(); if (k.Done) pet.Say("Nice, that's done!", Mood.Happy); BeginInvoke((Action)Build); }; Put(c, Ui.S(4), page.Width - Ui.S(40), Ui.S(24)); var d = new Pill("\u2715", () => { life.S.Todos.Remove(k); life.Save(); Build(); }, 9) { Width = Ui.S(24), Height = Ui.S(24), AccessibleName = "Delete " + k.Text }; d.Location = new Point(page.Width - d.Width, row); page.Controls.Add(d); row += Ui.S(26); }
        if (life.S.Todos.Count > 7) { Put(new Label { Text = "and " + (life.S.Todos.Count - 7) + " more. Type \"my list\" to see them all.", Font = Ui.F(11), ForeColor = Ui.Soft }, Ui.S(4), page.Width, Ui.S(18)); row += Ui.S(20); }
        foreach (var r in life.S.Reminders.OrderBy(k => k.At).Take(5).ToArray()) { var k = r; Put(new Label { Text = "\u23F0  " + k.Text + ", " + (k.At.Date == DateTime.Today ? "" : k.At.ToString("ddd d MMM ")) + k.At.ToString("h:mm tt"), Font = Ui.F(12), ForeColor = Ui.Soft, AutoEllipsis = true, UseMnemonic = false }, Ui.S(4), page.Width - Ui.S(40), Ui.S(22)); var d = new Pill("\u2715", () => { life.S.Reminders.Remove(k); life.Save(); Build(); }, 9) { Width = Ui.S(24), Height = Ui.S(24), AccessibleName = "Cancel reminder " + k.Text }; d.Location = new Point(page.Width - d.Width, row); page.Controls.Add(d); row += Ui.S(26); }
        Title("Try"); Pills(0, new[] { "help", "take a screenshot", "play lofi", "what's 18% of 1250", "show my desktop", "dance" }.Select(s => new Pill(s, () => Submit(s), 11, 13)).ToArray()); row += Ui.S(32);
    }
    void Look() {
        Title("Outfit"); int w = (page.Width - Ui.S(24)) / 5, i = 0;
        foreach (var o in Sprite.Outfits) { string k = o; var b = new Pill("", () => { life.S.Outfit = k; life.Save(); Build(); }) { On = life.S.Outfit == k, Bounds = new Rectangle(i % 5 * (w + Ui.S(6)), row + i / 5 * Ui.S(76), w, Ui.S(70)), AccessibleName = k + " outfit" };
            b.Extra = g => { g.SmoothingMode = SmoothingMode.None; Sprite.Draw(g, b.Width / 2f - 8 * 2.4f * Ui.K, Ui.S(8), 2.4f * Ui.K, Mood.Stand, 1, 1, Ui.Accent, Sprite.Worn(k), false); TextRenderer.DrawText(g, k == "auto" ? "Seasonal" : char.ToUpper(k[0]) + k.Substring(1), Ui.F(10), new Rectangle(0, Ui.S(50), b.Width, Ui.S(16)), Ui.Text0, TextFormatFlags.HorizontalCenter); }; page.Controls.Add(b); i++; }
        row += Ui.S(152); Title("Color and size"); int x = 0;
        for (i = 0; i < 6; i++) { int k = i; var b = new Pill("", () => { life.S.Tint = k; life.Save(); Ui.Theme(k); Build(); }) { Width = Ui.S(30), On = life.S.Tint == k, AccessibleName = "Color " + (k + 1) }; b.Extra = g => { using (var br = new SolidBrush(Sprite.Palette[k])) g.FillEllipse(br, Ui.S(7), Ui.S(6), Ui.S(15), Ui.S(15)); }; x = Pills(x, b); }
        Pills(x + Ui.S(20), new[] { "S", "M", "L" }.Select((s, k) => new Pill(s, () => { life.S.Size = k; life.Save(); Build(); }) { On = life.S.Size == k, Width = Ui.S(34) }).ToArray()); row += Ui.S(36);
        Title("Genie"); Pills(0, new Pill("Dance", () => pet.Trick("dance")), new Pill("Juggle", () => pet.Trick("juggle")), new Pill("Chase me", () => pet.Trick("chase"))); row += Ui.S(34);
        Check("Show the genie on the screen", life.S.Visible, v => { life.S.Visible = v; pet.Visible = v; }); Check("Float around", life.S.Walks, v => life.S.Walks = v); Check("Open when I sign in to Windows", Startup, v => Startup = v);
        Title("Minimise these while I focus"); var h = new TextBox { Text = life.S.Hide, Font = Ui.F(12), BorderStyle = BorderStyle.FixedSingle, BackColor = Ui.Card, ForeColor = Ui.Text0, AccessibleName = "Apps to minimise while focusing" }; h.TextChanged += delegate { life.S.Hide = h.Text; }; h.Leave += delegate { life.Save(); }; Put(h, 0, page.Width, Ui.S(24)); row += Ui.S(30);
    }
    void Check(string s, bool on, Action<bool> set) { var c = new CheckBox { Text = s, Checked = on, Font = Ui.F(13), ForeColor = Ui.Text0 }; c.CheckedChanged += delegate { set(c.Checked); life.Save(); }; Put(c, Ui.S(4), page.Width, Ui.S(24)); row += Ui.S(26); }
    const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    static bool Startup { get { using (var k = Registry.CurrentUser.OpenSubKey(RunKey)) return k != null && k.GetValue("Sarathi") != null; } set { using (var k = Registry.CurrentUser.CreateSubKey(RunKey)) if (value) k.SetValue("Sarathi", "\"" + Application.ExecutablePath + "\""); else k.DeleteValue("Sarathi", false); } }

    void Words(string s, int h) { Put(new Label { Text = s, Font = Ui.F(13), ForeColor = Ui.Soft }, 0, page.Width, Ui.S(h)); row += Ui.S(h + 6); }
    void AiPage() {
        CloudPart();
        Title(Ai.Ready ? "Your offline AI is ready" : "Get the offline AI"); 
        if (Ai.Ready) {
            Words(Ai.Powerful ? "Ask me anything. The powerful AI runs on this PC, for free, and it only goes online to look up general questions. When memory is short, the small one answers. Check important facts." : "Ask me anything. It runs on this PC, for free, and it only goes online to look up general questions. It's small, so check important facts.", 58);
            if (aiState == "") {
                if (Ai.Powerful) Pills(0, new Pill("Remove the powerful one", () => { try { Ai.RemoveLarge(); } catch (Exception e) { Bubble(e.Message, false); } Build(); }), new Pill("Remove both", () => { try { Ai.Remove(); } catch (Exception e) { Bubble(e.Message, false); } Build(); }));
                else {
                    if (Ai.CanBePowerful) { Words("This PC has room for a more powerful AI. It gives better answers but is a little slower. It's a " + Ai.LargeSize + " download from Hugging Face.", 44); Pills(0, new Pill("Get the powerful one", () => GetAi(true)) { On = true }, new Pill("Remove the AI", () => { try { Ai.Remove(); } catch (Exception e) { Bubble(e.Message, false); } Build(); })); }
                    else Pills(0, new Pill("Remove it", () => { try { Ai.Remove(); } catch (Exception e) { Bubble(e.Message, false); } Build(); }));
                }
            }
        }
        else { Words("Commands, timers and to-dos already work without it. This adds answers to questions, with a small free AI that runs on this PC. It's a " + Ai.DownloadSize + " download from GitHub and Hugging Face, and uses about 1 GB of memory while you're asking.", 74); if (aiState == "") Pills(0, new Pill("Download it", () => GetAi(false)) { On = true }); }
        if (aiState != "") Words(aiState, 20); else row += Ui.S(34);
        Title("Talking"); Check("Answer out loud", life.S.Talks, v => { life.S.Talks = v; if (!v) Voice.Stop(); }); Check("Listen for \"Sarathi\" or \"Hey Sarathi\"", life.S.Listens, v => { life.S.Listens = v; BeginInvoke((Action)(() => { Listen(); Build(); })); });
        Check("Remember our chats (kept only on this PC)", life.S.KeepsChats, v => { life.S.KeepsChats = Past.On = v; });
        if (Pack.Ready) { int vx = 0; for (int v = 0; v < 10; v++) { int k0 = v; if (v == 5) { row += Ui.S(32); vx = 0; } vx = Pills(vx, new Pill(Voice.Names[v], () => { life.S.VoiceWho = Voice.Who = k0; life.Save(); Voice.Say("Hi, I'm " + Voice.Names[k0] + ". This is how I sound."); Build(); }) { On = life.S.VoiceWho == v }); } row += Ui.S(36); }
        else { Words("Get a natural voice, and a listener that's better at hearing you. Both run on this PC. It's a " + Pack.Mb + " MB download from GitHub.", 38); if (voiceState == "") Pills(0, new Pill("Get the voice", GetVoice) { On = true }); if (voiceState != "") Words(voiceState, 20); else row += Ui.S(34); }
        if (life.S.Listens) Words(Pack.Ready ? "The microphone stays on while this is on. This PC does the listening, so no sound is saved or sent." : "The microphone stays on while this is on. This PC listens for the name by itself. After that, Windows' own voice typing takes down what you say, and it uses Microsoft's online service.", Pack.Ready ? 38 : 56);
        if (life.S.Listens && Pack.Ready) {
            Words(voiceState != "" ? voiceState : lesson != "" ? lesson : VoiceMatch.Known ? "It answers only your voice." : "It answers anyone who says the name.", 20);
            if (lesson != "") Pills(0, new Pill("Cancel", () => { lesson = ""; if (talk != null) talk.Learning = false; VoiceMatch.Restart(); Build(); })); else if (VoiceMatch.Known) Pills(0, new Pill("Forget my voice", () => { VoiceMatch.Forget(); Build(); })); else if (voiceState == "") Pills(0, new Pill("Learn my voice", () => { if (Pack.Whole) Learn(); else GetVoice(true); }) { On = true }); row += Ui.S(34);
        }
        Title("Web answers"); Check("Look up questions online", life.S.Web, v => { life.S.Web = v; BeginInvoke((Action)Build); });
        Words("General questions and news go to Wikipedia and Wikidata. Turn this off to keep every question on this PC.", 38);
        if (!life.S.Web) return;
        if (Web.HasKey) { Words("Also searching the whole web with Brave.", 20); Pills(0, new Pill("Remove key", () => { Web.SaveKey(""); Build(); })); row += Ui.S(34); return; }
        var k = new TextBox { Font = Ui.F(13), BorderStyle = BorderStyle.FixedSingle, BackColor = Ui.Card, ForeColor = Ui.Text0, UseSystemPasswordChar = true, AccessibleName = "Brave Search key, optional" }; k.HandleCreated += delegate { SendMessage(k.Handle, 0x1501, (IntPtr)1, "Brave Search key (optional)"); }; Put(k, 0, page.Width - Ui.S(70), Ui.S(26));
        Pills(page.Width - Ui.S(60), new Pill("Save", () => { if (k.Text.Trim() == "") return; try { Web.SaveKey(k.Text.Trim()); } catch (Exception e) { Bubble("I couldn't save the key. " + e.Message, false); } Build(); }) { Width = Ui.S(60) }); row += Ui.S(32);
        Words("Searches the whole web. Brave may charge you if you go past its free monthly credit.", 38);
    }
    void PostPart() {
        Title("Calendar and Gmail"); Func<string, bool> say = why => { if (why != null) Bubble(why, false); BeginInvoke((Action)Build); return true; };
        if (Post.HasCalendar) { Words("I can read your calendar.", 20); Pills(page.Width - Ui.S(70), new Pill("Remove", () => say(Post.SaveCalendar(""))) { Width = Ui.S(70) }); row += Ui.S(32); }
        else { Words("In Google Calendar on the web: Settings, your calendar's name, then copy \"Secret address in iCal format\".", 38); var k = KeyBox("Calendar link"); k.UseSystemPasswordChar = true; Put(k, 0, page.Width - Ui.S(70), Ui.S(26)); Pills(page.Width - Ui.S(60), new Pill("Save", () => { if (k.Text.Trim() != "") say(Post.SaveCalendar(k.Text)); }) { Width = Ui.S(60) }); row += Ui.S(32); }
        if (Post.HasGmail) { Words("I can read your Gmail.", 20); Pills(page.Width - Ui.S(70), new Pill("Remove", () => say(Post.SaveGmail("", ""))) { Width = Ui.S(70) }); row += Ui.S(32); }
        else {
            Words("Google makes a 16-letter app password for you. It needs 2-Step Verification switched on.", 38); var u = KeyBox("Gmail address"); Put(u, 0, page.Width - Ui.S(80), Ui.S(26)); Pills(page.Width - Ui.S(70), new Pill("Get one", () => System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo("https://myaccount.google.com/apppasswords") { UseShellExecute = true })) { Width = Ui.S(70) }); row += Ui.S(32);
            var p = KeyBox("App password"); p.UseSystemPasswordChar = true; Put(p, 0, page.Width - Ui.S(70), Ui.S(26)); Pills(page.Width - Ui.S(60), new Pill("Save", () => { if (u.Text.Trim() != "" && p.Text.Trim() != "") say(Post.SaveGmail(u.Text, p.Text)); }) { Width = Ui.S(60) }); row += Ui.S(32);
        }
        Words("I only read. I never send, move or delete email. Both stay on this PC, encrypted.", 38);
    }
    public readonly Remote Phone = new Remote();
    void PhonePart() {
        Title("Telegram"); Action<string> say = why => { if (why != null) Bubble(why, false); BeginInvoke((Action)Build); };
        if (Remote.Saved) { Words(Phone.Code != "" ? "Send this code to your bot: " + Phone.Code : Phone.State != "" ? Phone.State : "I answer you on Telegram.", 20); Pills(page.Width - Ui.S(70), new Pill("Remove", () => { say(Phone.Save("")); life.S.TelegramChat = 0; life.Save(); }) { Width = Ui.S(70) }); row += Ui.S(32); }
        else { Words("In Telegram, message @BotFather, send /newbot, and paste the token here.", 38); var k = KeyBox("Bot token (optional)"); k.UseSystemPasswordChar = true; Put(k, 0, page.Width - Ui.S(70), Ui.S(26)); Pills(page.Width - Ui.S(60), new Pill("Save", () => { if (k.Text.Trim() != "") say(Phone.Save(k.Text)); }) { Width = Ui.S(60) }); row += Ui.S(32); }
        Words("From your phone I do lists, reminders, your calendar and questions. I never press or open anything here. Telegram can see these chats.", 38);
    }
    // --- your other devices
    volatile Func<string> pending; string joinState = ""; Member dropping; bool joining, leaving;
    void Slowly(Func<string> f) {
        asking = pet.Thinking = true; string q = said; new Thread(() => { string r; try { r = f(); } catch (Exception e) { r = "That didn't work: " + e.Message; } On(() => { asking = pet.Thinking = false; said = q; Reply(r); if (waiting != null) { string n = waiting; waiting = null; Submit(n, waitingAloud); } }); }) { IsBackground = true }.Start();
    }
    public void StartLink() {
        var l = Link.One; Func<Func<string>, string> ui = f => (string)Invoke(f); l.Say = s => On(() => { Bubble(s, false); pet.Tell(s); }); l.Changed = () => On(() => { if (tab == "Setup" && !joining) Build(); }); l.SetClip = s => ui(() => { if (s != "") Clipboard.SetText(s); return ""; }); l.GetClip = () => ui(() => Clipboard.ContainsFileDropList() ? Clipboard.GetFileDropList()[0] : Extras.Clip()); l.Picture = () => Desk.Grab();
        l.Arrived = (f, d, show) => On(() => { string s = show ? "Here's " + d.name + "'s screen." : System.IO.Path.GetFileName(f) + " arrived from " + d.name + ". It's in Downloads, Sarathi."; Bubble(s, false); pet.Tell(s); System.Diagnostics.Process.Start(show && f.ToLower().EndsWith(".png") ? f : "explorer.exe", show && f.ToLower().EndsWith(".png") ? "" : "/select,\"" + f + "\""); });
        Draw.Hide = h => ui(() => { pet.Visible = !h && life.S.Visible; return ""; }); Draw.Say = s => On(() => Bubble(s, false)); bool flew = false; Draw.Pen = p => On(() => { if (p != null) { flew = true; pet.FlyOver(new Rectangle(p.Value.X + (int)(34 * Ui.K), p.Value.Y, 2, 2)); } else if (flew) { flew = false; pet.FlyOver(null); pet.Burst(); } });
        l.Handle = (t, sure) => { if (!System.Text.RegularExpressions.Regex.IsMatch(t, "screen|picture|photo|lock|shot|draw", System.Text.RegularExpressions.RegexOptions.IgnoreCase)) On(pet.Arrive); return FromDevice(t, sure, life, a => ui(() => Pc.Do(a, life, q => true, k => { }))); }; l.Load(); l.Start();
    }
    /// Something you asked for from another of your own devices. It does what it would do here, except that it checks first before anything that could lose your work.
    public static KeyValuePair<string, bool> FromDevice(string t, bool sure, Life life, Func<Act, string> run) {
        Func<string, bool, KeyValuePair<string, bool>> say = (s, ask) => new KeyValuePair<string, bool>(s, ask); t = t.Trim(); var me = Link.One.Mine; string name = me == null ? "This PC" : me.name; if (t == "") return say("What should I do?", false);
        if (System.Text.RegularExpressions.Regex.IsMatch(t, @"\bpilot(?: mode)?\b", System.Text.RegularExpressions.RegexOptions.IgnoreCase)) return say("Turn Pilot mode on or off at " + name + " itself.", false);
        if (t.ToLower() == "battery") return say(run(new Act("battery")), false); string told = Extras.Recall(t, life.S.Memories); if (told != null) return say("You told me: \"" + told + "\".", false); var o = new List<string>();
        var todo = Cloud.Ready && Cloud.Unsure(t) ? Cloud.Plan(t, false) : null; if (todo == null) { todo = Brain.Plan(t).Take(6).ToList(); if (todo.Count == 1) todo[0] = Knack.Better(t, todo[0]); } foreach (var a in todo) {
            if ((a.Skill == "power" || a.Skill == "closeall") && !sure) return say(a.Skill == "closeall" ? "Close every app on " + name + "?" : a.Text == "sleep" ? "Put " + name + " to sleep? I can't wake it again from here." : (a.Text == "restart" ? "Restart " : "Shut down ") + name + "? Unsaved work could be lost.", true);
            if (Link.Locked && System.Text.RegularExpressions.Regex.IsMatch(a.Skill, "^(?:draw|keys|typing|compose|window|shot|record|screen|look)$")) { o.Add(name + " is locked. Unlock it first."); continue; }
            if (System.Text.RegularExpressions.Regex.IsMatch(a.Skill, "^(?:routine|forget|clip|clipsum|wake|again|clear)$")) { o.Add("Do that one at " + name + " itself."); continue; }
            if (a.Skill == "said") { o.Add(a.Text); continue; } if (a.Skill == "look") { List<Note> seen; o.Add(Think(a.Text, life.S.Web, s => { }, out seen)); continue; }
            if (a.Skill == "ask") { o.Add(Ai.CanAnswer ? Ai.Ask(a.Text, s => { }) : "I need the offline AI on " + name + " to answer that."); continue; }
            string r = Extras.Slow(a, life) ? Extras.Work(a, life, "") : run(a); o.Add(r == "" ? "Done." : r);
        }
        return say(string.Join("\n", o), false);
    }
    void DevicePart() {
        var l = Link.One; Action again = () => BeginInvoke((Action)Build);
        if (l.Exists) {
            Title(l.Account + "'s devices"); foreach (var x in l.Here) { var d = x; int top = row; Words((d.kind == "android" ? "\uD83D\uDCF1 " : "\uD83D\uDCBB ") + d.name + ", " + (d.id == l.Me ? "this PC" : l.Online(d.id) ? "connected" : "not reachable"), 20); if (d.id != l.Me) { row = top; Pills(page.Width - Ui.S(70), new Pill("Remove", () => { dropping = d; again(); }) { Width = Ui.S(70) }); row = top + Ui.S(30); } }
            if (dropping != null) { var d = dropping; Words("Remove " + d.name + "? It can't reach your other devices any more.", 20); Pills(0, new Pill("Remove", () => { dropping = null; l.Remove(d); again(); }), new Pill("Keep", () => { dropping = null; again(); })); row += Ui.S(34); }
            if (l.Code != "") { Put(new Label { Text = l.Code, Font = Ui.F(17, true), ForeColor = Ui.Text0 }, 0, page.Width, Ui.S(26)); row += Ui.S(30); Words("In Sarathi on the other device, choose Join, and type this. It works once, for 10 minutes. Only use it on your own devices.", 38); Pills(0, new Pill("Cancel", () => l.Cancel())); row += Ui.S(34); }
            else if (leaving) { Words("Leave the account on this PC?", 20); Pills(0, new Pill("Leave", () => { leaving = false; l.Leave(); again(); }), new Pill("Stay", () => { leaving = false; again(); })); row += Ui.S(34); }
            else { Pills(0, new Pill("Add a device", () => l.Invite()), new Pill("Leave", () => { leaving = true; again(); })); row += Ui.S(34); }
            var other = l.Others.FirstOrDefault(); Words("Try: open YouTube on the " + (other == null ? "MacBook" : other.name) + ", or send my essay to my phone.", 20);
        } else {
            Title("Your devices, one Sarathi"); Words("Control your computers and phone from any of them. It lives only on your devices, and there's no password to steal.", 38);
            var c = KeyBox("Code from your other device"); Put(c, 0, page.Width - Ui.S(70), Ui.S(26)); c.GotFocus += delegate { joining = true; }; c.LostFocus += delegate { joining = false; };
            Pills(page.Width - Ui.S(60), new Pill("Join", () => { string t = c.Text; if (t.Trim() == "" || joinState == "Joining\u2026") return; joining = false; joinState = "Joining\u2026"; again(); new Thread(() => { string r = l.Join(t, Link.Called); On(() => { joinState = r ?? ""; Build(); }); }) { IsBackground = true }.Start(); }) { Width = Ui.S(60) }); row += Ui.S(34);
            Pills(0, new Pill("Create an account here instead", () => { l.Create(Environment.UserName, Link.Called); again(); })); row += Ui.S(34); if (joinState != "") Words(joinState, 20);
        }
        if (l.State != "") Words(l.State, 20);
    }
    /// Out of the way, so keys and pictures get the window you were using.
    void Aside(bool all) { if (Visible && (all || GetForegroundWindow() == Handle)) { Hide(); Application.DoEvents(); System.Threading.Thread.Sleep(80); } }
    public void StartPhone() { Desk.Aside = Aside; Desk.Say = s => On(() => { Reply(s); pet.Tell(s); }); Phone.Chat = life.S.TelegramChat; Phone.Ask = t => FromPhone(t, life, a => (string)Invoke((Func<string>)(() => Pc.Do(a, life, q => false, k => { })))); Phone.Changed = () => On(() => { life.S.TelegramChat = Phone.Chat; life.Save(); Build(); }); var h = Handle; Phone.Start(); }
    /// A message from your own Telegram chat. Only the rules read it, so nothing in it can talk an AI into more.
    public static string FromPhone(string t, Life life, Func<Act, string> run) {
        t = t.Trim(); if (System.Text.RegularExpressions.Regex.IsMatch(t, "^/?(?:start|help)$")) return "Try: what's on my list, remind me at 6pm to call Sam, what's on my calendar tomorrow, or ask a question.";
        string told = Extras.Recall(t, life.S.Memories); if (told != null) return "You told me: \"" + told + "\"."; var a = Rules.Parse(t);
        try {
            if (a == null || a.Skill == "ask") { if (!System.Text.RegularExpressions.Regex.IsMatch(t, "^(?:what|who|why|when|where|which|how|is|are|does|do|did|explain|tell me|define|translate)", System.Text.RegularExpressions.RegexOptions.IgnoreCase)) return Remote.Refusal; return Ai.CanAnswer ? Ai.Ask(t, s => { }) : "I need my offline AI to answer that."; }
            if (!Remote.Allowed(a)) return Remote.Refusal; return Extras.Slow(a, life) ? Extras.Work(a, life, "") : run(a);
        } catch (Exception) { return "I couldn't do that one."; }
    }
    TextBox KeyBox(string hint) { var k = new TextBox { Font = Ui.F(13), BorderStyle = BorderStyle.FixedSingle, BackColor = Ui.Card, ForeColor = Ui.Text0, AccessibleName = hint }; k.HandleCreated += delegate { SendMessage(k.Handle, 0x1501, (IntPtr)1, hint); }; return k; }
    void PilotPage() {
        Title("Pilot mode"); Check("Let the genie press buttons in my apps", life.S.Pilot, v => { life.S.Pilot = v; BeginInvoke((Action)Build); });
        Words("It reads the names of the buttons in a window and does one step at a time. If a button has no name, it reads the words in a picture of that window, on this PC. It asks before sending, buying or deleting, and stays out of password and money apps.", 56);
        Words("To stop it, press Esc twice or move the mouse.", 20); if (!life.S.Pilot) return;
        Title("Try"); Pills(0, new[] { "open Calculator and add 12 and 30", "open Notepad and type hello" }.Select(s => new Pill(s, () => Submit(s), 11, 13)).ToArray()); row += Ui.S(32);
        Title("Harder jobs"); Words(PilotAi.HasKey ? "Harder jobs use your online AI, so the words in the window I'm using go to it. Card numbers, long codes and email addresses are taken out first. Remove the key in the AI tab to stop that." : "For harder jobs, add a free key for the online brain in the AI tab. Without one, everything stays on this PC.", 56);
    }
    void CloudPart() {
        Title("Online brain"); Check("Use a much bigger AI online, with my own free key", life.S.Cloud, v => { life.S.Cloud = Cloud.On = v; BeginInvoke((Action)Build); });
        Words(life.S.Cloud ? "Questions and anything I'm not sure about go online, with the last few things we said. Simple commands stay on this PC." : "Much smarter answers. What you ask would then leave this PC.", life.S.Cloud ? 38 : 20); if (!life.S.Cloud) return;
        foreach (var x in Cloud.Shops) { var c = x; if (Cloud.Has(c.Id)) { int top = row; Words(c.Name + " key saved", 20); row = top; Pills(page.Width - Ui.S(90), new Pill("Remove", () => { Cloud.Save("", c.Id); Build(); }) { Width = Ui.S(90) }); }
            else { var k = KeyBox(c.Name + " key"); k.UseSystemPasswordChar = true; Put(k, 0, page.Width - Ui.S(150), Ui.S(26)); Pills(page.Width - Ui.S(142), new Pill("Get one", () => { try { System.Diagnostics.Process.Start(c.Page); } catch (Exception) { } }) { Width = Ui.S(76) }, new Pill("Save", () => { if (k.Text.Trim() == "") return; try { Cloud.Save(k.Text.Trim(), c.Id); } catch (Exception e) { Bubble("I couldn't save the key. " + e.Message, false); } Build(); }) { Width = Ui.S(60) }); } row += Ui.S(32); }
        var own = KeyBox("Your own server, like OmniRoute: http://127.0.0.1:20128/v1"); own.Text = life.S.CloudOwn ?? ""; own.TextChanged += delegate { life.S.CloudOwn = Cloud.Own = own.Text.Trim(); }; own.Leave += delegate { life.Save(); }; Put(own, 0, page.Width, Ui.S(26)); row += Ui.S(32); if (!string.IsNullOrEmpty(life.S.CloudOwn) && !Cloud.Fine(life.S.CloudOwn)) Words("That needs to start with https, or be a computer on your own network.", 20);
        Check("Also use free AIs that may keep what I send", life.S.CloudKeepers, v => { life.S.CloudKeepers = Cloud.Keepers = v; Cloud.Wake(); });
        string n = Cloud.Trouble != "" ? Cloud.Trouble : Cloud.Used != "" ? "Last answer: " + Cloud.Used : ""; if (n != "") Words(n, 20);
    }
    readonly Pilot pilot = new Pilot(); bool wired;
    void Wire() {
        if (!wired) { wired = true; pilot.Status = s => On(() => { if (s != "") pet.Tell(s); }); pilot.Fly = r => On(() => pet.FlyOver(r)); pilot.OpenApp = n => (string)Invoke((Func<string>)(() => { try { return Pc.Do(n[0] == '?' ? new Act("search", n.Substring(1)) : new Act("open", n), life, q => false, pet.Trick); } catch (Exception e) { return "That didn't open: " + e.Message; } }));
            pilot.Sure = q => (bool)Invoke((Func<bool>)(() => { using (var top = new Form { TopMost = true, ShowInTaskbar = false, StartPosition = FormStartPosition.Manual, Location = new Point(-2000, -2000), Size = new Size(1, 1) }) { top.Show(); top.Activate(); return MessageBox.Show(top, q, "Sarathi is waiting for you", MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) == DialogResult.Yes; } })); }
        pilot.Ui0 = f => Invoke(f); pilot.Always = () => life.S.Memories.ToList().Where(m => PilotRules.Standing(m) != null).ToList();
    }
    /// Points things out in the app behind this window. What it can't show, it answers the ordinary way.
    void Point(Func<string> f, string text) {
        Wire(); asking = true; Hide(); string q = said; new Thread(() => { string r; try { r = f(); } catch (Exception e) { r = "That didn't work: " + e.Message; } On(() => { asking = false; said = q; if (r != null) { Reply(r); pet.Say(r, Mood.Happy); } if (waiting != null) { string n = waiting; waiting = null; Submit(n, waitingAloud); } else if (r == null) { Open(); Carry(text); } }); }) { IsBackground = true }.Start();
    }
    void Drive(string text) {
        if (pilot.Running) { Bubble("I'm already busy with something. Press Esc twice to stop me.", false); return; }
        Wire();
        var h = Handle; asking = true; var b = Bubble("Working in your apps\u2026 Esc twice stops me.", false); Hide();
        new Thread(() => { string r = pilot.Run(PilotRules.Steps(text)); On(() => { asking = false; if (!b.IsDisposed) Write(b, r); Past.Add(text, r); Aloud(r); pet.Say(r, Mood.Happy); if (waiting != null) { string n = waiting; waiting = null; Submit(n, waitingAloud); } }); }) { IsBackground = true }.Start();
    }
    void On(Action a) { try { if (IsHandleCreated) BeginInvoke(a); } catch (InvalidOperationException) { } }
    void GetAi(bool large) { aiState = "Starting\u2026"; Build(); new Thread(() => { string end = "Your offline AI is ready. Ask me something!"; try { Ai.Install(s => On(() => { aiState = s; }), large); } catch (Exception e) { end = "I couldn't get the AI. " + e.Message; } On(() => { aiState = ""; Bubble(end, false); Build(); pet.Say(end, Mood.Happy); }); }) { IsBackground = true }.Start(); }

    // --- the conversation
    Art Bubble(string text, bool me) {
        while (chat.Controls.Count >= 30) { var old = chat.Controls[0]; int h0 = old.Height + Ui.S(6); chat.Controls.RemoveAt(0); old.Dispose(); foreach (Control c in chat.Controls) c.Top -= h0; }
        int y = chat.Controls.Count == 0 ? chat.AutoScrollPosition.Y : chat.Controls.Cast<Control>().Max(c => c.Bottom) + Ui.S(6);
        var b = new Art((g, a) => { using (var p = Ui.Round(new RectangleF(0, 0, a.Width - 1, a.Height - 1), 9 * Ui.K)) using (var br = new SolidBrush(me ? Ui.Mix(Ui.Back, Ui.Accent, 0.35) : Ui.Card)) g.FillPath(br, p); TextRenderer.DrawText(g, a.Text, a.Font, new Rectangle(Ui.S(10), Ui.S(6), a.Width - Ui.S(18), a.Height - Ui.S(10)), Ui.Text0, TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix); }) { Font = Ui.F(13), Top = y, Tag = me };
        b.ContextMenuStrip = new ContextMenuStrip(); b.ContextMenuStrip.Items.Add("Copy", null, delegate { if (b.Text != "") Clipboard.SetText(b.Text); }); chat.Controls.Add(b); Write(b, text); return b;
    }
    void Write(Art b, string text) { int before = b.AccessibleName == null ? 0 : b.Height; b.Text = text; b.AccessibleName = text; int max = chat.Width - Ui.S(70); var m = TextRenderer.MeasureText(text, b.Font, new Size(max - Ui.S(18), 0), TextFormatFlags.WordBreak | TextFormatFlags.NoPrefix); b.Size = new Size(Math.Min(max, m.Width + Ui.S(20)), m.Height + Ui.S(12)); if (before > 0) foreach (Control c in chat.Controls) if (c.Top > b.Top) c.Top += b.Height - before; b.Left = (bool)b.Tag ? chat.Width - b.Width - Ui.S(20) : 0; b.Invalidate(); Fit(); chat.ScrollControlIntoView(b); }

    /// Things to do, not to think about: these happen straight away, even while an answer is still being written.
    bool Quick(string t) { if (pilot.Running) return false; if (Draw.Wants(t) != null) return true; if (Link.One.Exists) { var j = Where.Parse(t, Link.One.Here, Link.One.Me); if (j != null && j.Kind != "here") return true; } var p = Rules.Parts(t); return p.Count > 0 && p.All(x => { var a = Rules.Parse(x); return a != null && !Regex0.IsMatch(a.Skill); }); }
    static readonly System.Text.RegularExpressions.Regex Regex0 = new System.Text.RegularExpressions.Regex("^(?:ask|clear|routine|power|closeall|pilot)$");
    string waiting; bool waitingAloud, aloud;   // what you said while I was still writing the last answer
    public void Submit(string text) { Submit(text, false); }
    /// Showing it a job once: starting, finishing or dropping the lesson. Null when this is about something else.
    string Taught(string t) {
        if (pilot.Learning) {
            if (Lesson.Dropped(t)) { pilot.Forget(); return "OK, I forgot that one."; } if (!Lesson.Ended(t)) return "I'm still watching. Say \u201cdone\u201d when you've finished, or \u201ccancel\u201d to drop it.";
            string name = pilot.LearningName; var got = pilot.Learned(); if (got == null) return "I didn't see any clicks I could name, so I saved nothing.";
            life.S.Routines[Rules.Tidy(name).ToLower()] = got.Text; life.Save(); return "Got it. Say \u201c" + name + "\u201d and I'll do this:\n\n" + got.List + (got.Odd > 0 ? "\nI left out " + got.Odd + (got.Odd == 1 ? " thing" : " things") + " I couldn't name or shouldn't keep, so watch the first time." : "");
        }
        string n = Lesson.Wants(t); if (n == null) return null; if (n == "") return "Give it a name, like: watch me start a backup"; if (Rules.Parse(n) != null) return "I can already do \u201c" + n + "\u201d. Pick another name.";
        if (!life.S.Pilot) return "I do it again for you in Pilot mode, so turn that on first. Type: pilot mode on"; Wire(); return pilot.Learn(n);
    }
    /// Does a job that runs by itself, unless something else is going on.
    public bool Daily(string job) { if (asking || Draw.Busy || Voice.Talking || pilot.Running) return false; Pop(); Submit(job); return true; }
    public void Submit(string text, bool spoken) {
        text = text.Trim(); if (text == "") return;
        bool busy = asking || Draw.Busy || Voice.Talking; string bare = Rules.Tidy(text);
        if (busy && System.Text.RegularExpressions.Regex.IsMatch(bare, @"^(?:stop|cancel|wait|enough|quiet|be quiet|shut up|never ?mind|forget it|stop (?:it|that|talking|drawing))$", System.Text.RegularExpressions.RegexOptions.IgnoreCase)) { Draw.Stop = true; pilot.Stop("I stopped."); waiting = null; if (asking) Ai.Interrupt(); Voice.Next(); Bubble(text, true); Bubble("Stopped.", false); return; }
        if (asking && !Quick(text)) { waiting = text; waitingAloud = spoken; Ai.Interrupt(); return; }   // a new question takes over from the old one
        aloud = spoken; heard = false; Voice.Next(); if (life.S.Talks) Voice.Warm(); Bubble(text, true); said = text;
        string steps; if (life.S.Routines.TryGetValue(Rules.Tidy(text).ToLower(), out steps)) text = steps;
        if (pending != null) { var p = pending; pending = null; if (System.Text.RegularExpressions.Regex.IsMatch(text, @"^(?:yes|yeah|yep|yup|sure|ok|okay|do it|go ahead|confirm)\b", System.Text.RegularExpressions.RegexOptions.IgnoreCase)) { Slowly(() => p()); return; } if (System.Text.RegularExpressions.Regex.IsMatch(text, @"^(?:no|nope|don't|cancel|stop|never mind)\b", System.Text.RegularExpressions.RegexOptions.IgnoreCase)) { Reply("OK, I left it."); return; } }
        if (Link.One.Exists) { var j = Where.Said(text, Link.One.Here, Link.One.Me); if (j != null && j.Kind == "here") text = j.Text; else if (j != null) { Slowly(() => { Func<string> sure; On(pet.Leave); string r; try { r = Link.One.Far(j, out sure); } finally { On(pet.Arrive); } pending = sure; return r; }); return; } }
        string taught = Taught(text); if (taught != null) { Bubble(taught, false); Aloud(taught); return; }   // not kept with the chats, which an online AI may see
        string plan = global::Sarathi.Daily.Manage(text, life.S.Daily); if (plan != null) { life.Save(); Reply(plan); return; }
        var daily = global::Sarathi.Daily.Said(text, x => Rules.Parse(x) != null || PilotRules.Wants(x, y => Rules.Parse(y) != null));
        if (daily != null) {
            var what = Rules.Parse(daily.Job); if (what != null && (what.Skill == "power" || what.Skill == "closeall" || what.Skill == "routine")) { Reply("I only turn off, restart or close things while you're here."); return; }
            life.S.Daily.RemoveAll(j => j.Text() == daily.Text()); life.S.Daily.Add(daily.Made(DateTime.Now)); life.Save(); Reply("OK. " + daily.Text() + ". This PC has to be on. To end it, say: stop my daily jobs"); return;
        }
        if (PilotRules.More(text) && pilot.CanCarryOn) { Point(() => pilot.CarryOn(), text); return; }
        string keep = PilotRules.Standing(text); if (keep != null && Rules.Parse(text) == null) { if (Extras.IsSecret(keep)) { Reply("I don't keep passwords, codes or card numbers."); return; } life.S.Memories.RemoveAll(m => m.ToLower() == keep.ToLower()); life.S.Memories.Add(keep); life.Save(); Reply("OK. " + keep + ". I'll stick to that when the online brain works out a job. To drop it, say: forget about " + (Extras.Keys(keep).OrderByDescending(k => k.Length).FirstOrDefault() ?? "it")); return; }
        int mark = Spot.Marks.Count > 0 ? Point0.Number(text) : 0; if (mark > 0) { bool on = life.S.Pilot; Point(() => pilot.Mark(mark, on), text); return; } var show = Point0.Wants(text); if (show != null) { Point(() => pilot.Show(show), text); return; }
        string who = Cloud.Looks(text) ? Cloud.Watcher : null;
        if (who != null) {
            var w = Pilot.Windows().FirstOrDefault(); if (w == IntPtr.Zero) { Reply("I can't see a window to look at."); return; } string title = Pilot.Name(w); string no = PilotRules.Blocked(new Scr { App = Extras.App(w) + " " + title, Title = title, Things = new List<Thing>() }); if (no != null) { Reply(no); return; }
            byte[] shot; try { shot = Extras.Shrunk(w); } catch (Exception) { Reply("I couldn't take a picture of that window."); return; } string ask = text;
            pending = () => Cloud.See(ask, shot) ?? (Cloud.Trouble == "" ? "The online AI couldn't look at it just now." : Cloud.Trouble);
            Reply("Shall I send a picture of the \u201c" + (title.Length > 50 ? title.Substring(0, 50) + "\u2026" : title) + "\u201d window to " + who + "? Everything you can see in it goes along, because I can't take names or numbers out of a picture. Say yes to send it."); return;
        }
        string pic = Draw.Wants(text); if (pic != null) { Work(new Act("draw", pic)); return; }
        string told = Extras.Recall(text, life.S.Memories); if (told != null) { Reply("You told me: \"" + told + "\"."); return; } string old = Past.Reply(text); if (old != null) { Bubble(old, false); Aloud(old); return; } var first = Rules.Parse(text);
        var sw = System.Text.RegularExpressions.Regex.Match(text, @"^(?:turn |switch )?(on |off )?pilot(?: mode)?( on| off)?[.!]?$", System.Text.RegularExpressions.RegexOptions.IgnoreCase);
        if (sw.Success) { life.S.Pilot = !sw.Value.ToLower().Contains("off"); life.Save(); Bubble(life.S.Pilot ? "Pilot mode is on. Try: open Calculator and add 12 and 30. Press Esc twice to stop me." : "Pilot mode is off.", false); Build(); return; }
        if (!(first != null && first.Skill == "routine") && Desk.Parse(text) == null && PilotRules.Wants(text, x => Rules.Parse(x) != null)) {
            if (life.S.Pilot) { Drive(text); return; }
            var st = PilotRules.Steps(text); if (Rules.Parse(text) == null && st.Count > 0 && st[0].Kind != "open") { Bubble("I can do that in Pilot mode, where I press buttons in other apps for you. To turn it on, type: pilot mode on", false); return; }
        }
        if (first == null && !asking && Ai.Ready && Past.Leans(text) && Past.Recent().Count > 0) {   // a follow-up: work out what it means first, away from the window
            string t0 = text; asking = pet.Thinking = true; new Thread(() => { string w = Past.Whole(t0); On(() => { asking = pet.Thinking = false; if (waiting != null) { string n = waiting; waiting = null; Submit(n, waitingAloud); return; } Carry(w ?? t0); }); }) { IsBackground = true }.Start(); return;
        }
        Carry(text);
    }
    string said = "";
    void Carry(string text, bool tried = false) {
        if (!tried && !asking && Cloud.Ready && Cloud.Unsure(text)) {   // my own rules don't know this one, so ask a bigger brain first, away from the window
            bool pilotOn = life.S.Pilot; asking = pet.Thinking = true; if (life.S.Talks && aloud) { var w = new System.Windows.Forms.Timer { Interval = 700 }; string s0 = said; w.Tick += delegate { w.Dispose(); if (asking && said == s0) Voice.Filler(); }; w.Start(); }
            new Thread(() => { int mine = Ai.Turn; List<Act> p = null; try { p = Cloud.Plan(text, pilotOn); } catch (Exception) { } On(() => { asking = pet.Thinking = false; if (waiting != null) { string n = waiting; waiting = null; Submit(n, waitingAloud); return; } if (Ai.Dropped(mine)) return; if (p == null) Carry(text, true); else Finish(p); }); }) { IsBackground = true }.Start(); return;
        }
        var plan = Brain.Plan(text); if (plan.Count == 1 && plan[0].Skill == "clear") { Past.Fresh(); foreach (Control c in chat.Controls.Cast<Control>().ToArray()) c.Dispose(); chat.Controls.Clear(); Fit(); return; }
        if (plan.Count == 1 && !asking && Ai.Ready && Knack.Wonders(text, plan[0])) {   // not sure: think about which page or tool would help, away from the window
            var a0 = plan[0]; asking = pet.Thinking = true; new Thread(() => { var a1 = Knack.Better(text, a0); On(() => { asking = pet.Thinking = false; if (waiting != null) { string n = waiting; waiting = null; Submit(n, waitingAloud); return; } Finish(new List<Act> { a1 }); }); }) { IsBackground = true }.Start(); return;
        }
        Finish(plan);
    }
    void Finish(List<Act> plan) {
        foreach (var a in plan.Take(6)) {
            if (a.Skill == "said") { Reply(a.Text); continue; } if (a.Skill == "drive") { Drive(a.Text); continue; } if (a.Skill == "look") { Answer(a.Text, true); continue; }
            if (a.Skill == "ask") { Answer(a.Text); continue; } if (Extras.Slow(a, life)) { Work(a); continue; }
            if (a.Skill == "again") { string s = last; if (s == "") Reply("There's nothing to read yet."); else Voice.Say(s); continue; }
            if (a.Skill == "wake") { life.S.Listens = a.Text == "on"; life.Save(); Listen(); Reply(!life.S.Listens ? "I've stopped listening." : "Say \"Sarathi\" or \"Hey Sarathi\", then what you want."); continue; }
            string r; try { r = Pc.Do(a, life, q => MessageBox.Show(this, q, "Sarathi", MessageBoxButtons.YesNo, MessageBoxIcon.Question, MessageBoxDefaultButton.Button2) == DialogResult.Yes, pet.Trick); } catch (Exception e) { r = "That didn't work: " + e.Message; }
            Reply(r);
        }
        if (Stamp() != stamp) Build();
    }
    string last = "", queue = ""; void Aloud(string s) { last = s; if (life.S.Talks) { queue = Voice.Talking ? queue + "\n" + s : s; Voice.Say(queue); } }
    void Reply(string s) { Bubble(s, false); Past.Add(said, s); Aloud(s); }
    /// The jobs that take a moment: weather, the morning brief, the clipboard, the screen and the PC's health.
    void Work(Act a) {
        string clip = a.Skill.StartsWith("clip") ? Extras.Clip() : "", q0 = said; var b = Bubble("One moment\u2026", false);
        new Thread(() => { string r; try { r = Extras.Work(a, life, clip); } catch (Exception e) { r = "That didn't work: " + e.Message; } On(() => { if (!b.IsDisposed) Write(b, r); Past.Add(q0, a.Skill == "weather" || a.Skill == "brief" || a.Skill == "status" ? r : ""); Aloud(r); }); }) { IsBackground = true }.Start();
    }
    string voiceState = "", lesson = "";
    void Learn() {
        if (talk == null) { Bubble("Turn on listening first, then I can learn your voice.", false); return; }
        VoiceMatch.Forget(); lesson = "Say \"Hey Sarathi\" 5 times, in your normal voice."; Build();
        talk.Lesson = n => On(() => { System.Media.SystemSounds.Asterisk.Play(); lesson = n == VoiceMatch.Needed ? "" : n == 0 ? "That one sounded different. Say \"Hey Sarathi\" again." : "Got " + n + " of " + VoiceMatch.Needed + ". Say \"Hey Sarathi\" again."; Build(); });
        talk.Learning = true;
    }
    void GetVoice() { GetVoice(false); }
    void GetVoice(bool thenLearn) {
        voiceState = "Getting the voice\u2026"; Build(); DateTime shown = DateTime.MinValue;
        new Thread(() => { string bad = null; try { Pack.Install(s => { voiceState = s; if ((DateTime.Now - shown).TotalSeconds > 1) { shown = DateTime.Now; On(Build); } }); } catch (Exception e) { bad = e is System.Net.WebException ? "The download stopped. Check your internet connection and try again." : e.Message; } On(() => { voiceState = ""; Build(); if (bad != null) { Bubble(bad, false); return; } if (thenLearn) { Learn(); return; } Voice.Say("Hi, I'm Sarathi. This is my new voice."); Listen(); }); }) { IsBackground = true }.Start();
    }
    Talk talk;
    void Words0(string s) { hearing = s; Fx.Glow(s != null); if (s != null && s != "") { ask.Text = s; ask.SelectionStart = s.Length; } else if (s == null) ask.Text = ""; Hint(s == null ? "Ask, or say what to do" : "Listening\u2026"); }
    string hearing; void Hint(string s) { SendMessage(ask.Handle, 0x1501, (IntPtr)1, s); }
    // --- "Hey Sarathi": opens this window, starts Windows' voice typing, and sends it when you stop talking
    Ear ear; bool heard; System.Windows.Forms.Timer hush; string typed = ""; DateTime since;
    public void Listen() {
        if (ear != null) { ear.Dispose(); ear = null; } if (talk != null) { var old = talk; talk = null; Voice.Finished = () => { }; ThreadPool.QueueUserWorkItem(z => old.Dispose()); Words0(null); } if (!life.S.Listens || Pinned || Pet.Locked) return;
        if (Pack.Ready) try { talk = new Talk { Woke = () => On(() => { System.Media.SystemSounds.Asterisk.Play(); pet.Burst(); if (life.S.Talks) Voice.Warm(); Ai.Warm(); Pop(); }), Refused = () => On(() => { if (byVoice && !asking && !Voice.Talking) Hide(); }), Words = s => On(() => Words0(s)), Heard = s => On(() => { Pop(); Submit(s, true); }) }; talk.Start(); var mine = talk; Voice.Finished = () => { if (talk == mine) mine.Now(); }; return; } catch (Exception e) { talk = null; life.S.Listens = false; life.Save(); Bubble("I can't listen right now. " + (e is InvalidOperationException ? "Is a microphone connected, and allowed in Settings, Privacy?" : e.Message), false); return; }
        try { ear = new Ear { Woke = () => On(() => { System.Media.SystemSounds.Asterisk.Play(); pet.Burst(); if (!Visible) Open(); ask.Text = typed = ""; ask.Focus(); heard = true; since = DateTime.Now; var t = new System.Windows.Forms.Timer { Interval = 350 }; t.Tick += delegate { t.Dispose(); if (ask.Focused) Ear.VoiceTyping(); }; t.Start(); }) }; ear.Start(); }
        catch (Exception e) { life.S.Listens = false; life.Save(); Bubble("I can't listen right now. " + (e is InvalidOperationException ? "Is a microphone connected, and allowed in Settings, Privacy?" : e.Message), false); return; }
        if (hush == null) { hush = new System.Windows.Forms.Timer { Interval = 300 }; hush.Tick += delegate { if (!heard) return; if (ask.Text != typed) { typed = ask.Text; since = DateTime.Now; } double q = (DateTime.Now - since).TotalSeconds; if (typed.Trim() != "" && q > 2) { string s = typed; ask.Text = ""; Submit(s); } else if (q > 15) heard = false; }; hush.Start(); }
    }
    void Answer(string q, bool must = false) {
        bool web = life.S.Web && (must || Web.Wants(q) && (Past.Recent().Count == 0 || !Past.Leans(q)));
        if (!web && !Ai.CanAnswer) { Bubble("I need my offline AI to answer that. Open the AI tab to get it, or type \"search " + (q.Length > 40 ? "\u2026" : q) + "\" to look it up.", false); return; }
        if (asking) { Bubble("One question at a time, please. I'm still thinking.", false); return; }
        string q0 = said; asking = pet.Thinking = true; thinking = Bubble(web ? "Looking it up online\u2026" : Cloud.Ready ? "Thinking\u2026" : "Thinking\u2026 (free, on this PC)", false); var b = thinking; DateTime shown = DateTime.MinValue; bool stream = life.S.Talks && !Voice.Talking;
        if (stream && aloud) { var w = new System.Windows.Forms.Timer { Interval = 700 }; w.Tick += delegate { w.Dispose(); if (asking && thinking == b) Voice.Filler(); }; w.Start(); }
        Action<string> live = s => { if ((DateTime.Now - shown).TotalMilliseconds < 90) return; shown = DateTime.Now; On(() => { if (b.IsDisposed) return; Write(b, s); if (stream && asking && thinking == b) Voice.Follow(s, false); }); };
        new Thread(() => { List<Note> links = null; string a; try { a = Think(q, web, live, out links); } catch (Exception e) { a = e is System.Net.WebException ? "The AI stopped. Please try again." : e.Message; } On(() => { asking = pet.Thinking = false; Past.Add(q0, a); if (!b.IsDisposed) { Write(b, a); if (stream) { last = a; Voice.Follow(a, true); } else Aloud(a); if (links != null) Sources(links); } if (waiting != null) { string w = waiting; waiting = null; Submit(w, waitingAloud); } }); }) { IsBackground = true }.Start();
    }
    /// The web first, then the AI's own memory. Without the AI, the best passage found is still an answer.
    public static int Room = 900;   // how much the AI has to read first: less is quicker
    public static string Think(string q, bool web, Action<string> live, out List<Note> links) {
        links = null; Found f = null; bool news = Web.NewsTopic(q) != null;
        if (web) try { f = Web.Look(q, Room); } catch (Exception) { if (news) return "I couldn't reach the news. Check your internet connection, or try again in a minute."; if (!Ai.CanAnswer) return "I couldn't look that up just now. Check your internet connection, or try again in a minute."; }
        if (f != null && f.Ready != null) { links = f.Notes; return f.Ready; }
        if (f == null || f.Notes.Count == 0) { if (Ai.CanAnswer) { string why = !web ? "" : f == null ? "I couldn't look that up just now, so this is from memory. " : "I didn't find that online, so this is from memory. "; return why + Ai.Ask(q, s => live(why + s)); } return "I couldn't find that. Try: search " + q; }
        links = f.Notes.Take(3).ToList(); string first = f.Notes[0].Text.Split('\n')[0], a = "The closest I found: " + first;
        if (Ai.CanAnswer) try { a = Ai.Ask(q, live, f.Notes); if (a == null) { const string own = "I didn't find that online, so this is from memory. "; a = own + Ai.Ask(q, s => live(own + s)); } } catch (Exception) { a = "The closest I found: " + first; }
        return a + (f.Warning == null ? "" : "\n" + f.Warning);
    }
    void Sources(List<Note> n) {
        foreach (var x in n) {
            Uri u; if (!Uri.TryCreate(x.Url, UriKind.Absolute, out u) || u.Scheme != "http" && u.Scheme != "https") continue; string go = u.AbsoluteUri;
            var l = new LinkLabel { Text = x.Title + ", " + u.Host, Font = Ui.F(11), LinkColor = Ui.Dark ? Ui.Accent : Color.FromArgb(88, 62, 170), ActiveLinkColor = Ui.Text0, AutoEllipsis = true, UseMnemonic = false, Bounds = new Rectangle(Ui.S(8), chat.Controls.Cast<Control>().Max(c => c.Bottom) + Ui.S(3), chat.Width - Ui.S(40), Ui.S(18)) };
            l.LinkClicked += delegate { try { System.Diagnostics.Process.Start(go); } catch (Exception) { } }; chat.Controls.Add(l); Fit(); chat.ScrollControlIntoView(l);
        }
    }
}
}
