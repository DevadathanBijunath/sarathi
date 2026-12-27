import SwiftUI

/// Sarathi, a small genie with a turban and a wispy tail, as rectangles on a 16 x 16 grid (origin top left), so the panel,
/// the roaming pet and the menu bar icon all draw the same thing.
enum Mood { case stand, walk, work, sleep, happy, alert, held, dance, juggle, trip }

struct Px { let x, y, w, h: Double; let c: Color }

enum Sprite {
    static let palette: [Color] = [Color(red: 0.55, green: 0.42, blue: 0.88), Color(red: 0.36, green: 0.61, blue: 0.86), Color(red: 0.45, green: 0.70, blue: 0.47), Color(red: 0.89, green: 0.49, blue: 0.67), Color(red: 0.90, green: 0.68, blue: 0.30), Color(red: 0.33, green: 0.69, blue: 0.69)]
    static let ink = Color(red: 0.14, green: 0.11, blue: 0.12)
    static let cloth = Color(red: 1, green: 0.93, blue: 0.70), gold = Color(red: 0.97, green: 0.77, blue: 0.24), shade = Color.black.opacity(0.16)
    static let hats: [Outfit] = [.santa, .party, .wizard, .crown, .cap]

    static func pixels(_ mood: Mood, t: Double, dir: Double = 1, color: Color, worried: Bool = false,
                       outfit: Outfit = .none, headphones: Bool = false) -> [Px] {
        var p: [Px] = []
        let step = Int(t * 8)
        let sway = mood == .dance ? (step / 2 % 2 == 0 ? -1.0 : 1.0) : 0
        func add(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ c: Color) { p.append(Px(x: x + sway, y: y, w: w, h: h, c: c)) }
        // it floats, so every pose bobs a little
        var b = sin(t * 2.6) * 0.5 - 0.5, leftUp = false, rightUp = false, leftY = 9.4, rightY = 9.4
        switch mood {
        case .happy: b = -abs(sin(t * 6)) * 1.5; leftUp = true; rightUp = true; leftY = 8.6; rightY = 8.6
        case .held: leftUp = true; rightUp = true; leftY = 8.6; rightY = 8.6
        case .alert: b = -abs(sin(t * 7)) * 1.2; rightUp = true; rightY = step % 2 == 0 ? 8 : 8.7
        case .sleep: b = sin(t * 1.6) > 0 ? 3.4 : 3.1
        case .work: b = 0; leftY = step % 2 == 0 ? 9 : 9.5; rightY = step % 2 == 0 ? 9.5 : 9
        case .dance: b = step % 2 == 0 ? 0 : -1; leftUp = step / 2 % 2 == 0; rightUp = !leftUp; leftY = leftUp ? 8.4 : 9.4; rightY = rightUp ? 8.4 : 9.4
        case .juggle: b = 0; leftUp = true; rightUp = true; leftY = step % 4 < 2 ? 8.4 : 9; rightY = step % 4 < 2 ? 9 : 8.4
            for i in 0..<3 {  // three balls, hand to hand
                let f = (t * 0.9 + Double(i) / 3).truncatingRemainder(dividingBy: 1), there = (Int(t * 0.9 + Double(i) / 3) % 2 == 0)
                add(there ? 1.6 + 11.4 * f : 13 - 11.4 * f, 5.5 - 30 * f * (1 - f), 1.5, 1.5, palette[(i * 2 + 1) % palette.count])
            }
        case .trip: b = 0.6
        default: break
        }
        let look = mood == .walk ? dir * 0.8 : 0, napping = mood == .sleep, dizzy = mood == .trip, wide = mood == .trip, joyful = [.happy, .dance, .juggle].contains(mood)
        let closed = napping || t.truncatingRemainder(dividingBy: 3.7) < 0.14, hat = hats.contains(outfit)
        let skin = color.mix(with: .white, by: 0.48), dark = Color(red: 0.72, green: 0.52, blue: 0.12), red = Color(red: 0.86, green: 0.22, blue: 0.32), white = Color.white
        let teal = Color(red: 0.10, green: 0.62, blue: 0.60), blush = Color(red: 1, green: 0.52, blue: 0.62)
        // a wispy tail instead of legs, or the lamp while napping
        let w = sin(t * 3) * 0.5
        if (napping) {
            add(5.4, 15 , 5.2, 0.7, dark); add(3.6, 12.6, 8.8, 2.4, gold); add(12, 12.2, 2, 1.2, gold); add(13.6, 11.5, 1.3, 1, gold)
            add(1.7, 12.6, 1.9, 0.6, gold); add(1.7, 13.2, 0.6, 1.2, gold); add(2.3, 14.2, 1.3, 0.6, gold); add(4.4, 13, 3, 0.5, cloth)
        } else {
            add(5.2, 12 + b, 5.6, 1, skin); add(6 + w * 0.3, 13 + b, 4, 0.9, skin); add(7 + w * 0.6, 13.9 + b, 2.4, 0.8, skin)
            add(8 + w, 14.7 + b, 2, 0.7, skin); add(9.8 + w, 14 + b, 0.8, 0.9, skin)
            add(4.6, 9.4 + b, 6.8, 2.2, skin); add(4.6, 9.4 + b, 1.9, 2.2, color); add(9.5, 9.4 + b, 1.9, 2.2, color); add(4.4, 11.4 + b, 7.2, 0.9, gold); add(7.4, 11.4 + b, 1.2, 0.9, red)
        }
        // a big round head with gold earrings
        add(4.4, 4.4 + b, 7.2, 0.7, skin); add(3.6, 5 + b, 8.8, 4, skin); add(4.4, 9 + b, 7.2, 0.6, skin)
        add(2.9, 6.6 + b, 0.7, 1.4, skin); add(12.4, 6.6 + b, 0.7, 1.4, skin); add(2.9, 8 + b, 0.7, 0.7, gold); add(12.4, 8 + b, 0.7, 0.7, gold)
        // turban with a jewel and a feather; a hat takes its place
        if (!hat) {
            add(8.7 + w * 0.4, -0.6 + b, 1, 2.2, teal); add(9.2 + w * 0.6, -1.3 + b, 1.3, 1.4, teal); add(9.5 + w * 0.6, -1 + b, 0.6, 0.6, gold)
            add(5.4, 1.2 + b, 5.2, 0.9, color); add(4, 2 + b, 8, 1.3, color); add(3.2, 3.2 + b, 9.6, 1.6, color)
            add(4.6, 2.5 + b, 2.6, 0.5, shade); add(9, 2.5 + b, 2.4, 0.5, shade); add(3.6, 3.9 + b, 2.8, 0.5, shade); add(9.6, 3.9 + b, 2.8, 0.5, shade)
            add(7.2, 2.6 + b, 1.6, 1.6, gold); add(7.65, 3.05 + b, 0.7, 0.7, red)
        }
        // arms with gold cuffs
        if (!napping) {
            for left in [true, false] {
                let x = left ? 3.1 : 11.6, up = left ? leftUp : rightUp, y = (left ? leftY : rightY) + b
                if (wide) { add(left ? 2 : 11.6, 10 + b, 2.4, 1.2, skin); add(left ? 1.4 : 14, 9.9 + b, 0.6, 1.4, gold); add(left ? 0.4 : 14.6, 10 + b, 1, 1.2, skin) }
                else { add(x, y, 1.3, 1.6, skin); add(x - 0.1, up ? y - 0.6 : y + 1.6, 1.5, 0.6, gold); add(x, up ? y - 1.6 : y + 2.2, 1.3, 1, skin) }
            }
        }
        // big eyes, pink cheeks and a small smile
        for x in [5.1 + look, 9.5 + look] {
            if (closed) { add(x, 7.2 + b, 1.4, 0.4, ink) }
            else if (dizzy) { add(x, 6.4 + b, 0.5, 0.5, ink); add(x + 0.9, 6.4 + b, 0.5, 0.5, ink); add(x + 0.45, 6.85 + b, 0.5, 0.5, ink); add(x, 7.3 + b, 0.5, 0.5, ink); add(x + 0.9, 7.3 + b, 0.5, 0.5, ink) }
            else if (joyful) { add(x, 6.8 + b, 0.5, 0.8, ink); add(x + 0.45, 6.4 + b, 0.55, 0.5, ink); add(x + 0.95, 6.8 + b, 0.5, 0.8, ink) }
            else { add(x, 6 + b, 1.4, 1.9, ink); add(x + 0.2, 6.2 + b, 0.6, 0.6, white); add(x + 0.8, 7.2 + b, 0.35, 0.35, white) }
        }
        add(4 + look * 0.6, 8 + b, 1.2, 0.6, blush); add(10.8 + look * 0.6, 8 + b, 1.2, 0.6, blush)
        add(7.1 + look, 8.3 + b, 1.8, 0.4, ink); add(6.8 + look, 8 + b, 0.4, 0.4, ink); add(8.8 + look, 8 + b, 0.4, 0.4, ink)
        // two sparkles that come and go
        if (sin(t * 2) > 0.3) { add(1, 3, 0.4, 1.2, gold); add(0.6, 3.4, 1.2, 0.4, gold) }
        if (sin(t * 2 + 2.4) > 0.3) { add(14.2, 6, 0.4, 1.2, gold); add(13.8, 6.4, 1.2, 0.4, gold) }
        wear(outfit, b: b, look: look, t: t, add)
        if headphones {
            let d = Color(white: 0.22), m = Color(white: 0.55)
add(2.2, 5.8 + b, 1.5, 3, d); add(12.3, 5.8 + b, 1.5, 3, d); add(1.8, 6.4 + b, 0.6, 1.8, m); add(13.6, 6.4 + b, 0.6, 1.8, m)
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
            add(3.4, 6.1 + b, 9.2, 0.6, ink); add(4.5 + look, 6.1 + b, 3, 1.9, ink); add(8.6 + look, 6.1 + b, 3, 1.9, ink)
            add(5 + look, 6.5 + b, 0.7, 0.5, Color(white: 0.6)); add(9.1 + look, 6.5 + b, 0.7, 0.5, Color(white: 0.6))
        case .scarf: add(3.9, 9.2 + b, 8.2, 1.2, red); add(9.2, 10.2 + b, 1.7, 2, red); add(9.2, 11.6 + b, 1.7, 0.4, white); add(5.4, 9.2 + b, 0.6, 1.2, white); add(8, 9.2 + b, 0.6, 1.2, white)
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
