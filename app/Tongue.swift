import Foundation
import NaturalLanguage
import Translation

/// Requests in Portuguese or Hindi: the Mac's own translator turns them into English, and the answers back again. Nothing goes online.
enum Tongue {
    private static let starts = #/(?i)^(?:abr[ea]|abrir|adicion[ea]|coloc[ae]|coloque|lembre|me lembr[ea]|toc[ae]|toque|procur[ae]|procure|pesquis[ae]|pesquise|fech[ae]|feche|aument[ae]|diminu[ai]|qual|quais|quanto|quantos|quantas|que horas|o que|como est[áa]|como vai|quem|onde|quando|por ?que|bom dia|boa (?:tarde|noite)|tir[ae]|mostr[ae]|mostre|cri[ae]|crie|desligue|desliga|ligue|liga)(?=\s|$|\?)/#
    /// The language to translate from, or nil for English and anything unclear.
    static func of(_ t: String) -> String? {
        if t.unicodeScalars.filter({ (0x0900...0x097F).contains($0.value) }).count > 1 { return "hi" }
        if t.firstMatch(of: starts) != nil { return "pt-BR" }; if Rules.parse(t) != nil { return nil }
        let r = NLLanguageRecognizer(); r.languageConstraints = [.english, .portuguese, .spanish, .french, .italian]; r.processString(t); return (r.languageHypotheses(withMaximum: 1)[.portuguese] ?? 0) > 0.85 ? "pt-BR" : nil
    }
    static func english(_ t: String, _ l: String) async -> String? {
        let known = ["bom dia": "good morning", "suprabhat": "good morning", "सुप्रभात": "good morning"]; if let k = known[Rules.tidy(t).lowercased()] { return k }
        guard let s = await go(t, l, "en") else { return nil }
        return s.replacing(#/^(?i)(open|close|add|play|increase|decrease|show|start|stop|create|take|remind|search)s\b/#) { String($0.1) }.replacing(#/^(?i)remember to\b/#, with: "remind me to").replacing(#/^(?i)what i have\b/#, with: "what do i have")
    }
    static func go(_ t: String, _ a: String, _ b: String) async -> String? {
        let s = TranslationSession(installedSource: .init(identifier: a), target: .init(identifier: b)); guard await s.isReady else { return nil }
        return try? await AppleAI.limited(12) { try await s.translate(t).targetText }
    }
    static func missing(_ l: String) -> String { "To understand \(l == "hi" ? "Hindi" : "Portuguese"), I need the Mac's own translator. Open System Settings, General, Language & Region, Translation Languages, and download \(l == "hi" ? "Hindi" : "Portuguese (Brazil)") and English." }
}
