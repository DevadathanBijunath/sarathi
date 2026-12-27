import SwiftUI

/// Talk to Sarathi from your phone through your own Telegram bot. Off until you add the bot.
/// It answers one chat only, the one that sent the code shown here, and it can't press, open, send or delete anything.
/// The Windows version of this is windows/src/Remote.cs.
@MainActor final class Remote: ObservableObject {
    static let shared = Remote()
    nonisolated static let slot = "SARATHI Telegram"
    @Published private(set) var code = ""
    @Published private(set) var state = ""
    var ask: (String) async -> String = { _ in "" }
    var base = "https://api.telegram.org/bot", testToken: String?
    private var loop: Task<Void, Never>?, wrong = 0
    var chat: Int { get { testToken != nil ? testChat : UserDefaults.standard.integer(forKey: "telegramChat") } set { if testToken != nil { testChat = newValue } else { UserDefaults.standard.set(newValue, forKey: "telegramChat") } } }
    private var testChat = 0

    /// What a message from outside may do. Everything else is refused, whatever the message says.
    nonisolated static func allowed(_ a: Act) -> Bool {
        switch a {
        case .todo, .done, .list, .remind, .focus, .stopFocus, .rest, .extend, .timeLeft: return true
        case .mac(let k, _, _): return ["diary", "weather", "brief", "status", "battery", "calc", "now", "remember"].contains(k)
        default: return false
        }
    }
    nonisolated static let refusal = "I can't do that from Telegram. Here I do lists, reminders, timers, your calendar, the weather, how the computer is doing, and questions."

    func save(_ token: String) -> String? {
        let t = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty, t.wholeMatch(of: #/\d{6,12}:[A-Za-z0-9_-]{30,50}/#) == nil { return "That isn't a bot token. BotFather gives you one like 123456789:ABC…" }
        guard Web.store(t, Self.slot) else { return "The Keychain didn't save it. Please try again." }
        UserDefaults.standard.set(!t.isEmpty, forKey: "telegramSaved"); UserDefaults.standard.removeObject(forKey: "telegramChat"); start(); return nil
    }
    func start() {
        loop?.cancel(); loop = nil; code = ""; state = ""; guard let t = testToken ?? (!testing && UserDefaults.standard.bool(forKey: "telegramSaved") ? Web.stored(Self.slot) : nil), !t.isEmpty else { return }
        if chat == 0 { newCode() }
        if testToken == nil { loop = Task { await listen(t) } }
    }
    func start0() { loop = Task { await listen(testToken ?? "") } }   // for the tests
    private func newCode() { code = String((0..<6).map { _ in "0123456789".randomElement()! }); wrong = 0 }
    private func call(_ t: String, _ m: String, _ body: [String: Any]) async throws -> Any? {
        var r = URLRequest(url: URL(string: base + t + "/" + m)!); r.httpMethod = "POST"; r.setValue("application/json", forHTTPHeaderField: "Content-Type"); r.httpBody = try JSONSerialization.data(withJSONObject: body)
        return (try JSONSerialization.jsonObject(with: try await Web.send(r)) as? [String: Any])?["result"]
    }
    private func listen(_ t: String) async {
        var next = 0, first = true
        while !Task.isCancelled {
            do {
                let l = try await call(t, "getUpdates", ["timeout": first ? 0 : 30, "offset": next, "allowed_updates": ["message"]]) as? [[String: Any]] ?? []; state = ""
                for u in l {
                    next = max(next, (u["update_id"] as? Int ?? 0) + 1); if first, chat != 0 { continue }   // old messages from while I was closed
                    guard let m = u["message"] as? [String: Any], let c = m["chat"] as? [String: Any], let id = c["id"] as? Int, c["type"] as? String == "private", let text = m["text"] as? String, !Task.isCancelled else { continue }
                    if let r = await reply(id, String(text.prefix(500))) { _ = try? await call(t, "sendMessage", ["chat_id": id, "text": String(r.prefix(3500))]) }
                }
                first = false
            } catch { if Task.isCancelled { return }; state = (error as? Web.Refused).map { $0.code == 401 || $0.code == 404 ? "Telegram didn't accept that token. Remove it and add it again." : "Telegram is busy. I'll keep trying." } ?? "I can't reach Telegram. I'll keep trying."; try? await Task.sleep(for: .seconds(20)) }
        }
    }
    /// Nil means say nothing, so strangers learn nothing.
    func reply(_ id: Int, _ text: String) async -> String? {
        if chat == 0 {
            if text.filter(\.isNumber) == code, !code.isEmpty { chat = id; code = ""; return "Hello! I'm listening to this chat only. Ask me what's on your list, or say: remind me at 6pm to call Sam" }
            wrong += 1; if wrong > 4 { newCode() }; return nil
        }
        return id == chat ? await ask(text) : nil
    }
}

struct RemoteCard: View {
    @ObservedObject var remote = Remote.shared
    @AppStorage("telegramSaved") var saved = false
    @AppStorage("telegramChat") var chat = 0
    @State private var token = ""
    @State private var wrong = ""
    var body: some View {
        Card {
            Text("Telegram").font(.system(size: 12, weight: .semibold))
            if saved {
                HStack { Text(!remote.code.isEmpty ? "Send this code to your bot: \(remote.code)" : "I answer you on Telegram."); Spacer(); Button("Remove") { wrong = remote.save("") ?? "" } }
                if !remote.state.isEmpty { Text(remote.state).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
            } else {
                HStack { SecureField("Bot token (optional)", text: $token).textFieldStyle(.roundedBorder); Button("Save") { wrong = remote.save(token) ?? ""; token = "" }.disabled(token.isEmpty) }
                Text("In Telegram, message @BotFather, send /newbot, and paste the token here.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Text(wrong.isEmpty ? "From your phone I do lists, reminders, your calendar and questions. I never press or open anything here. Telegram can see these chats." : wrong).foregroundStyle(wrong.isEmpty ? Color.secondary : Color.red).fixedSize(horizontal: false, vertical: true)
        }.font(.system(size: 11)).controlSize(.small)
    }
}
