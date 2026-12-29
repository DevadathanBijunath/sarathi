using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Automation;

namespace Sarathi {
/// Decides how to colour a drawing in, before the first line is drawn. It draws the lines in memory, finds the closed shapes, and picks a colour and a safe spot to click in each.
public static class Colour {
    // Paint's own colours, in the order they stand in its window.
    const int Black = 0, Grey = 1, DarkRed = 2, Red = 3, Orange = 4, Yellow = 5, Green = 6, Blue = 7, Indigo = 8, Purple = 9, White = 10, Pale = 11, Brown = 12, Rose = 13, Gold = 14, Cream = 15, Lime = 16, Sky = 17, Steel = 18, Lavender = 19;
    public class Spot { public Point At; public int Ink, Size; }
    public class Plan { public List<Spot> Spots = new List<Spot>(); public int Ink = Black; public bool Ground; public int Closed; }

    /// Spots that are always the same colour, in the picture's own measure.
    static readonly Dictionary<string, float[][]> Set = new Dictionary<string, float[][]> {
        {"house", new[] { new float[]{12,8,Red}, new float[]{17,5.6f,DarkRed}, new float[]{12,12.5f,Cream}, new float[]{11,18,Brown}, new float[]{6.75f,13.75f,Blue}, new float[]{8.25f,13.75f,Blue}, new float[]{6.75f,15.25f,Blue}, new float[]{8.25f,15.25f,Blue}, new float[]{16.25f,13.75f,Blue}, new float[]{17.75f,13.75f,Blue}, new float[]{16.25f,15.25f,Blue}, new float[]{17.75f,15.25f,Blue} }},
        {"tree", new[] { new float[]{12,9,Green}, new float[]{12,18,Brown} }}, {"smiley face", new[] { new float[]{12,5,Yellow} }}, {"star", new[] { new float[]{12,12,Gold} }}, {"sun", new[] { new float[]{12,12,Yellow} }}, {"heart", new[] { new float[]{12,12,Red} }},
    };
    static readonly string[] Words = { "cat|kitten|tiger|lion|fox|giraffe|pumpkin|carrot|orange|basketball|goldfish|clownfish", "dog|puppy|bear|horse|monkey|owl|deer|cow|acorn|guitar|cookie|coffee|chocolate|bread|squirrel|camel|kangaroo", "dino|dinosaur|frog|turtle|dragon|crocodile|alligator|snake|cactus|leaf|plant|tractor|caterpillar|cucumber|broccoli|lizard|alien", "fish|shark|whale|dolphin|bird|penguin|boat|ship|submarine|umbrella|water|raindrop|plane|airplane|helicopter", "pig|flamingo|cake|cupcake|ice cream|rose|flower|donut|doughnut|octopus|bow|unicorn|lollipop|candy|princess", "car|truck|bus|apple|strawberry|cherry|cherries|rocket|fire|ladybug|mushroom|bike|bicycle|train|gift|present|robin|santa", "duck|chick|bee|banana|lemon|cheese|sun|star|moon|crown|trophy|key|lightning|pencil|bulb|sunflower|giraffe", "elephant|mouse|rat|robot|hippo|rhino|koala|castle|computer|laptop|phone|camera|clock|sword|knight|spoon", "butterfly|grapes|wizard|witch|jellyfish|eggplant|balloon|parrot|kite|rainbow" };
    static readonly int[][] Sets = { new[]{Orange,Cream,Rose,Gold}, new[]{Brown,Cream,Gold,Rose}, new[]{Green,Lime,Yellow,Orange}, new[]{Blue,Sky,Cream,Orange}, new[]{Rose,Cream,Yellow,Lavender}, new[]{Red,Sky,Yellow,Orange}, new[]{Yellow,Orange,Cream,Gold}, new[]{Steel,Sky,Pale,Yellow}, new[]{Purple,Gold,Rose,Blue} };
    static int[] For(string x) { for (int i = 0; i < Words.Length; i++) if (Regex.IsMatch(x, @"\b(?:" + Words[i] + @")s?\b")) return Sets[i]; int h = 0; foreach (char c in x) h = h * 31 + c & 0xffff; return Sets[h % Sets.Length]; }
    static readonly Regex Space = new Regex(@"\b(?:rocket|space ?ship|ufo|alien|planet|moon|satellite|astronaut|star|owl|bat|ghost)s?\b"), Land = new Regex(@"\b(?:house|home|tree|flower|castle|car|truck|bus|tractor|train|bike|bicycle|cactus|mushroom|snowman|tent|barn|church)s?\b"), Air = new Regex(@"\b(?:sun|cat|dog|dino|dinosaur|horse|cow|pig|bird|plane|airplane|helicopter|balloon|kite|butterfly|bee|cloud|rainbow|boat|ship|umbrella)s?\b");
    public static bool Stands(string x) { return Land.IsMatch(x); }

