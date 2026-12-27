import AppKit
import AVFoundation
import Vision

/// Questions about what's in front of the camera. It takes one photo when you ask, reads the words and codes,
/// and names everyday things, all on this Mac. The photo is only ever in memory. It never says who somebody is.
enum Look {
    static func ready() async -> String? {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: break
        case .notDetermined: if !(await AVCaptureDevice.requestAccess(for: .video)) { return "All right, I won't use the camera." }
        default: return "I need your OK to use the camera. Switch on SARATHI in System Settings, Privacy & Security, Camera, then ask me again."
        }
        return AVCaptureDevice.default(for: .video) == nil ? "I can't find a camera on this Mac." : nil
    }
    /// One photo. The camera needs about a second to get used to the light.
    static func photo() async -> CGImage? { await withCheckedContinuation { c in Shot.take { c.resume(returning: $0) } } }
    private final class Shot: NSObject, AVCapturePhotoCaptureDelegate {
        static var now: Shot?; let s = AVCaptureSession(), out = AVCapturePhotoOutput(); var done: ((CGImage?) -> Void)?
        static func take(_ f: @escaping (CGImage?) -> Void) {
            DispatchQueue.global(qos: .userInitiated).async {
                let x = Shot(); x.done = f; now = x
                guard let d = AVCaptureDevice.default(for: .video), let i = try? AVCaptureDeviceInput(device: d), x.s.canAddInput(i), x.s.canAddOutput(x.out) else { x.end(nil); return }
                x.s.addInput(i); x.s.addOutput(x.out); x.s.startRunning(); usleep(1_200_000); guard x.out.connection(with: .video)?.isActive == true else { x.end(nil); return }; x.out.capturePhoto(with: AVCapturePhotoSettings(), delegate: x)
                DispatchQueue.global().asyncAfter(deadline: .now() + 8) { x.end(nil) }
            }
        }
        func photoOutput(_ o: AVCapturePhotoOutput, didFinishProcessingPhoto p: AVCapturePhoto, error: Error?) { end(p.fileDataRepresentation().flatMap { NSBitmapImageRep(data: $0)?.cgImage }) }
        private let lock = NSLock()
        func end(_ g: CGImage?) { lock.lock(); let f = done; done = nil; lock.unlock(); guard let f else { return }; s.stopRunning(); Shot.now = nil; f(g) }
    }
    struct Seen { var words = "", codes: [String] = [], things: [String] = [], sure = false, people = 0 }
    static func see(_ g: CGImage) -> Seen {
        let t = VNRecognizeTextRequest(), c = VNDetectBarcodesRequest(), k = VNClassifyImageRequest(), f = VNDetectFaceRectanglesRequest(); t.recognitionLevel = .accurate; t.usesLanguageCorrection = true
        for r in [t, c, k, f] as [VNRequest] { try? VNImageRequestHandler(cgImage: g).perform([r]) }
        var s = Seen(); s.words = (t.results ?? []).compactMap { $0.topCandidates(1).first }.filter { $0.confidence > 0.4 && $0.string.filter { c in c.isLetter || c.isNumber }.count > 1 }.map(\.string).joined(separator: "\n")
        s.codes = Array(Set((c.results ?? []).compactMap(\.payloadStringValue))).sorted(); s.people = f.results?.count ?? 0
        // The Mac answers with a family of words ("music, string instrument, violin"). The broad ones are only worth saying when there's nothing finer.
        let broad: Set<String> = ["material", "structure", "indoor", "outdoor", "people", "adult", "person", "clothing", "conveyance", "machine", "consumer_electronics", "furniture", "housewares", "decoration", "textile", "wood_processed", "interior_room", "raw_metal", "document", "printed_page", "screenshot", "tool", "liquid", "container", "art", "illustrations", "land", "sky", "blue_sky", "grass"]
        let family: Set<String> = ["animal", "mammal", "bird", "raptor", "ungulates", "arthropods", "insect", "food", "plant", "flower", "foliage", "baked_goods", "dessert", "seasonings", "herb", "music", "musical_instrument", "string_instrument", "media", "recreation", "sport", "ball", "ballgames", "sports_equipment", "water", "underwater", "storm", "celebration"]
        let all = (k.results ?? []).filter { $0.confidence >= 0.2 && !broad.contains($0.identifier) }.sorted { $0.confidence > $1.confidence }, fine = all.filter { !family.contains($0.identifier) }
        // A clear family beats a shaky guess inside it.
        let use = (fine.first?.confidence ?? 0) >= min(0.6, (all.first?.confidence ?? 0)) - 0.1 ? fine : all.filter { family.contains($0.identifier) }
        s.sure = (use.first?.confidence ?? 0) >= 0.6; s.things = use.filter { $0.confidence > use[0].confidence - 0.15 }.prefix(2).map { $0.identifier.replacingOccurrences(of: "_", with: " ") }; return s
    }
    /// What to say without an AI, in plain words. A link in a code is shown, never opened.
    static func tell(_ s: Seen, reading: Bool) -> String {
        var o: [String] = []
        if !s.codes.isEmpty { o.append("The code says: " + s.codes.prefix(3).joined(separator: ", ") + ". Check it before you open it.") }
        if !reading || s.words.isEmpty && s.codes.isEmpty { if !s.things.isEmpty { o.append(s.sure ? "It looks like: " + s.things.joined(separator: ", ") + "." : "I'm not sure, but it might be: " + s.things.joined(separator: " or ") + ".") }; if s.people > 0 { o.append(s.people == 1 ? "I can see one person." : "I can see \(s.people) people.") } }
        if !s.words.isEmpty { o.append("I can read:\n" + String(s.words.prefix(700))) }
        return o.isEmpty ? "I took a look, but I couldn't make anything out. Try more light, or hold it closer." : o.joined(separator: "\n")
    }
}
