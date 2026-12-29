import AppKit

/// "Draw a dragon" on a Mac: the genie draws it in light, over whatever is on the screen. What it can't draw yet it looks up once, among the free line icons at iconify.design, and remembers.
/// It's only for show: it never takes a click, and it fades away by itself.
@MainActor enum Light {
    static var fly: (CGRect?) -> Void = { _ in }, cheer: () -> Void = {}
    private static var panel: NSPanel?, timer: Timer?, turn = 0
    private static let inks = [NSColor(red: 0.66, green: 0.52, blue: 1, alpha: 1), NSColor(red: 0.25, green: 0.92, blue: 0.88, alpha: 1), NSColor(red: 1, green: 0.82, blue: 0.3, alpha: 1), NSColor(red: 1, green: 0.48, blue: 0.7, alpha: 1), NSColor(red: 0.5, green: 0.9, blue: 0.5, alpha: 1)]
    private static let known = [
        "house": "M4 10.6V21H20V10.6M2.5 12L12 3.5L21.5 12M4 10.66H20M16 7.2V4H18V9M10 21V15H14V21M6 13H9V16H6ZM6 14.5H9M7.5 13V16M15.5 13H18.5V16H15.5ZM15.5 14.5H18.5M17 13V16M13.1 18.2V18.5",
        "smiley face": "M2 12A10 10 0 1 1 22 12A10 10 0 1 1 2 12M8 8V10M16 8V10M7 14C8.5 18 15.5 18 17 14",
        "star": "M12 2L15 9L22.5 9.3L16.6 14L18.7 21.3L12 17L5.3 21.3L7.4 14L1.5 9.3L9 9Z",
        "sun": "M7.5 12A4.5 4.5 0 1 1 16.5 12A4.5 4.5 0 1 1 7.5 12M12 2V5M12 19V22M2 12H5M19 12H22M5 5L7 7M17 17L19 19M19 5L17 7M7 17L5 19",
        "tree": "M10.5 22V15M13.5 22V15M8 22H16M10.5 15H13.5M10.5 15C4 16.5 2.5 10.5 6.5 9C5 4 12 1 14.5 4.5C19 3.5 21 8 18.5 10.5C20.5 14 16.5 16 13.5 15",
        "heart": "M12 21C4 15 2 11.5 2 8C2 2.5 9.5 1.5 12 6.5C14.5 1.5 22 2.5 22 8C22 11.5 20 15 12 21",
    ]
    private static let same = ["home": "house", "hut": "house", "smiley": "smiley face", "happy face": "smiley face", "face": "smiley face", "love heart": "heart", "sunshine": "sun"]