    /// Lines are in pixels, measured from the page's own corner. Ground is how far down the grass begins, or -1.
    public static Plan Of(string x, List<Point[]> lines, Size page, Func<float, float, Point> place, int ground) {
        int w = page.Width, h = page.Height; var plan = new Plan { Ground = ground > 0 }; var at = new int[w * h];
        using (var b = new Bitmap(w, h, PixelFormat.Format32bppRgb)) {
            using (var g = Graphics.FromImage(b)) using (var pen = new Pen(Color.Black, 4) { StartCap = LineCap.Round, EndCap = LineCap.Round, LineJoin = LineJoin.Round }) { g.Clear(Color.White); foreach (var l in lines) if (l.Length > 1) g.DrawLines(pen, l); if (ground > 0) g.DrawLine(pen, -5, ground, w + 5, ground); }
            var d = b.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, b.PixelFormat); var px = new int[w * h]; for (int y = 0; y < h; y++) Marshal.Copy(IntPtr.Add(d.Scan0, y * d.Stride), px, y * w, w); b.UnlockBits(d); for (int i = 0; i < px.Length; i++) at[i] = (px[i] & 0xff) < 128 ? -1 : 0;
        }
        // how far each place is from the nearest line
        var far = new int[w * h]; for (int y = 0; y < h; y++) for (int i = 0; i < w; i++) { int p = y * w + i; far[p] = at[p] < 0 ? 0 : Math.Min(i == 0 ? 1 : far[p - 1] + 1, y == 0 ? 1 : far[p - w] + 1); } for (int y = h - 1; y >= 0; y--) for (int i = w - 1; i >= 0; i--) { int p = y * w + i; if (at[p] >= 0) far[p] = Math.Min(far[p], Math.Min(i == w - 1 ? 1 : far[p + 1] + 1, y == h - 1 ? 1 : far[p + w] + 1)); }
        // every shape, its size, its safest spot, and whether it reaches the edge of the page
        int n = 0; var size = new List<int> { 0 }; var spot = new List<int> { 0 }; var edge = new List<bool> { false }; var todo = new Stack<int>();
        for (int s = 0; s < at.Length; s++) { if (at[s] != 0) continue; n++; int c = 0, best = s; bool e = false; at[s] = n; todo.Push(s); while (todo.Count > 0) { int p = todo.Pop(), i = p % w, y = p / w; c++; if (far[p] > far[best]) best = p; if (i == 0 || y == 0 || i == w - 1 || y == h - 1) e = true; if (i > 0 && at[p - 1] == 0) { at[p - 1] = n; todo.Push(p - 1); } if (i < w - 1 && at[p + 1] == 0) { at[p + 1] = n; todo.Push(p + 1); } if (y > 0 && at[p - w] == 0) { at[p - w] = n; todo.Push(p - w); } if (y < h - 1 && at[p + w] == 0) { at[p + w] = n; todo.Push(p + w); } } size.Add(c); spot.Add(best); edge.Add(e); }
        Action<int, int> add = (k, ink) => { if (far[spot[k]] >= 4) plan.Spots.Add(new Spot { At = new Point(spot[k] % w, spot[k] / w), Ink = ink, Size = size[k] }); };
        var inside = Enumerable.Range(1, n).Where(k => !edge[k] && size[k] > 60).OrderByDescending(k => size[k]).Take(36).ToList(); plan.Closed = inside.Count; float[][] fixedOnes; var done = new HashSet<int>();
        if (Set.TryGetValue(x, out fixedOnes)) foreach (var f in fixedOnes) { var p = place(f[0], f[1]); if (p.X < 0 || p.Y < 0 || p.X >= w || p.Y >= h) continue; int k = at[p.Y * w + p.X]; if (k > 0 && !edge[k] && done.Add(k)) add(k, (int)f[2]); }
        var set = For(x); if (fixedOnes == null) for (int i = 0; i < inside.Count; i++) add(inside[i], i == 0 || size[inside[i]] * 1.3 > size[inside[0]] ? set[0] : set[1 + (i - 1) % (set.Length - 1)]);
        if (inside.Count == 0) { plan.Ink = set[0] == Yellow ? Orange : set[0]; }   // nothing to fill in, so the lines themselves get the colour
        plan.Spots = plan.Spots.OrderBy(s => s.Ink).ToList();
        int back = Space.IsMatch(x) ? Indigo : Land.IsMatch(x) || Air.IsMatch(x) ? Sky : set[0] == Yellow || set[0] == Orange || set[0] == Brown ? Sky : Cream; if (plan.Ink == back) back = Cream;
        foreach (int k in Enumerable.Range(1, n).Where(k => edge[k] && size[k] > 400).OrderByDescending(k => size[k]).Take(8)) add(k, ground > 0 && spot[k] / w > ground ? Lime : back);
        return plan;
    }

    /// Where Paint's Fill button and its twenty colours are. Null if this Paint looks different: then the picture stays in black and white.
    public class Tools { public Point Fill; public Point[] Inks; }
    public static Tools Find(IntPtr win) {
        try {
            var c = new CacheRequest(); c.Add(AutomationElement.NameProperty); c.Add(AutomationElement.BoundingRectangleProperty); c.Add(AutomationElement.ControlTypeProperty); AutomationElementCollection all;
            using (c.Activate()) all = AutomationElement.FromHandle(win).FindAll(TreeScope.Descendants, new OrCondition(new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.ListItem), new PropertyCondition(AutomationElement.NameProperty, "Fill")));
            Func<AutomationElement, Point> mid = e => { var r = e.Cached.BoundingRectangle; return r.IsEmpty ? Point.Empty : new Point((int)(r.X + r.Width / 2), (int)(r.Y + r.Height / 2)); };
            var l = all.Cast<AutomationElement>().ToList(); var fill = l.FirstOrDefault(e => e.Cached.ControlType == ControlType.Button); int i = l.FindIndex(e => e.Cached.ControlType == ControlType.ListItem && e.Cached.Name == "Black"); if (fill == null || i < 0 || i + 20 > l.Count) return null;
            var t = new Tools { Fill = mid(fill), Inks = l.Skip(i).Take(20).Select(mid).ToArray() }; return t.Fill.IsEmpty || t.Inks.Any(p => p.IsEmpty) || l[i + 3].Cached.Name != "Red" ? null : t;
        } catch (ElementNotAvailableException) { return null; } catch (COMException) { return null; } catch (InvalidOperationException) { return null; }
    }
}
}
