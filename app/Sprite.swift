import SwiftUI

/// The helper character, as rectangles on a 16 x 16 grid (origin top left), so the panel,
/// the roaming pet and the menu bar icon all draw the same thing.
enum Mood { case stand, walk, work, sleep, happy, alert, held, dance, juggle, trip }

struct Px { let x, y, w, h: Double; let c: Color }

enum Sprite {
    static let palette: [Color] = [
        Color(red: 0.87, green: 0.47, blue: 0.34), Color(red: 0.36, green: 0.61, blue: 0.86),
        Color(red: 0.45, green: 0.70, blue: 0.47), Color(red: 0.73, green: 0.55, blue: 0.85),
        Color(red: 0.90, green: 0.68, blue: 0.30), Color(red: 0.33, green: 0.69, blue: 0.69)]
    static let ink = Color(red: 0.14, green: 0.11, blue: 0.12)

    static func pixels(_ mood: Mood, t: Double, dir: Double = 1, color: Color, worried: Bool = false,
                       outfit: Outfit = .none, headphones: Bool = false) -> [Px] {
        var p: [Px] = []
        let step = Int(t * 8)
        let sway = mood == .dance ? (step / 2 % 2 == 0 ? -1.0 : 1.0) : 0
        func add(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ c: Color) { p.append(Px(x: x + sway, y: y, w: w, h: h, c: c)) }
        var b = 0.0  // body offset
        switch mood {
        case .walk: b = step % 2 == 0 ? 0 : -0.5
        case .happy, .alert: b = -abs(sin(t * 7)) * 1.5
        case .sleep: b = sin(t * 1.6) > 0 ? 1.5 : 1.2
        case .work: b = 0.5
        case .dance: b = step % 2 == 0 ? 0 : -1
        case .trip: b = 2.6
        case .juggle: b = step % 2 == 0 ? 0 : 0.3
        default: b = sin(t * 2.4) > 0 ? 0 : 0.3
        }
        // legs
        switch mood {
        case .walk:
            let a = step % 4 < 2
            add(5, 11, 2, a ? 3 : 2.2, color); add(9, 11, 2, a ? 2.2 : 3, color)
        case .held:
            let s = sin(t * 9) * 0.6
            add(5 + s, 12, 1.6, 2.6, color); add(9.4 + s, 12, 1.6, 2.6, color)
        case .sleep, .trip: break
        default: add(5, 12 + min(b, 0), 2, 2, color); add(9, 12 + min(b, 0), 2, 2, color)
        }
        // antenna, lit while working; a hat covers it
        if ![.santa, .party, .wizard, .crown, .cap].contains(outfit) {
        let tip = mood == .work && step % 4 < 2 ? Color(red: 1, green: 0.84, blue: 0.35) : color
        add(7.5, 3.4 + b, 1, 1.8, color); add(7, 1.8 + b, 2, 1.8, tip)
        }
        // body
        add(4, 5 + b, 8, 1, color); add(3, 6 + b, 10, 5, color); add(4, 11 + b, 8, 1, color)
        // arms
        switch mood {
        case .work:
            add(2, 8.6 + (step % 2 == 0 ? 0 : 0.7), 1, 2, color); add(13, 8.6 + (step % 2 == 0 ? 0.7 : 0), 1, 2, color)
        case .dance:
            let up = step / 2 % 2 == 0
            add(2, (up ? 4.6 : 8) + b, 1, 2.4, color); add(13, (up ? 8 : 4.6) + b, 1, 2.4, color)
        case .juggle:
            let up = step % 4 < 2
            add(2, (up ? 6.4 : 7.6) + b, 1, 2, color); add(13, (up ? 7.6 : 6.4) + b, 1, 2, color)
            for i in 0..<3 {  // three balls, hand to hand
                let f = (t * 0.9 + Double(i) / 3).truncatingRemainder(dividingBy: 1), there = (Int(t * 0.9 + Double(i) / 3) % 2 == 0)
                add(there ? 1.6 + 11.4 * f : 13 - 11.4 * f, 5.5 - 30 * f * (1 - f), 1.5, 1.5, palette[(i * 2 + 1) % palette.count])
            }
        case .trip: add(1, 10 + b, 2, 1, color); add(13, 10 + b, 2, 1, color)
        case .happy, .held: add(2, 5 + b, 1, 2.4, color); add(13, 5 + b, 1, 2.4, color)
        case .alert: add(2, 8 + b, 1, 2, color); add(13, (step % 2 == 0 ? 4 : 5) + b, 1, 2.6, color)
        default: add(2, 8 + b, 1, 2, color); add(13, 8 + b, 1, 2, color)
        }
        // eyes
        let look = mood == .walk ? dir : 0
        let blink = t.truncatingRemainder(dividingBy: 3.7) < 0.14
        for x in [5.2 + look, 9.6 + look] {
            if mood == .sleep || blink { add(x, 8.4 + b, 1.4, 0.5, ink) }
            else if mood == .trip { add(x, 7.4 + b, 0.5, 0.5, ink); add(x + 0.9, 7.4 + b, 0.5, 0.5, ink); add(x + 0.45, 7.85 + b, 0.5, 0.5, ink); add(x, 8.3 + b, 0.5, 0.5, ink); add(x + 0.9, 8.3 + b, 0.5, 0.5, ink) }
            else if mood == .happy || mood == .dance || mood == .juggle { add(x, 7.4 + b, 0.5, 0.8, ink); add(x + 0.4, 7 + b, 0.6, 0.6, ink); add(x + 0.9, 7.4 + b, 0.5, 0.8, ink) }
            else { add(x, 7.2 + b, 1.2, mood == .held ? 2.4 : 2, ink) }
        }
        wear(outfit, b: b, look: look, t: t, add)
        if headphones {
            let d = Color(white: 0.22), m = Color(white: 0.55)
            if ![.santa, .party, .wizard, .crown, .cap].contains(outfit) { add(3.4, 4.2 + b, 9.2, 0.9, d) }
            add(1.9, 6.4 + b, 1.7, 3.2, d); add(12.4, 6.4 + b, 1.7, 3.2, d); add(1.5, 7 + b, 0.6, 2, m); add(13.9, 7 + b, 0.6, 2, m)
        }
        if mood == .work {  // laptop, seen from behind
            add(4, 10.4, 8, 3.2, Color(white: 0.80)); add(3.4, 13.6, 9.2, 0.6, Color(white: 0.62)); add(7.5, 11.6, 1, 0.9, Color(white: 0.97))
        }
        if worried && mood != .sleep {
            add(12.2, 5.4 + (t * 2).truncatingRemainder(dividingBy: 2.4), 0.9, 1.3, Color(red: 0.45, green: 0.75, blue: 1))
        }
        return p
    }