    /// What to draw, or nil when it isn't about drawing, or when it asks for Paint, which lives on a Windows computer.
    nonisolated static func wants(_ text: String) -> String? {
        let t = Rules.tidy(text); guard let m = t.wholeMatch(of: #/(?i)(?:draw|sketch|doodle) (?:me |us )?(.+)/#) else { return nil }
        let x = String(m.1).replacing(#/(?i)^(?:a |an |the |some |my )?(?:(?:picture|drawing|sketch|doodle|image) of )?(?:a |an |the |some )?/#, with: "").replacing(#/(?i)(?: for me| please| here| on (?:my|the) screen| in light)+$/#, with: "").trimmingCharacters(in: .whitespaces).lowercased()
        if x.isEmpty || x.count > 40 || x.contains("paint") || x.wholeMatch(of: #/\p{L}[\p{L} '\-]*/#) == nil || x.contains(#/^(?:up|out|on|from|attention|it|that|this|conclusions?|blood|money|cash)\b|\b(?:chart|graph|table|diagram|conclusion|curtains|line)$/#) { return nil }
        return x
    }
    /// Whether to draw it here, rather than on the Windows computer it would otherwise go to.
    nonisolated static func here(_ t: String, _ j: Where.Job?) -> String? {
        switch j { case .here(let s): wants(s); case .say(_, let s): s == t || s == Rules.tidy(t) ? wants(t) : nil; case nil: wants(t); default: nil }
    }
    private static func a(_ x: String) -> String { x.hasSuffix("s") && !x.hasSuffix("ss") ? x : ("aeiou".contains(x.first!) ? "an " : "a ") + x }

    static func draw(_ word: String, tell: ((String) -> Void)? = nil) async -> String {
        let x = same[word] ?? word; var lines: [[CGPoint]] = []
        if let d = known[x] { lines = Svg.path(d) } else {
            let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("SARATHI/drawings"), f = dir.appendingPathComponent(x.replacing(#/[^\p{L}]+/#, with: "-") + ".txt")
            if let s = try? String(contentsOf: f, encoding: .utf8) { lines = Svg.read(s) }
            if lines.isEmpty {
                tell?("I don't know how to draw \(a(x)) yet. Looking it up…")
                do { guard let s = try await learn(x) else { return "I couldn't find out how to draw \(a(x)). Try something else, like a cat or a rocket." }; lines = Svg.read(s); if !testing { try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true); try? s.write(to: f, atomically: true, encoding: .utf8) } }
                catch { return "I couldn't look that up. Check your internet connection." }
            }
        }
        if Task.isCancelled { return "" }; show(lines); return "Here's your \(word)."
    }
    /// Only the name of the thing is sent. What comes back is read as lines and nothing else.
    private static func learn(_ x: String) async throws -> String? {
        func get(_ u: String) async throws -> Data { var r = URLRequest(url: URL(string: u)!); r.timeoutInterval = 9; r.setValue("Sarathi", forHTTPHeaderField: "User-Agent"); let (d, h) = try await URLSession.shared.data(for: r); guard (h as? HTTPURLResponse)?.statusCode == 200, d.count < 400_000 else { throw URLError(.badServerResponse) }; return d }
        let best = ["lucide", "tabler", "iconoir", "hugeicons", "ph", "streamline", "solar", "fluent", "mdi", "fluent-emoji-high-contrast", "game-icons"]; var words = [x]; if let l = x.split(separator: " ").last, String(l) != x { words.append(String(l)) }; words = words.flatMap { $0.hasSuffix("s") ? [$0, String($0.dropLast())] : [$0] }
        for y in words {
            guard let q = y.addingPercentEncoding(withAllowedCharacters: .alphanumerics), let o = try JSONSerialization.jsonObject(with: await get("https://api.iconify.design/search?limit=200&query=" + q)) as? [String: Any], let all = o["icons"] as? [String] else { continue }
            let slug = y.replacingOccurrences(of: " ", with: "-")
            func rank(_ i: String) -> Int { let p = i.split(separator: ":").map(String.init), b = best.firstIndex(of: p[0]) ?? 30; return (p[1] == slug ? 0 : p[1].hasPrefix(slug + "-") || p[1].hasSuffix("-" + slug) ? 40 : 90) + b }
            for i in all.filter({ $0.wholeMatch(of: #/[a-z0-9\-]+:[a-z0-9\-]+/#) != nil && !$0.contains(#/-(?:bold|fill|filled|duotone|twotone|off|slash|plus|x|minus|sharp)$/#) }).sorted(by: { rank($0) < rank($1) }).prefix(4) {
                if let d = try? await get("https://api.iconify.design/" + i.replacingOccurrences(of: ":", with: "/") + ".svg"), let s = String(data: d, encoding: .utf8), !s.contains("transform="), !Svg.read(s).isEmpty { return s }
            }
        }
        return nil
    }

    static func stop() { turn += 1; timer?.invalidate(); timer = nil; fly(nil); guard let p = panel else { return }; panel = nil; NSAnimationContext.runAnimationGroup({ $0.duration = 0.5; p.animator().alphaValue = 0 }) { p.orderOut(nil) } }
    static var busy: Bool { panel != nil }
    private static func show(_ lines: [[CGPoint]]) {
        stop(); let all = lines.flatMap { $0 }; guard !all.isEmpty, let scr = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let mine = turn, p = Fx.cover(scr), size = scr.frame.size, root = p.contentView!.layer!, still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion; panel = p
        let x0 = all.map(\.x).min()!, x1 = all.map(\.x).max()!, y0 = all.map(\.y).min()!, y1 = all.map(\.y).max()!, k = min(size.width * 0.6 / max(1, x1 - x0), size.height * 0.56 / max(1, y1 - y0))
        func at(_ q: CGPoint) -> CGPoint { CGPoint(x: size.width / 2 + (q.x - (x0 + x1) / 2) * k, y: size.height * 0.53 - (q.y - (y0 + y1) / 2) * k) }
        let night = CALayer(); night.frame = CGRect(origin: .zero, size: size); night.backgroundColor = NSColor(red: 0.04, green: 0.03, blue: 0.1, alpha: 0.72).cgColor; root.addSublayer(night)
        let real = lines.map { $0.map(at) }.filter { $0.count > 1 }; func long(_ l: [CGPoint]) -> Double { zip(l, l.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) } }
        let total = max(1, real.reduce(0) { $0 + long($1) }), time = still ? 0.01 : min(4.2, max(2, total / 1500)), begin = CACurrentMediaTime() + 0.35; var t = 0.0, path: [(Double, CGPoint)] = []
        for (i, l) in real.enumerated() {
            let c = inks[i % inks.count], g = CGMutablePath(), d = time * long(l) / total; g.addLines(between: l)
            if l.count > 3, hypot(l[0].x - l.last!.x, l[0].y - l.last!.y) < 3 { let f = CAShapeLayer(); f.path = g; f.fillColor = c.withAlphaComponent(0.2).cgColor; f.opacity = 1; let an = CABasicAnimation(keyPath: "opacity"); an.fromValue = 0; an.toValue = 1; an.duration = 0.8; an.beginTime = begin + time + Double(i) * 0.03; an.fillMode = .backwards; f.add(an, forKey: "in"); root.addSublayer(f) }
            for (w, col, blur) in [(9.0, c.withAlphaComponent(0.55), 20.0), (3.6, c.blended(withFraction: 0.65, of: .white)!, 5.0)] {
                let s = CAShapeLayer(); s.path = g; s.fillColor = nil; s.strokeColor = col.cgColor; s.lineWidth = w; s.lineCap = .round; s.lineJoin = .round; s.shadowColor = c.cgColor; s.shadowOpacity = 1; s.shadowRadius = blur; s.shadowOffset = .zero
                let an = CABasicAnimation(keyPath: "strokeEnd"); an.fromValue = 0; an.toValue = 1; an.duration = max(0.01, d); an.beginTime = begin + t; an.fillMode = .backwards; s.add(an, forKey: "draw")
                // round ends would show as dots before a line begins
                let hide = CABasicAnimation(keyPath: "opacity"); hide.fromValue = 0; hide.toValue = 0; hide.duration = 0.35 + t; hide.beginTime = begin - 0.35; hide.fillMode = .backwards; s.add(hide, forKey: "hide"); root.addSublayer(s)
            }
            var u = t; path.append((u, l[0])); for (m, n) in zip(l, l.dropFirst()) { u += time * hypot(n.x - m.x, n.y - m.y) / total; path.append((u, n)) }; t += d
        }
        let e = CAEmitterLayer(); if !still { let dot = NSImage(size: NSSize(width: 6, height: 6), flipped: false) { NSColor.white.setFill(); NSBezierPath(ovalIn: $0).fill(); return true }.cgImage(forProposedRect: nil, context: nil, hints: nil); e.emitterCells = inks.map { c in let q = CAEmitterCell(); q.contents = dot; q.color = c.cgColor; q.birthRate = 26; q.lifetime = 0.8; q.velocity = 60; q.velocityRange = 50; q.emissionRange = 2 * .pi; q.scale = 0.8; q.scaleRange = 0.5; q.scaleSpeed = -0.9; q.alphaSpeed = -1.1; q.yAcceleration = -120; return q }; e.birthRate = 0; e.emitterPosition = real[0][0]; root.addSublayer(e) }
        p.alphaValue = 0; p.orderFrontRegardless(); NSAnimationContext.runAnimationGroup { $0.duration = 0.3; p.animator().alphaValue = 1 }
        let top = NSScreen.screens.first?.frame.maxY ?? 0; var i = 0, done = false
        timer = Timer.scheduledTimer(withTimeInterval: 1 / 40, repeats: true) { _ in MainActor.assumeIsolated {
            guard mine == turn else { return }; let now = CACurrentMediaTime() - begin
            if now < time { while i + 1 < path.count, path[i + 1].0 <= now { i += 1 }; var q = path[i].1; if i + 1 < path.count, path[i + 1].0 > path[i].0, now > 0 { let f = (now - path[i].0) / (path[i + 1].0 - path[i].0); q = CGPoint(x: q.x + (path[i + 1].1.x - q.x) * f, y: q.y + (path[i + 1].1.y - q.y) * f) }
                CATransaction.begin(); CATransaction.setDisableActions(true); e.birthRate = now > 0 ? 1 : 0; e.emitterPosition = q; CATransaction.commit(); if !still { fly(CGRect(x: scr.frame.minX + q.x + 46, y: top - (scr.frame.minY + q.y), width: 2, height: 2)) } }
            else if !done { done = true; e.birthRate = 0; fly(nil); cheer() }
            if now > time + 6 { stop() }
        } }
    }
}

/// Turns the shapes in a simple SVG picture into lists of points. Everything else in the file is ignored.
enum Svg {
    private static func n(_ s: String, _ k: String) -> Double { (try? Regex("(?<![\\w-])\(k)=\"(-?[0-9.]+)\"").firstMatch(in: s)).flatMap { $0[1].substring }.flatMap { Double($0) } ?? 0 }
    static func read(_ s: String) -> [[CGPoint]] {
        var o: [[CGPoint]] = []
        for m in s.matches(of: #/<(path|circle|ellipse|rect|line|polyline|polygon)\b([^>]*)>/#) {
            let k = String(m.1), a = String(m.2); if a.contains("fill=\"none\""), a.contains("stroke=\"none\"") { continue }
            switch k {
            case "path": if let d = a.firstMatch(of: #/(?:^|\s)d="([^"]*)"/#) { o += path(String(d.1)) }
            case "circle", "ellipse": let x = n(a, "cx"), y = n(a, "cy"), u = n(a, k == "circle" ? "r" : "rx"), v = n(a, k == "circle" ? "r" : "ry"); o.append((0...36).map { CGPoint(x: x + u * cos(Double($0) * .pi / 18), y: y + v * sin(Double($0) * .pi / 18)) })
            case "rect": let x = n(a, "x"), y = n(a, "y"), w = n(a, "width"), h = n(a, "height"); o.append([CGPoint(x: x, y: y), CGPoint(x: x + w, y: y), CGPoint(x: x + w, y: y + h), CGPoint(x: x, y: y + h), CGPoint(x: x, y: y)])
            case "line": o.append([CGPoint(x: n(a, "x1"), y: n(a, "y1")), CGPoint(x: n(a, "x2"), y: n(a, "y2"))])
            default: let v = (a.firstMatch(of: #/points="([^"]*)"/#)?.1 ?? "").matches(of: #/-?[0-9.]+/#).compactMap { Double($0.0) }; var l = stride(from: 0, to: v.count - 1, by: 2).map { CGPoint(x: v[$0], y: v[$0 + 1]) }; if l.count > 1 { if k == "polygon" { l.append(l[0]) }; o.append(l) }
            }
            if o.count > 400 { break }
        }
        return o
    }
    static func path(_ d: String) -> [[CGPoint]] {
        let c = Array(d.utf8); var i = 0, o: [[CGPoint]] = [], cur: [CGPoint] = [], x = 0.0, y = 0.0, sx = 0.0, sy = 0.0, px = 0.0, py = 0.0, op: UInt8 = 0, was: UInt8 = 0; struct Bad: Error {}
        func digit(_ k: Int) -> Bool { k < c.count && c[k] >= 48 && c[k] <= 57 }
        func skip() { while i < c.count, c[i] == 32 || c[i] == 44 || (c[i] >= 9 && c[i] <= 13) { i += 1 } }
        func num() throws -> Double { skip(); let s = i; if i < c.count, c[i] == 45 || c[i] == 43 { i += 1 }; var dot = false; while digit(i) || (i < c.count && c[i] == 46 && !dot) { if c[i] == 46 { dot = true }; i += 1 }; if i < c.count, c[i] | 32 == 101 { i += 1; if i < c.count, c[i] == 45 || c[i] == 43 { i += 1 }; while digit(i) { i += 1 } }; guard let v = Double(String(decoding: c[s..<i], as: UTF8.self)) else { throw Bad() }; return v }
        func flag() throws -> Bool { skip(); guard i < c.count, c[i] == 48 || c[i] == 49 else { throw Bad() }; i += 1; return c[i - 1] == 49 }
        func end() { if cur.count > 1 { o.append(cur) }; cur = [] }
        func to(_ u: Double, _ v: Double) { if cur.isEmpty { cur = [CGPoint(x: x, y: y)] }; cur.append(CGPoint(x: u, y: v)); x = u; y = v }
        func cubic(_ a: Double, _ b: Double, _ e: Double, _ f: Double, _ u: Double, _ v: Double) { let x0 = x, y0 = y; for k in 1...16 { let t = Double(k) / 16, r = 1 - t; let p = r * r * r, q = 3 * r * r * t, s = 3 * r * t * t, w = t * t * t; to(p * x0 + q * a + s * e + w * u, p * y0 + q * b + s * f + w * v) } }
        func arc(_ r1: Double, _ r2: Double, _ g: Double, _ big: Bool, _ sweep: Bool, _ u: Double, _ v: Double) {
            var rx = abs(r1), ry = abs(r2); if rx == 0 || ry == 0 || (x == u && y == v) { to(u, v); return }; let x0 = x, y0 = y, cg = cos(g), sg = sin(g), dx = (x - u) / 2, dy = (y - v) / 2, a = cg * dx + sg * dy, b = cg * dy - sg * dx, l = a * a / (rx * rx) + b * b / (ry * ry); if l > 1 { rx *= l.squareRoot(); ry *= l.squareRoot() }
            let den = rx * rx * b * b + ry * ry * a * a, k = max(0, (rx * rx * ry * ry - den) / den).squareRoot() * (big == sweep ? -1 : 1), e = k * rx * b / ry, f = -k * ry * a / rx, cx = cg * e - sg * f + (x0 + u) / 2, cy = sg * e + cg * f + (y0 + v) / 2, t0 = atan2((b - f) / ry, (a - e) / rx); var dt = atan2((-b - f) / ry, (-a - e) / rx) - t0
            if sweep, dt < 0 { dt += 2 * .pi }; if !sweep, dt > 0 { dt -= 2 * .pi }; let m = max(3, Int(abs(dt) / 0.12)); for q in 1...m { let t = t0 + dt * Double(q) / Double(m), p = rx * cos(t), r = ry * sin(t); if q == m { to(u, v) } else { to(cg * p - sg * r + cx, sg * p + cg * r + cy) } }
        }
        do { while true {
            skip(); if i >= c.count { break }; if c[i] | 32 >= 97, c[i] | 32 <= 122 { op = c[i]; i += 1 } else if op == 0 || op | 32 == 122 { break }
            let rel = op >= 97, ox = rel ? x : 0, oy = rel ? y : 0, up = op & 223
            switch Character(UnicodeScalar(up)) {
            case "M": end(); x = ox + (try num()); y = oy + (try num()); sx = x; sy = y; op = rel ? 108 : 76
            case "L": let u = ox + (try num()), v = oy + (try num()); to(u, v)
            case "H": to(ox + (try num()), y)
            case "V": to(x, oy + (try num()))
            case "C": let a = ox + (try num()), b = oy + (try num()), e = ox + (try num()), f = oy + (try num()), u = ox + (try num()), v = oy + (try num()); cubic(a, b, e, f, u, v); px = e; py = f
            case "S": let z = was == 67 || was == 83, a = z ? 2 * x - px : x, b = z ? 2 * y - py : y, e = ox + (try num()), f = oy + (try num()), u = ox + (try num()), v = oy + (try num()); cubic(a, b, e, f, u, v); px = e; py = f
            case "Q", "T": var a = x, b = y; if up == 81 { a = ox + (try num()); b = oy + (try num()) } else if was == 81 || was == 84 { a = 2 * x - px; b = 2 * y - py }; let u = ox + (try num()), v = oy + (try num()); cubic(x + 2 * (a - x) / 3, y + 2 * (b - y) / 3, u + 2 * (a - u) / 3, v + 2 * (b - v) / 3, u, v); px = a; py = b
            case "A": let r = try num(), q = try num(), g = try num() * .pi / 180, big = try flag(), sw = try flag(), u = ox + (try num()), v = oy + (try num()); arc(r, q, g, big, sw, u, v)
            case "Z": if !cur.isEmpty { to(sx, sy) }; end(); x = sx; y = sy
            default: throw Bad()
            }
            was = up
        } } catch {}
        end(); return o
    }
}
