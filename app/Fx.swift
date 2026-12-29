import AppKit

/// The showy part: light around the edge of the screen while it listens, and sparkles when the genie flies off to your other device.
/// It's drawn over everything, never takes a click, and does nothing if you've turned on Reduce Motion.
@MainActor enum Fx {
    private static let colors = [NSColor(red: 0.55, green: 0.42, blue: 0.88, alpha: 1), NSColor(red: 0.21, green: 0.79, blue: 0.76, alpha: 1), NSColor(red: 0.97, green: 0.77, blue: 0.24, alpha: 1), NSColor(red: 1, green: 0.44, blue: 0.65, alpha: 1), NSColor(red: 0.55, green: 0.42, blue: 0.88, alpha: 1)].map(\.cgColor)
    private static var panel: NSPanel?, soft: CAShapeLayer?, timer: Timer?, smooth = 0.0
    nonisolated(unsafe) static var loud = 0.0   // how loud you are, 0 to 1
    static var calm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || testing }

    private static func cover(_ s: NSScreen) -> NSPanel {
        let p = NSPanel(contentRect: s.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false); p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.ignoresMouseEvents = true; p.level = .statusBar; p.hidesOnDeactivate = false; p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]; let v = NSView(frame: CGRect(origin: .zero, size: s.frame.size)); v.wantsLayer = true; p.contentView = v; p.setFrame(s.frame, display: false); return p
    }
    /// Light around the edge while it listens. It gets wider as you get louder.
    static func glow(_ on: Bool) {
        if !on { guard let p = panel else { return }; panel = nil; soft = nil; timer?.invalidate(); timer = nil; NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; p.animator().alphaValue = 0 }) { p.orderOut(nil) }; return }
        guard panel == nil, !calm, let s = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return }
        let p = cover(s), size = s.frame.size, root = CALayer(), ring = CAGradientLayer(), mask = CALayer(), side = hypot(size.width, size.height) * 1.02
        root.frame = CGRect(origin: .zero, size: size); mask.frame = root.frame
        ring.type = .conic; ring.colors = colors; ring.startPoint = CGPoint(x: 0.5, y: 0.5); ring.endPoint = CGPoint(x: 0.5, y: 0); ring.frame = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
        let turn = CABasicAnimation(keyPath: "transform.rotation.z"); turn.byValue = -2 * Double.pi; turn.duration = 3.3; turn.repeatCount = .infinity; ring.add(turn, forKey: "turn"); root.addSublayer(ring)
        func edge(_ w: Double, _ a: Float, _ blur: Double) -> CAShapeLayer { let l = CAShapeLayer(); l.frame = mask.bounds; l.path = CGPath(roundedRect: mask.bounds, cornerWidth: 12, cornerHeight: 12, transform: nil); l.fillColor = nil; l.strokeColor = NSColor.black.cgColor; l.lineWidth = w; l.opacity = a; if blur > 0 { l.shadowColor = NSColor.black.cgColor; l.shadowOpacity = 1; l.shadowRadius = blur; l.shadowOffset = .zero }; mask.addSublayer(l); return l }
        soft = edge(14, 0.55, 16); _ = edge(5, 1, 0); root.mask = mask; p.contentView!.layer!.addSublayer(root)
        p.alphaValue = 0; p.orderFrontRegardless(); NSAnimationContext.runAnimationGroup { $0.duration = 0.25; p.animator().alphaValue = 1 }; panel = p; smooth = 0
        let born = Date(); timer = Timer.scheduledTimer(withTimeInterval: 1 / 15, repeats: true) { _ in MainActor.assumeIsolated {
            smooth += (loud - smooth) * 0.35; soft?.lineWidth = 12 + 34 * smooth; if Date().timeIntervalSince(born) > 40 { glow(false) }   // never left on by accident
        } }
    }
    /// A trail of sparkles between two places on the screen.
    static func sparks(_ a: CGPoint, _ b: CGPoint) {
        guard !calm, let s = NSScreen.screens.first(where: { $0.frame.insetBy(dx: -1, dy: -1).contains(a) }) ?? NSScreen.main else { return }
        let p = cover(s), e = CAEmitterLayer(), from = CGPoint(x: a.x - s.frame.minX, y: a.y - s.frame.minY), to = CGPoint(x: b.x - s.frame.minX, y: b.y - s.frame.minY)
        let dot = NSImage(size: NSSize(width: 6, height: 6), flipped: false) { NSColor.white.setFill(); $0.fill(); return true }.cgImage(forProposedRect: nil, context: nil, hints: nil)
        e.emitterCells = colors.prefix(4).map { c in let k = CAEmitterCell(); k.contents = dot; k.color = c; k.birthRate = 45; k.lifetime = 0.9; k.velocity = 46; k.velocityRange = 40; k.emissionRange = 2 * .pi; k.scale = 0.9; k.scaleRange = 0.6; k.scaleSpeed = -0.8; k.alphaSpeed = -1; k.spin = 3; k.yAcceleration = -60; return k }
        e.emitterPosition = to; p.contentView!.layer!.addSublayer(e); let m = CABasicAnimation(keyPath: "emitterPosition"); m.fromValue = NSValue(point: from); m.toValue = NSValue(point: to); m.duration = 0.55; m.timingFunction = CAMediaTimingFunction(name: .easeOut); e.add(m, forKey: "go")
        p.orderFrontRegardless(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { e.birthRate = 0 }; DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { p.orderOut(nil) }
    }
}