    private static func wear(_ o: Outfit, b: Double, look: Double, t: Double, _ add: (Double, Double, Double, Double, Color) -> Void) {
        let red = Color(red: 0.80, green: 0.16, blue: 0.18), white = Color(white: 0.96), gold = Color(red: 0.97, green: 0.77, blue: 0.24)
        let navy = Color(red: 0.24, green: 0.24, blue: 0.55), pink = Color(red: 0.93, green: 0.35, blue: 0.60), blue = Color(red: 0.22, green: 0.45, blue: 0.80)
        switch o.worn {
        case .santa:
            add(4, 3 + b, 8, 2, red); add(5.2, 1.6 + b, 6.4, 1.6, red); add(7, 0.4 + b, 5, 1.4, red)
            add(11.6, 0.6 + b, 1.9, 1.9, white); add(3.4, 4.5 + b, 9.2, 1.4, white)
        case .party:
            add(5, 3.8 + b, 6, 1.4, pink); add(5.8, 2.4 + b, 4.4, 1.5, gold); add(6.6, 1 + b, 2.8, 1.5, pink); add(7.4, -0.4 + b, 1.2, 1.5, gold)
        case .wizard:
            add(2.4, 4.4 + b, 11.2, 1, navy); add(4.4, 2.8 + b, 7.2, 1.7, navy); add(5.6, 1.2 + b, 5, 1.7, navy); add(7, -0.4 + b, 3.6, 1.7, navy)
            add(6.2, 3 + b, 1, 1, gold); add(8.8, 1.7 + b, 0.8, 0.8, gold)
        case .crown:
            add(4, 3.4 + b, 8, 1.9, gold); add(4, 1.9 + b, 1.5, 1.6, gold); add(7.25, 1.5 + b, 1.5, 2, gold); add(10.5, 1.9 + b, 1.5, 1.6, gold)
            add(7.5, 3.9 + b, 1, 1, red); add(5, 3.9 + b, 0.8, 0.8, blue); add(10.2, 3.9 + b, 0.8, 0.8, blue)
        case .cap: add(4.4, 2.8 + b, 7.2, 2.4, blue); add(look < 0 ? 0.8 : 11, 4.3 + b, 4.2, 0.9, blue); add(7.4, 2.2 + b, 1.2, 0.7, white)
        case .shades:
            add(4.4 + look, 7 + b, 3, 2.1, ink); add(8.8 + look, 7 + b, 3, 2.1, ink); add(3 , 7 + b, 10, 0.7, ink); add(4.9 + look, 7.4 + b, 0.7, 0.7, Color(white: 0.6)); add(9.3 + look, 7.4 + b, 0.7, 0.7, Color(white: 0.6))
        case .scarf: add(2.8, 10 + b, 10.4, 1.5, red); add(10, 11 + b, 1.9, 2.4, red); add(10, 12.4 + b, 1.9, 0.5, white); add(5, 10 + b, 0.7, 1.5, white); add(8, 10 + b, 0.7, 1.5, white)
        case .none, .auto: break
        }
    }

    static func draw(_ ctx: inout GraphicsContext, _ pixels: [Px], at o: CGPoint, scale s: Double) {
        for q in pixels {
            ctx.fill(Path(CGRect(x: o.x + q.x * s, y: o.y + q.y * s, width: q.w * s + 0.3, height: q.h * s + 0.3)), with: .color(q.c))
        }
    }

    /// Little marks that float up from the head: Z while asleep, code while working.
    static func floaters(_ ctx: inout GraphicsContext, _ mood: Mood, t: Double, at o: CGPoint, scale s: Double) {
        let marks: [String]
        switch mood {
        case .sleep: marks = ["z", "z"]
        case .work: marks = ["{ }", "</>"]
        case .happy: marks = ["♥", "♥"]
        case .alert: marks = ["!"]
        case .dance: marks = ["♪", "♫"]
        case .trip: marks = ["✦", "✦", "✦"]
        default: return
        }
        for (i, m) in marks.enumerated() {
            let f = (t * 0.45 + Double(i) / Double(marks.count)).truncatingRemainder(dividingBy: 1)
            var c = ctx
            c.opacity = sin(f * .pi) * 0.85
            let tint: Color = mood == .happy ? .pink : mood == .alert || mood == .trip ? .orange : .secondary
            c.draw(Text(m).font(.system(size: s * 2.4, weight: .bold, design: .monospaced)).foregroundColor(tint),
                   at: CGPoint(x: o.x + s * (12 + sin(f * 5 + Double(i)) * 1.2 + Double(i) * 1.5), y: o.y + s * (3.5 - f * 4.5)))
        }
    }
}
