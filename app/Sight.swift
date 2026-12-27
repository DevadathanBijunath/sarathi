import AppKit
import Vision

/// Clicking by sight: when an app doesn't name its buttons, read the words in a picture of that one
/// window and press where the words are. The picture is deleted at once and never leaves this Mac.
enum Sight {
    struct Words { let text: String, box: CGRect, line: String }   // box: 0 to 1 across the picture, from the top left. line: everything written there

    /// Where the words you asked for are. A whole label beats the same words inside a longer line, and
    /// long lines are left out, because a sentence that mentions "save" is not a Save button.
    static func find(_ want: String, in p: CGImage) -> [Words] {
        let w = plain(want); var whole: [Words] = [], part: [Words] = []; if w.isEmpty { return [] }
        for l in lines(p) where l.string.split(separator: " ").count <= 6 {
            let t = plain(l.string)
            if t == w { whole.append(Words(text: l.string, box: flip(l.box), line: l.string)) }
            else if (" " + t + " ").contains(" " + w + " "), let r = l.string.range(of: want, options: [.caseInsensitive, .diacriticInsensitive]), let b = try? l.top.boundingBox(for: r)?.boundingBox { part.append(Words(text: String(l.string[r]), box: flip(b), line: l.string)) }
        }
        return whole.isEmpty ? part : whole
    }
    /// True if the picture seems to ask for a password, a PIN or a card.
    static func secret(_ p: CGImage) -> Bool { lines(p).contains { PilotRules.has($0.string, "\\b(?:password|passcode|pin code|enter (?:your )?pin|card number|cvv|cvc|one[- ]time code|otp)\\b") || plain($0.string).split(separator: " ").contains { nearly(String($0)) } } }
    /// Reading a picture gets letters wrong ("Passworc"), and this check must not depend on luck.
    static func nearly(_ w: String) -> Bool { w.count > 5 && w.count < 12 && w != "passport" && ["password", "passcode"].contains { off(Array(w), Array($0)) <= 2 } }
    private static func off(_ a: [Character], _ b: [Character]) -> Int {
        var r = Array(0...b.count); for i in 1...a.count { var d = r[0]; r[0] = i; for j in 1...b.count { let t = r[j]; r[j] = min(t + 1, r[j - 1] + 1, d + (a[i - 1] == b[j - 1] ? 0 : 1)); d = t } }; return r[b.count]
    }

    private struct Line { let top: VNRecognizedText, box: CGRect; var string: String { top.string } }
    private static func lines(_ p: CGImage) -> [Line] {
        let r = VNRecognizeTextRequest(); r.recognitionLevel = .accurate; r.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: p).perform([r]); return (r.results ?? []).compactMap { o in o.topCandidates(1).first.map { Line(top: $0, box: o.boundingBox) } }
    }
    private static func flip(_ b: CGRect) -> CGRect { CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height) }
    static func plain(_ s: String) -> String { s.lowercased().folding(options: .diacriticInsensitive, locale: nil).split { !$0.isLetter && !$0.isNumber }.joined(separator: " ") }

    /// The front window of an app: its picture, and where it is on the screen.
    static func window(_ pid: pid_t) -> (picture: CGImage, frame: CGRect, id: Int)? {
        guard let (id, frame) = front(pid) else { return nil }
        let f = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png"); defer { try? FileManager.default.removeItem(at: f) }
        guard Store.sh("/usr/sbin/screencapture", ["-x", "-o", "-l", "\(id)", f.path]).code == 0, let d = try? Data(contentsOf: f), let r = NSBitmapImageRep(data: d)?.cgImage else { return nil }
        return (r, frame, id)
    }
    private static func list() -> [[String: Any]] { CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? [] }
    private static func frame(_ w: [String: Any]) -> CGRect? { (w[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) } }
    static func front(_ pid: pid_t) -> (Int, CGRect)? {
        for w in list() where w[kCGWindowOwnerPID as String] as? pid_t == pid && w[kCGWindowLayer as String] as? Int == 0 { if let id = w[kCGWindowNumber as String] as? Int, let f = frame(w), f.width > 60, f.height > 60 { return (id, f) } }
        return nil
    }
    /// The window you would really hit there, so a click never lands on something lying on top. The genie itself lets clicks through, but Sarathi's box and panel don't. A point past the edge of every screen has no window.
    @MainActor static func top(at p: CGPoint) -> Int? { var n: UInt32 = 0; guard CGGetDisplaysWithPoint(p, 0, nil, &n) == .success, n > 0 else { return nil }
        let genie = NSApp.windows.first { $0.contentView is PetView }?.windowNumber; return list().first { $0[kCGWindowNumber as String] as? Int != genie && ($0[kCGWindowAlpha as String] as? Double ?? 1) > 0.05 && frame($0)?.contains(p) == true }?[kCGWindowNumber as String] as? Int }
}
