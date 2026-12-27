import SwiftUI
import ImageIO
import UniformTypeIdentifiers

// Draws images/demo.gif with the app's own character. See tools/demo.sh
enum Outfit: String { case auto, none, santa, party, wizard, crown, cap, shades, scarf; var worn: Outfit { self } }

struct Scene { let ask: String, reply: String, mood: Mood, outfit: Outfit }
let scenes = [Scene(ask: "we're out of milk", reply: "Added “milk” to your list.", mood: .happy, outfit: .none),
              Scene(ask: "start a 25 minute maths timer", reply: "25 minutes on maths. Let's go!", mood: .work, outfit: .none),
              Scene(ask: "what's 15% of 240", reply: "36", mood: .happy, outfit: .wizard),
              Scene(ask: "dance", reply: "♪ ♪ ♪", mood: .dance, outfit: .party)]
let size = CGSize(width: 640, height: 250), fps = 10.0

struct Frame: View {
    let s: Scene, t: Double, all: Double, tint: Color
    var body: some View {
        let typed = min(s.ask.count, Int(t * 26)), sent = t > 1.45
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(red: 0.13, green: 0.11, blue: 0.22), Color(red: 0.22, green: 0.16, blue: 0.36)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Canvas { c, _ in
                let m: Mood = sent ? s.mood : .stand, o = CGPoint(x: 36, y: 52)
                Sprite.draw(&c, Sprite.pixels(m, t: all, color: tint, outfit: s.outfit), at: o, scale: 10)
            }
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 1) {
                    Text(String(s.ask.prefix(typed)))
                    Rectangle().fill(.white.opacity(Int(all * 3) % 2 == 0 ? 0.9 : 0)).frame(width: 2, height: 22)
                    Spacer(minLength: 0)
                }.font(.system(size: 19)).foregroundStyle(.white).padding(.horizontal, 14).frame(width: 370, height: 46)
                    .background(RoundedRectangle(cornerRadius: 13).fill(.white.opacity(0.12))).overlay(RoundedRectangle(cornerRadius: 13).stroke(.white.opacity(0.22)))
                if sent {
                    Text(s.reply).font(.system(size: 19, weight: .medium)).foregroundStyle(.white).padding(.horizontal, 14).padding(.vertical, 9)
                        .background(RoundedRectangle(cornerRadius: 13).fill(tint.opacity(0.75)))
                }
            }.padding(.leading, 236).padding(.top, 70)
        }.frame(width: size.width, height: size.height)
    }
}

@MainActor func run() {
    let n = Int(3.3 * fps), out = URL(fileURLWithPath: CommandLine.arguments[1])
    let d = CGImageDestinationCreateWithURL(out as CFURL, UTType.gif.identifier as CFString, n * scenes.count, nil)!
    CGImageDestinationSetProperties(d, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    for (k, s) in scenes.enumerated() { for i in 0..<n {
        let r = ImageRenderer(content: Frame(s: s, t: Double(i) / fps, all: Double(k * n + i) / fps, tint: Sprite.palette[k == 0 ? 0 : k]))
        CGImageDestinationAddImage(d, r.cgImage!, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 1 / fps]] as CFDictionary)
    } }
    print(CGImageDestinationFinalize(d) ? "Saved \(out.path)" : "Failed")
}
@main struct Demo { @MainActor static func main() { run() } }
