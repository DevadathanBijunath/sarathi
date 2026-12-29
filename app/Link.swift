import AppKit
import SwiftUI
import CryptoKit
import CommonCrypto
import CoreImage.CIFilterBuiltins

/// Your private Sarathi account: your own computers and phones, joined straight to each other. There is no server.
/// Every device has its own key pair. Two devices prove who they are with those, agree a fresh key for each connection,
/// and encrypt and sign everything. Removing a device means the others stop answering its key.
/// Windows: windows/src/Link.cs. Android: android/. How they talk: docs/devices.md.
struct Member: Codable, Equatable, Identifiable {
    var id: String, name: String, kind: String, pub: String, addr: String, port: Int   // port 0: it only calls out
    var added: Double, gone: Double? = nil
    var here: Bool { gone.map { $0 < added } ?? true }
    var icon: String { kind == "android" ? "iphone" : kind == "mac" ? "laptopcomputer" : "pc" }
}
struct LinkError: Error { let why: String; init(_ w: String) { why = w } }

/// One encrypted connection to one of your devices.
final class Wire {
    let fd: Int32; private(set) var peer = ""; private var out = Data(), outMac = Data(), inn = Data(), innMac = Data(), sent: UInt64 = 0, got: UInt64 = 0; private let lock = NSLock()
    private var waiting: [Int: ([String: Any]?) -> Void] = [:], next = 1; private(set) var open = true
    init(_ fd: Int32) { self.fd = fd; var one: Int32 = 1; setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, 4); setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, 4) }
    func patience(_ s: Int) { var t = timeval(tv_sec: s, tv_usec: 0); setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &t, socklen_t(MemoryLayout<timeval>.size)); setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &t, socklen_t(MemoryLayout<timeval>.size)) }

    private func read(_ n: Int) throws -> Data { var d = Data(count: n), i = 0; while i < n { let k = d.withUnsafeMutableBytes { Darwin.recv(fd, $0.baseAddress! + i, n - i, 0) }; if k <= 0 { throw LinkError("The connection closed.") }; i += k }; return d }
    private func write(_ d: Data) throws { var i = 0; while i < d.count { let k = d.withUnsafeBytes { Darwin.send(fd, $0.baseAddress! + i, d.count - i, 0) }; if k <= 0 { throw LinkError("The connection closed.") }; i += k } }
    func readBlock(_ most: Int) throws -> Data { let h = try read(4), n = h.reduce(0) { $0 << 8 | Int($1) }; guard n > 0, n <= most else { throw LinkError("That isn't Sarathi.") }; return try read(n) }
    func writeBlock(_ d: Data) throws { let n = UInt32(d.count); try write(Data([UInt8(n >> 24), UInt8(n >> 16 & 255), UInt8(n >> 8 & 255), UInt8(n & 255)]) + d) }
    func readPlain() throws -> [String: Any] { guard let o = try JSONSerialization.jsonObject(with: readBlock(4096)) as? [String: Any] else { throw LinkError("That isn't Sarathi.") }; return o }
    func writePlain(_ o: [String: Any]) throws { try writeBlock(JSONSerialization.data(withJSONObject: o)) }

    static func shared(_ mine: P256.KeyAgreement.PrivateKey, _ pub: Data) throws -> Data { let s = try mine.sharedSecretFromKeyAgreement(with: P256.KeyAgreement.PublicKey(rawRepresentation: pub)); return Data(SHA256.hash(data: s.withUnsafeBytes { Data($0) })) }
    static func mac(_ k: Data, _ d: Data) -> Data { Data(HMAC<SHA256>.authenticationCode(for: d, using: SymmetricKey(data: k))) }
    static func same(_ a: Data, _ b: Data) -> Bool { a.count == b.count && zip(a, b).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0 }
    /// Both keys, both one-time keys and both names go into the key, so nobody can stand in the middle or replay it.
    func agree(_ fixed: Data, _ fresh: Data, _ ephC: Data, _ ephS: Data, _ idC: String, _ idS: String, client: Bool) {
        let k = Data(SHA256.hash(data: fixed + fresh + Data("sarathi1".utf8) + ephC + ephS + Data(idC.utf8) + Data(idS.utf8)))
        let c = Wire.mac(k, Data("c enc".utf8)), cm = Wire.mac(k, Data("c mac".utf8)), s = Wire.mac(k, Data("s enc".utf8)), sm = Wire.mac(k, Data("s mac".utf8))
        (out, outMac, inn, innMac) = client ? (c, cm, s, sm) : (s, sm, c, cm); peer = client ? idS : idC
    }
    private func aes(_ op: Int, _ key: Data, _ iv: Data, _ d: Data) throws -> Data {
        var o = Data(count: d.count + 16), n = 0; let room = o.count
        let r = o.withUnsafeMutableBytes { q in d.withUnsafeBytes { p in key.withUnsafeBytes { k in iv.withUnsafeBytes { v in CCCrypt(CCOperation(op), CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding), k.baseAddress, 32, v.baseAddress, p.baseAddress, d.count, q.baseAddress, room, &n) } } } }
        guard r == kCCSuccess else { throw LinkError("A message arrived damaged.") }; return o.prefix(n)
    }
    private static func count(_ n: UInt64) -> Data { Data((0..<8).map { UInt8(n >> (56 - 8 * UInt64($0)) & 255) }) }
    func send(_ o: [String: Any]) throws {
        let d = try JSONSerialization.data(withJSONObject: o); lock.lock(); defer { lock.unlock() }
        var iv = Data(count: 16); _ = iv.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }
        let body = iv + (try aes(kCCEncrypt, out, iv, d)); let m = Wire.mac(outMac, Wire.count(sent) + body); sent += 1; try writeBlock(body + m)
    }
    func receive() throws -> [String: Any] {
        let b = try readBlock(3_000_000); guard b.count >= 64 else { throw LinkError("A message arrived damaged.") }
        let body = Data(b.prefix(b.count - 32)); guard Wire.same(Wire.mac(innMac, Wire.count(got) + body), Data(b.suffix(32))) else { throw LinkError("That device isn't in your account.") }; got += 1
        guard let o = try JSONSerialization.jsonObject(with: aes(kCCDecrypt, inn, Data(body.prefix(16)), Data(body.dropFirst(16)))) as? [String: Any] else { throw LinkError("A message arrived damaged.") }; return o
    }
    /// Asks the other device something and waits for its answer. Nil if it never comes.
    func ask(_ o: [String: Any], _ seconds: Double) async -> [String: Any]? {
        await withCheckedContinuation { c in
            var o = o; lock.lock(); let id = next; next += 1; var done = false; let once = NSLock()
            waiting[id] = { r in once.lock(); let first = !done; done = true; once.unlock(); if first { c.resume(returning: r) } }; let mine = waiting[id]!; lock.unlock()
            o["id"] = id; DispatchQueue.global().async { do { try self.send(o) } catch { mine(nil) } }
            DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { self.lock.lock(); self.waiting[id] = nil; self.lock.unlock(); mine(nil) }
        }
    }
    deinit { Darwin.close(fd) }   // only once nothing is still reading from it
    func answered(_ o: [String: Any]) { guard let id = o["re"] as? Int else { return }; lock.lock(); let w = waiting.removeValue(forKey: id); lock.unlock(); w?(o) }
    func close() { lock.lock(); let was = open; open = false; let w = waiting; waiting = [:]; lock.unlock(); if was { shutdown(fd, SHUT_RDWR) }; w.values.forEach { $0(nil) } }
}

@MainActor final class Link: ObservableObject {
    static let shared = Link()
    nonisolated static let port = 47821
    @Published private(set) var devices: [Member] = []
    @Published private(set) var online: Set<String> = []
    @Published private(set) var code = ""
    @Published var state = ""
    private(set) var me = "", account = ""
    private var key = P256.KeyAgreement.PrivateKey(), wires: [String: Wire] = [:], until = Date.distantPast, tries = 0, listening: Int32 = -1, running = false, inside = 0
    var folder = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/SARATHI/account"), at = Link.port, address: String?   // the tests change these
    /// Does what another of your devices asked. The answer, and whether it needs a yes first.
    var handle: (String, Bool) async -> (String, Bool) = { _, _ in ("I'm not ready yet.", false) }
    var arrived: (URL, Member, Bool) -> Void = { _, _, _ in }, say: (String) -> Void = { _ in }
    var exists: Bool { !me.isEmpty }
    var others: [Member] { devices.filter { $0.here && $0.id != me } }
    var mine: Member? { devices.first { $0.id == me } }

    // MARK: keeping it

    private struct Saved: Codable { var account: String, key: Data, devices: [Member] }
    func load() {
        guard let d = try? Data(contentsOf: folder.appendingPathComponent("account.json")), let s = try? JSONDecoder().decode(Saved.self, from: d), let k = try? P256.KeyAgreement.PrivateKey(rawRepresentation: s.key) else { return }
        key = k; account = s.account; devices = s.devices; me = Link.name(k.publicKey.rawRepresentation)
    }
    private func save() {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]); let f = folder.appendingPathComponent("account.json"), t = folder.appendingPathComponent("account.new")
            _ = FileManager.default.createFile(atPath: t.path, contents: try JSONEncoder().encode(Saved(account: account, key: key.rawRepresentation, devices: devices)), attributes: [.posixPermissions: 0o600]); guard Darwin.rename(t.path, f.path) == 0 else { throw LinkError("full") }
        } catch { state = "I couldn't save the account. Is the disk full?" }
    }
    nonisolated static func name(_ pub: Data) -> String { SHA256.hash(data: pub).prefix(8).map { String(format: "%02x", $0) }.joined() }
    private func myself(_ name: String) -> Member { Member(id: me, name: name, kind: "mac", pub: key.publicKey.rawRepresentation.base64EncodedString(), addr: address ?? Link.here() ?? "", port: at, added: Date().timeIntervalSince1970) }
    nonisolated static var called: String { let n = Host.current().localizedName ?? "MacBook"; return n.range(of: "macbook|imac|mac", options: [.regularExpression, .caseInsensitive]).map { String(n[$0.lowerBound...]) } ?? "MacBook" }
    func create(_ name: String, called n: String = Link.called) { key = .init(); me = Link.name(key.publicKey.rawRepresentation); account = name.isEmpty ? "Sarathi" : String(name.prefix(40)); devices = [myself(n)]; save(); start() }
    /// Leaves the account on this Mac. The others are told, if they're reachable.
    func leave() {
        let id = me; for i in devices.indices where devices[i].id == id { devices[i].gone = Date().timeIntervalSince1970 + 1 }; let l = list(); let w = wires; for x in w.values { DispatchQueue.global().async { try? x.send(["do": "list", "devices": l]); usleep(300_000); x.close() } }
        stop(); me = ""; devices = []; account = ""; key = .init(); try? FileManager.default.removeItem(at: folder.appendingPathComponent("account.json"))
    }
    func remove(_ d: Member) { for i in devices.indices where devices[i].id == d.id { devices[i].gone = Date().timeIntervalSince1970 + 1 }; save(); tell(); let w = wires.removeValue(forKey: d.id); online.remove(d.id); DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) { w?.close() } }
    func rename(_ d: Member, _ n: String) { let n = n.trimmingCharacters(in: .whitespaces); guard !n.isEmpty else { return }; for i in devices.indices where devices[i].id == d.id { devices[i].name = String(n.prefix(30)); devices[i].added = Date().timeIntervalSince1970 }; save(); tell() }

    private func list() -> [[String: Any]] { devices.map { var o: [String: Any] = ["id": $0.id, "name": $0.name, "kind": $0.kind, "pub": $0.pub, "addr": $0.addr, "port": $0.port, "added": $0.added]; if let g = $0.gone { o["gone"] = g }; return o } }
    private func tell(_ but: String = "") { let l = list(); for (i, w) in wires where i != but { DispatchQueue.global().async { try? w.send(["do": "list", "devices": l]) } } }
    /// Puts another device's list together with mine. The newest word on each device wins, and a removal always counts until it's added again.
    func merge(_ l: [[String: Any]], from: String) {
        var changed = false, moved: [String] = []
        for o in l.prefix(64) {
            guard let id = o["id"] as? String, let pub = o["pub"] as? String, let raw = Data(base64Encoded: pub), Link.name(raw) == id, let n = o["name"] as? String, let k = o["kind"] as? String, let a = o["addr"] as? String, let p = o["port"] as? Int, let t = (o["added"] as? NSNumber)?.doubleValue, t < Date().timeIntervalSince1970 + 86400 else { continue }
            let g = (o["gone"] as? NSNumber)?.doubleValue, d = Member(id: id, name: String(n.prefix(30)), kind: k, pub: pub, addr: a, port: p, added: t, gone: g)
            if let i = devices.firstIndex(where: { $0.id == id }) {
                var x = devices[i]; if t > x.added, id != from, id != me { moved.append(id) }; if t > x.added || t == x.added && id == from { x.name = d.name; x.kind = d.kind; x.added = t; if id != me { x.addr = a; x.port = p } }; if let g { x.gone = max(g, x.gone ?? 0) }
                if x != devices[i] { devices[i] = x; changed = true }
            } else { devices.append(d); changed = true }
        }
        if let m = mine, !m.here { say("This Mac was removed from your Sarathi account."); stop(); me = ""; devices = []; try? FileManager.default.removeItem(at: folder.appendingPathComponent("account.json")); return }
        if changed { save(); tell(from); for d in devices where !d.here { wires.removeValue(forKey: d.id)?.close(); online.remove(d.id) }; for i in moved { wires.removeValue(forKey: i)?.close(); online.remove(i) }; nudges += 1; for d in others { call(d.id) } }   // one that moved to another network left a dead connection
    }

    // MARK: adding a device. The code holds this Mac's address and a one-time secret.

    nonisolated static let letters = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789") + ["0"]   // no I, L, O or 1
    nonisolated static func pack(_ ip: String, _ secret: [UInt8]) -> String {
        let b = ip.split(separator: ".").compactMap { UInt8($0) } + secret; var bits = b.flatMap { x in (0..<8).map { x >> (7 - $0) & 1 } }; let c = Data(SHA256.hash(data: Data(b))).first!; bits += (0..<3).map { c >> (7 - $0) & 1 }
        let s = stride(from: 0, to: 75, by: 5).map { letters[Int(bits[$0..<$0 + 5].reduce(0) { $0 << 1 | $1 })] }; return [s[0..<5], s[5..<10], s[10..<15]].map { String($0) }.joined(separator: "-")
    }
    nonisolated static func unpack(_ s: String) -> (String, [UInt8])? {
        let t = s.uppercased().filter { $0.isLetter || $0.isNumber }.compactMap { letters.firstIndex(of: $0) }; guard t.count == 15 else { return nil }
        let bits = t.flatMap { x in (0..<5).map { UInt8(x >> (4 - $0) & 1) } }, b = stride(from: 0, to: 72, by: 8).map { bits[$0..<$0 + 8].reduce(0) { $0 << 1 | $1 } }
        let c = Data(SHA256.hash(data: Data(b))).first!; guard (0..<3).allSatisfy({ bits[72 + $0] == c >> (7 - $0) & 1 }) else { return nil }; return (b[0..<4].map(String.init).joined(separator: "."), Array(b[4...]))
    }
    nonisolated static func stretch(_ secret: [UInt8]) -> Data { var o = Data(count: 32); let salt = Array("sarathi join".utf8); _ = o.withUnsafeMutableBytes { q in secret.withUnsafeBytes { p in CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), p.baseAddress!.assumingMemoryBound(to: CChar.self), secret.count, salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 60000, q.baseAddress!.assumingMemoryBound(to: UInt8.self), 32) } }; return o }
    func invite() { guard let ip = address ?? Link.here() else { state = "I can't find this Mac's network address. Is Wi-Fi or Tailscale on?"; return }; state = ""; var s = [UInt8](repeating: 0, count: 5); _ = SecRandomCopyBytes(kSecRandomDefault, 5, &s); code = Link.pack(ip, s); until = Date() + 600; tries = 0; if listening < 0 { listen() } }
    func cancel() { code = "" }
    /// Joins the account whose code this is. Nil when it worked.
    func join(_ text: String, called n: String = Link.called) async -> String? {
        guard let (ip, s) = Link.unpack(text) else { return "That code isn't right. Check each letter." }; let k = P256.KeyAgreement.PrivateKey(), pub = k.publicKey.rawRepresentation, p = joinPort
        let r: Result<(Data, [String: Any]), Error> = await Task.detached {
            do {
                let w = Wire(try Link.dial(ip, p)); defer { w.close() }; w.patience(15); let q = Link.stretch(s), kind = "mac"
                try w.writePlain(["v": 1, "join": pub.base64EncodedString(), "name": n, "kind": kind, "proof": Wire.mac(q, pub + Data((n + "|" + kind).utf8)).base64EncodedString()]); let a = try w.readPlain()
                if let why = a["no"] as? String { throw LinkError(why) }
                guard let b = (a["pub"] as? String).flatMap({ Data(base64Encoded: $0) }), let f = (a["proof"] as? String).flatMap({ Data(base64Encoded: $0) }), Wire.same(f, Wire.mac(q, b + pub)) else { throw LinkError("That device didn't prove it knows the code.") }; return .success((b, a))
            } catch { return .failure(error) }
        }.value
        switch r {
        case .failure(let e): return (e as? LinkError)?.why ?? "I couldn't reach that device. Is it on, with Tailscale connected?"
        case .success(let (b, a)):
            key = k; me = Link.name(pub); account = a["account"] as? String ?? "Sarathi"; let id = Link.name(b)
            devices = [myself(n), Member(id: id, name: a["name"] as? String ?? "Device", kind: a["kind"] as? String ?? "", pub: b.base64EncodedString(), addr: ip, port: joinPort, added: (a["added"] as? NSNumber)?.doubleValue ?? 0)]; save(); start(); return nil
        }
    }
    var joinPort = Link.port
    nonisolated private func welcome(_ w: Wire, _ o: [String: Any]) {
        let a = DispatchQueue.main.sync { MainActor.assumeIsolated { () -> [String: Any] in
            guard !code.isEmpty, Date() < until, let (_, s) = Link.unpack(code), tries < 5 else { code = ""; return ["no": "There's no code waiting. Press Add a device to get a new one."] }
            guard let pub = (o["join"] as? String).flatMap({ Data(base64Encoded: $0) }), pub.count == 64, let n = o["name"] as? String, let k = o["kind"] as? String, let f = (o["proof"] as? String).flatMap({ Data(base64Encoded: $0) }), Wire.same(f, Wire.mac(Link.stretch(s), pub + Data((n + "|" + k).utf8))) else { tries += 1; if tries > 4 { code = "" }; return ["no": "That code is wrong or has run out."] }
            code = ""; let t = Date().timeIntervalSince1970, mineP = key.publicKey.rawRepresentation, id = Link.name(pub); devices.removeAll { $0.id == id }
            devices.append(Member(id: id, name: String(n.prefix(30)), kind: k, pub: pub.base64EncodedString(), addr: "", port: 0, added: t)); save(); tell(); say("\(n) joined your Sarathi account.")
            return ["pub": mineP.base64EncodedString(), "proof": Wire.mac(Link.stretch(s), mineP + pub).base64EncodedString(), "account": account, "name": mine?.name ?? "Mac", "kind": "mac", "added": mine?.added ?? t]
        } }
        try? w.writePlain(a); usleep(200_000); w.close()
    }

    // MARK: connecting

    /// This Mac's Tailscale address, or its home network one.
    nonisolated static func here() -> String? {
        var p: UnsafeMutablePointer<ifaddrs>?, home: String?; guard getifaddrs(&p) == 0 else { return nil }; defer { freeifaddrs(p) }; var i = p
        while let x = i { defer { i = x.pointee.ifa_next }
            guard let a = x.pointee.ifa_addr, a.pointee.sa_family == UInt8(AF_INET), x.pointee.ifa_flags & UInt32(IFF_UP) != 0 else { continue }
            var b = [CChar](repeating: 0, count: 64); guard getnameinfo(a, socklen_t(a.pointee.sa_len), &b, 64, nil, 0, NI_NUMERICHOST) == 0 else { continue }; let s = String(cString: b), n = s.split(separator: ".").compactMap { Int($0) }; guard n.count == 4 else { continue }
            if n[0] == 100, (64...127).contains(n[1]) { return s }; if n[0] == 192 && n[1] == 168 || n[0] == 10 || n[0] == 172 && (16...31).contains(n[1]), String(cString: x.pointee.ifa_name).hasPrefix("en") { home = home ?? s }
        }
        return home
    }
    nonisolated static func socketAddress(_ ip: String, _ port: Int) -> sockaddr_in { var a = sockaddr_in(); a.sin_len = 16; a.sin_family = sa_family_t(AF_INET); a.sin_port = in_port_t(port).bigEndian; inet_pton(AF_INET, ip, &a.sin_addr); return a }
    nonisolated static func dial(_ ip: String, _ port: Int) throws -> Int32 {
        let fd = socket(AF_INET, SOCK_STREAM, 0); var a = socketAddress(ip, port); let f = fcntl(fd, F_GETFL); _ = fcntl(fd, F_SETFL, f | O_NONBLOCK)
        _ = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, 16) } }; var p = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0); var e: Int32 = 0, n: socklen_t = 4
        guard poll(&p, 1, 8000) == 1, getsockopt(fd, SOL_SOCKET, SO_ERROR, &e, &n) == 0, e == 0 else { Darwin.close(fd); throw LinkError("I couldn't reach that device. Is it on, with Tailscale connected?") }; _ = fcntl(fd, F_SETFL, f); return fd
    }
    func start() { guard exists, !running else { return }; running = true; listen(); for d in others { call(d.id) }; Task { while running { try? await Task.sleep(for: .seconds(25)); for w in wires.values { DispatchQueue.global().async { try? w.send(["do": "ping"]) } }; if let ip = address ?? Link.here(), let m = mine, m.addr != ip { for i in devices.indices where devices[i].id == me { devices[i].addr = ip; devices[i].added = Date().timeIntervalSince1970 }; save(); tell(); listen() } else if listening < 0 { listen() } } } }
    func stop() { running = false; code = ""; if listening >= 0 { shutdown(listening, SHUT_RDWR); Darwin.close(listening); listening = -1 }; wires.values.forEach { $0.close() }; wires = [:]; online = [] }
    private func listen() {
        if listening >= 0 { shutdown(listening, SHUT_RDWR); Darwin.close(listening); listening = -1 }; guard let ip = address ?? Link.here() else { return }
        let fd = socket(AF_INET, SOCK_STREAM, 0); var one: Int32 = 1; setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &one, 4); var a = Link.socketAddress(ip, at)
        guard withUnsafePointer(to: &a, { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(fd, $0, 16) } }) == 0, Darwin.listen(fd, 16) == 0 else { Darwin.close(fd); state = "Something else is using Sarathi's connection. Quit other copies of Sarathi."; return }; listening = fd; ears += 1; let turn = ears
        Thread.detachNewThread { [weak self] in while true { let c = accept(fd, nil, nil); if c < 0 { if errno == EINTR || errno == ECONNABORTED { continue }; DispatchQueue.main.async { if let self, self.ears == turn, self.listening == fd { Darwin.close(fd); self.listening = -1 } }; return }; let w = Wire(c); w.patience(15)
            let room = DispatchQueue.main.sync { MainActor.assumeIsolated { () -> Bool in guard let self, self.inside < 24 else { return false }; self.inside += 1; return true } }; if !room { w.close(); continue }
            Thread.detachNewThread { self?.answer(w); DispatchQueue.main.async { self?.inside -= 1 } } } }
    }
    nonisolated private func known(_ id: String) -> (P256.KeyAgreement.PrivateKey, Data, String, Member)? { DispatchQueue.main.sync { MainActor.assumeIsolated { devices.first { $0.id == id && $0.here && id != me }.flatMap { d in Data(base64Encoded: d.pub).map { (key, $0, me, d) } } } } }
    nonisolated private func answer(_ w: Wire) {
        do {
            let o = try w.readPlain(); if o["join"] != nil { welcome(w, o); return }
            guard let from = o["from"] as? String, let e = (o["eph"] as? String).flatMap({ Data(base64Encoded: $0) }), let (key, pub, me, _) = known(from), o["to"] as? String == me else { w.close(); return }
            let mine = P256.KeyAgreement.PrivateKey(), mp = mine.publicKey.rawRepresentation, fresh = try Wire.shared(mine, e); try w.writePlain(["eph": mp.base64EncodedString()]); w.agree(try Wire.shared(key, pub), fresh, e, mp, from, me, client: false); try use(w)
        } catch { w.close() }
    }
    /// Keeps trying to reach a device that listens, a little less often each time.
    private var calling: Set<String> = [], nudges = 0, ears = 0
    private func call(_ id: String) {
        guard running, !calling.contains(id), let d = devices.first(where: { $0.id == id }), d.here, d.port > 0, !d.addr.isEmpty else { return }; calling.insert(id)
        Thread.detachNewThread { [weak self] in
            var wait = 2.0
            while let self, let (key, pub, me, d) = self.known(id), d.port > 0, DispatchQueue.main.sync(execute: { MainActor.assumeIsolated { self.running } }) {
                if DispatchQueue.main.sync(execute: { MainActor.assumeIsolated { self.wires[id] } }) == nil {
                    do {
                        let w = Wire(try Link.dial(d.addr, d.port)); w.patience(15); let mine = P256.KeyAgreement.PrivateKey(), mp = mine.publicKey.rawRepresentation
                        do { try w.writePlain(["v": 1, "from": me, "to": id, "eph": mp.base64EncodedString()]); guard let e = (try w.readPlain()["eph"] as? String).flatMap({ Data(base64Encoded: $0) }) else { throw LinkError("") }; w.agree(try Wire.shared(key, pub), try Wire.shared(mine, e), mp, e, me, id, client: true); wait = 2; try self.use(w) } catch { w.close() }
                    } catch {}
                }
                let count = { DispatchQueue.main.sync { MainActor.assumeIsolated { self.nudges } } }, was = count(); var n = 0.0; while n < wait, count() == was { Thread.sleep(forTimeInterval: 1); n += 1 }; wait = count() == was ? min(60, wait * 1.6) : 2
            }
            DispatchQueue.main.async { _ = self?.calling.remove(id) }
        }
    }
    /// Runs one connection until it closes.
    nonisolated private func use(_ w: Wire) throws {
        let hello = DispatchQueue.main.sync { MainActor.assumeIsolated { list() } }; try w.send(["do": "list", "devices": hello]); var first = true; defer { w.close(); DispatchQueue.main.async { if self.wires[w.peer] === w { self.wires[w.peer] = nil; self.online.remove(w.peer) } } }
        while true {
            let o = try w.receive()
            if first { first = false; w.patience(90); let ok = DispatchQueue.main.sync { MainActor.assumeIsolated { () -> Bool in guard devices.contains(where: { $0.id == w.peer && $0.here }) else { return false }; wires[w.peer] = w; online.insert(w.peer); return true } }; if !ok { return } }
            if o["re"] != nil { w.answered(o); continue }
            switch o["do"] as? String {
            case "list": if let l = o["devices"] as? [[String: Any]] { DispatchQueue.main.async { self.merge(l, from: w.peer) } }
            case "ping": try w.send(["do": "pong"])   // so a sleeping phone only has to answer
            case "pong": break
            case let s?: let id = o["id"] as? Int ?? 0; Task { var r = await self.serve(s, o, w.peer); r["re"] = id; let x = r; DispatchQueue.global().async { try? w.send(x) } }
            default: break
            }
        }
    }

    // MARK: what another device can ask for

    private var coming: [String: (FileHandle, URL, Int)] = [:]
    private func serve(_ s: String, _ o: [String: Any], _ from: String) async -> [String: Any] {
        guard let d = devices.first(where: { $0.id == from && $0.here }) else { return ["text": "This device isn't in the account."] }
        switch s {
        case "say": let (t, ask) = await handle(String((o["text"] as? String ?? "").prefix(1000)), o["sure"] as? Bool ?? false); return ask ? ["ask": t] : ["text": t]
        case "shot": return ["text": await picture(for: d)]
        case "send": guard let q = o["what"] as? String, let t = devices.first(where: { $0.id == o["to"] as? String && $0.here }) else { return ["text": "I don't know that device."] }; return ["text": await send(q, t)]
        case "ring": Link.ring(); return ["text": "\(mine?.name ?? "This Mac") is making a sound."]
        case "file":
            guard let n = o["name"] as? String, let b = (o["data"] as? String).flatMap({ Data(base64Encoded: $0) }), let at = o["at"] as? Int, let tag = o["tag"] as? String else { return ["no": "That file didn't arrive properly."] }; let k = from + tag
            do {
                if at == 0 { guard coming.count < 8 else { return ["no": "Too many files at once."] }; let f = try Link.place(n); FileManager.default.createFile(atPath: f.path + ".part", contents: nil); coming[k] = (try FileHandle(forWritingTo: URL(fileURLWithPath: f.path + ".part")), f, 0) }
                guard let c = coming[k], c.2 == at else { return ["no": "Part of the file went missing."] }; try c.0.write(contentsOf: b); coming[k] = (c.0, c.1, at + b.count)
                if o["last"] as? Bool == true { try c.0.close(); coming[k] = nil; try FileManager.default.moveItem(atPath: c.1.path + ".part", toPath: c.1.path); try? Link.quarantine(c.1); arrived(c.1, d, o["show"] as? Bool ?? false) }; return ["ok": true]
            } catch { coming[k] = nil; return ["no": "I couldn't save the file. The disk may be full, or macOS hasn't let me use Downloads."] }
        case "think":   // another of your devices borrows this one's online brain
            guard Cloud.ready else { return ["no": "\(mine?.name ?? "The Mac")'s online brain is off, or resting."] }
            do { return ["text": try await Cloud.ask(String((o["rules"] as? String ?? "").prefix(6000)), [("user", String((o["text"] as? String ?? "").prefix(14_000)))], most: 900)] } catch { return ["no": Cloud.trouble.isEmpty ? "The online brain didn't answer." : Cloud.trouble] }
        case "clip": let t = String((o["text"] as? String ?? "").prefix(100_000)); NSPasteboard.general.clearContents(); NSPasteboard.general.setString(t, forType: .string); say("Copied from \(d.name). Paste it anywhere."); return ["text": "It's on \(mine?.name ?? "the Mac")'s clipboard."]
        default: return ["text": "\(mine?.name ?? "This Mac") needs a newer Sarathi for that."]
        }
    }
    /// Downloads, in a folder called Sarathi. Never writes over a file, and never opens one.
    nonisolated static func place(_ name: String) throws -> URL {
        let dir = (testFolder ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")).appendingPathComponent("Sarathi"); try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var n = (name.replacingOccurrences(of: "\\", with: "/") as NSString).lastPathComponent.filter { !"/:\0".contains($0) }.trimmingCharacters(in: CharacterSet(charactersIn: ". ").union(.controlCharacters)); if n.isEmpty { n = "file" }; n = String(n.suffix(120)); var f = dir.appendingPathComponent(n), i = 2
        while FileManager.default.fileExists(atPath: f.path) || FileManager.default.fileExists(atPath: f.path + ".part") { let e = (n as NSString).pathExtension; f = dir.appendingPathComponent((n as NSString).deletingPathExtension + " \(i)" + (e.isEmpty ? "" : "." + e)); i += 1 }; return f
    }
    nonisolated(unsafe) static var testFolder: URL?
    nonisolated static func quarantine(_ u: URL) throws { var u = u, v = URLResourceValues(); v.quarantineProperties = [kLSQuarantineAgentNameKey as String: "SARATHI"]; try u.setResourceValues(v) }
    static func ring() { let s = NSSound(named: "Submarine") ?? NSSound(named: "Ping"); for i in 0..<6 { DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 1.2) { s?.stop(); s?.play() } } }
    static var locked: Bool { (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false }

    // MARK: asking another device

    private func away(_ d: Member) -> String { "I can't reach \(d.name). Is it on and awake, with Sarathi open\(d.addr.hasPrefix("100.") || (mine?.addr ?? "").hasPrefix("100.") ? " and Tailscale connected" : "")?" }
    func tell(_ d: Member, _ text: String, sure: Bool = false) async -> (String, Bool) {
        guard let w = wires[d.id] else { return (away(d), false) }; guard let r = await w.ask(["do": "say", "text": text, "sure": sure], 75) else { return ("\(d.name) didn't answer.", false) }
        if let q = r["ask"] as? String { return (q, true) }; return (r["text"] as? String ?? "Done.", false)
    }
    func ask(_ d: Member, _ o: [String: Any], _ s: Double = 75) async -> String { guard let w = wires[d.id] else { return away(d) }; return (await w.ask(o, s))?["text"] as? String ?? "\(d.name) didn't answer." }
    func give(_ f: URL, _ d: Member, show: Bool = false) async -> String {
        guard let w = wires[d.id] else { return away(d) }; var dir: ObjCBool = false; guard FileManager.default.fileExists(atPath: f.path, isDirectory: &dir), !dir.boolValue, let h = try? FileHandle(forReadingFrom: f) else { return "I can't open \(f.lastPathComponent)." }; defer { try? h.close() }
        var at = 0; let tag = UUID().uuidString, size = ((try? FileManager.default.attributesOfItem(atPath: f.path))?[.size] as? Int) ?? 0; guard size > 0 else { return "\(f.lastPathComponent) is empty, or still in iCloud." }
        while at < size {
            guard let b = try? h.read(upToCount: 512 * 1024), !b.isEmpty else { return "I couldn't read all of \(f.lastPathComponent)." }
            guard let r = await w.ask(["do": "file", "name": f.lastPathComponent, "tag": tag, "at": at, "data": b.base64EncodedString(), "last": at + b.count >= size, "show": show], 60) else { return "\(d.name) disconnected before all of it arrived." }; if r["ok"] as? Bool != true { return r["no"] as? String ?? "\(d.name) couldn't save it." }; at += b.count
        }
        return "Sent \(f.lastPathComponent) to \(d.name)."
    }
    private func picture(for d: Member) async -> String {
        if Link.locked { return "\(mine?.name ?? "The Mac") is locked, so I can't see its screen." }; if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess(); return "On \(mine?.name ?? "the Mac"), macOS needs your OK first: System Settings, Privacy & Security, Screen & System Audio Recording, SARATHI." }
        let f = FileManager.default.temporaryDirectory.appendingPathComponent("\(mine?.name ?? "Mac") screen \(Int(Date().timeIntervalSince1970)).png"); _ = await Task.detached { Store.sh("/usr/sbin/screencapture", ["-x", f.path]) }.value; defer { try? FileManager.default.removeItem(at: f) }
        let r = await give(f, d, show: true); return r.hasPrefix("Sent") ? "Here's \(mine?.name ?? "the Mac")'s screen." : r
    }
    /// "my essay", "the latest screenshot", "this" (the clipboard)
    func send(_ what: String, _ d: Member) async -> String {
        if what.range(of: "(?i)^(?:this|that|it|(?:the |my )?clipboard|what i(?:'ve)? (?:just )?copied|this text|this link)$", options: .regularExpression) != nil {
            let b = NSPasteboard.general; if b.types?.contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) == true { return "That was copied from a password app, so I won't send it." }
            if let u = (b.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL])?.first { return await give(u, d) }
            guard let t = b.string(forType: .string), !t.isEmpty else { return "Copy it first, then ask me to send it." }; return await ask(d, ["do": "clip", "text": t])
        }
        guard let f = await Task.detached(operation: { Mac.find(what) }).value.first else { return "I couldn't find a file called “\(what)” on \(mine?.name ?? "this Mac")." }; return await give(URL(fileURLWithPath: f), d)
    }
}

/// Works out which device you mean. Only used once you have an account, so nothing else changes. Same rules on every device.
enum Where {
    enum Job: Equatable { case say(String, String), all(String), shot(String), ring(String), send(String, String?, String), list, here(String) }   // the ids of devices
    static func names(_ d: Member) -> [String] {
        let n = NSRegularExpression.escapedPattern(for: d.name.lowercased()); let w = d.name.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 && !["the", "my", "galaxy", "samsung", "air", "pro", "latitude"].contains($0) }.map { NSRegularExpression.escapedPattern(for: $0) }
        return [n] + w + (d.kind == "mac" ? ["mac ?book(?: air| pro)?", "mac", "imac"] : d.kind == "windows" ? ["windows(?: pc| laptop| computer)?", "pc", "laptop"] : ["phone", "mobile(?: phone)?", "android(?: phone)?", "cell ?phone"])
    }
    nonisolated(unsafe) static var last = "", at = Date.distantPast
    /// The same as parse, but it also knows what "do that on my Mac" and "on the Dell too" mean: the last thing you asked for.
    static func said(_ raw: String, _ devices: [Member], me: String) -> Job? {
        func text(_ j: Job?) -> String? { switch j { case .say(_, let s), .here(let s), .all(let s): return s; default: return nil } }
        func again(_ j: Job?) -> Bool { text(j)?.range(of: "^(?:(?:do|open|play|search|show|run) )?(?:that|it|this|(?:the )?same(?: thing)?|too|also|as well|instead)(?: too| also| again| as well| instead)?$", options: [.regularExpression, .caseInsensitive]) != nil }
        var j = parse(raw, devices, me: me); if j == nil, let k = parse(Rules.tidy(raw) + " instead", devices, me: me), text(k) == "instead" { j = k }
        guard again(j) else { last = raw; at = Date(); return j }; guard !last.isEmpty, Date().timeIntervalSince(at) < 600 else { return parse(raw, devices, me: me) }
        at = Date(); let s = text(parse(last, devices, me: me)) ?? Rules.tidy(last); switch j { case .say(let d, _): return .say(d, s); case .all: return .all(s); default: return .here(s) }
    }
    static func parse(_ raw: String, _ devices: [Member], me: String) -> Job? {
        let t = Rules.tidy(raw).replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "\\bmy(?=(?:mac(?:book)?|pc|laptop|phone|dell|mobile)\\b)", with: "my ", options: [.regularExpression, .caseInsensitive]); guard devices.count > 1 else { return nil }
        // "phone" means your only phone, or the first one that has that word in its name.
        var words: [(String, String)] = []; for d in devices { for n in names(d) where !words.contains(where: { $0.0 == n }) { words.append((n, d.id)) } }
        words.sort { $0.0.count > $1.0.count }; let any = "(?:the |my |your |this )?(" + words.map(\.0).joined(separator: "|") + ")(?:'s)?", every = "(?:all|every|each)(?: of)?(?: my| the)? ?(?:devices?|computers?|screens?|things)?|everything|everywhere"
        func id(_ s: String) -> String? { words.first { s.range(of: "(?i)^(?:" + $0.0 + ")$", options: .regularExpression) != nil }?.1 }
        func m(_ p: String) -> [String]? { guard let r = try? NSRegularExpression(pattern: "^(?:" + p + ")$", options: .caseInsensitive), let x = r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)) else { return nil }; return (0..<x.numberOfRanges).map { Range(x.range(at: $0), in: t).map { String(t[$0]) } ?? "" } }
        func to(_ i: String, _ s: String) -> Job { i == me ? .here(s) : .say(i, s) }
        if m("(?:show |list |what are |which )?(?:me )?(?:all )?(?:my |the )?(?:linked |connected |sarathi )?devices(?: (?:are )?(?:connected|online|linked|on|in my account|do i have))?") != nil { return .list }
        if let x = m("(?:send|copy|transfer|share|give|beam|put)(?: me)? (.+?) from \(any) (?:to|on(?:to)?|over to) \(any)"), let a = id(x[2]), let b = id(x[3]) { return a == b ? nil : .send(clean(x[1]), a == me ? nil : a, b) }
        if let x = m("(?:send|copy|transfer|share|beam)(?: me)? (.+?) (?:to|onto|over to) \(any)"), let b = id(x[2]), x[1].range(of: "(?i)^(?:a |an )?(?:text|message|msg|email|sms|whatsapp)", options: .regularExpression) == nil { return b == me ? nil : .send(clean(x[1]), nil, b) }
        if let x = m("(?:send|get|fetch|bring|copy|give)(?: me)? (.+?) (?:from|off) \(any)(?: (?:to )?(?:here|me|this (?:mac|pc|phone|computer)))?"), let a = id(x[2]), a != me { return .send(clean(x[1]), a, me) }
        if let x = m("(?:take |get |grab |show |send )?(?:me )?(?:an? |the )?(?:screen ?shot|picture|photo)(?: of)?(?: the)?(?: screen)? (?:of|on|from) \(any)(?:(?: screen)?(?: and (?:show|send|give)(?: it)?(?: to)?(?: me)?(?: it)?(?: here)?)?)") ?? m("(?:show|see|what's on)(?: me)?(?: what's on)? \(any) screen"), let a = id(x[1]) { return a == me ? nil : .shot(a) }
        if let x = m("(?:find|ring|locate|where(?:'s| is)|make) \(any)(?: (?:ring|beep|make a (?:sound|noise)|phone|laptop))*"), let a = id(x[1]) { return .ring(a) }
        if m("lock (?:\(every))") != nil { return .all("lock") }
        if let x = m("(lock|mute|unmute|restart|shut ?down|sleep) \(any)"), let a = id(x[2]) { return to(a, x[1].lowercased() == "lock" ? "lock my screen" : x[1]) }
        if let x = m("(?:what's|whats|what is|how's|how is|check|show me)(?: the| my)?(?: battery)(?: level| percentage| charge)? (?:on|of|in|for|left on) \(any)") ?? m("(?:what's|whats|what is|how's|check) \(any) battery(?: level| percentage)?") ?? m("how much battery (?:does|is left on|is on) \(any)(?: have(?: left)?)?"), let a = id(x[1]) { return to(a, "battery") }
        if let x = m("(?:on|in) (?:\(every)),? (.+)") ?? m("(.+) on (?:\(every))") { return .all(x[1]) }
        if let x = m("((?:open |launch |start )?(?:ms |microsoft )?paint)(?: app)?,? (?:in|on) \(any),?((?: and| then)+ .+)"), let a = id(x[2]) { return to(a, x[1] + x[3]) }   // "open Paint in Windows and draw a house"
        let doing = "(?:draw|sketch|doodle|do|open|launch|start|close|quit|play|pause|resume|search|google|look up|type|write|turn|set|go to|make|create|run|read|skip|switch|increase|decrease|scroll|show|find)\\b", inside = "(?:on|from|using|in (?=(?:the|my|your|this) ))"   // "open Chrome in my MacBook and search for cats"
        if let x = m("(\(doing) .+?),? \(inside) ?\(any),? ((?:and|then) .+)"), let a = id(x[2]), x[3].range(of: "^.+ \(inside) ?\(any)$", options: [.regularExpression, .caseInsensitive]) == nil { return to(a, x[1] + " " + x[3]) }
        if let x = m("(\(doing) .+?),? \(inside) ?\(any)"), let a = id(x[2]) { return to(a, x[1]) }
        if let x = m("(?:on|in) \(any)[,:]? (.+)"), let a = id(x[1]) { return to(a, x[2]) }
        if let x = m("(?:tell|ask|get|make|have) \(any) to (.+)"), let a = id(x[1]) { return to(a, x[2]) }
        if let x = m("(.+?),? (?:on|from) \(any)"), let a = id(x[2]), x[1].split(separator: " ").count < 40 { return to(a, x[1]) }
        // Only the Windows app can draw, in Paint.
        if let w = devices.first(where: { $0.kind == "windows" }), m("(?:open |launch |start )(?:ms |microsoft )?paint\\b.*|(?:draw|sketch|doodle) (?!(?:up|out|on|from|attention|it|that|this|conclusions?|a conclusion|the (?:curtains|line))\\b).+") != nil { return to(w.id, t) }
        return nil
    }
    private static func clean(_ s: String) -> String { let x = s.trimmingCharacters(in: .whitespaces); return x.range(of: "(?i)^(?:the |my )?clipboard$", options: .regularExpression) != nil ? x : x.replacingOccurrences(of: "(?i)^(?:the |my |a )?(?:files? (?:called |named )?)?", with: "", options: .regularExpression) }
}

struct AccountCard: View {
    @ObservedObject var link = Link.shared
    @State private var name = ""
    @State private var code = ""
    @State private var wrong = ""
    @State private var joining = false
    @State private var busy = false
    @State private var leaving = false
    @State private var dropping: Member?
    private var qr: NSImage? { let f = CIFilter.qrCodeGenerator(); f.message = Data("sarathi://join/\(link.code)".utf8); guard let o = f.outputImage?.transformed(by: .init(scaleX: 5, y: 5)), let c = CIContext().createCGImage(o, from: o.extent) else { return nil }; return NSImage(cgImage: c, size: NSSize(width: 110, height: 110)) }
    var body: some View {
        Card {
            Text(link.exists ? "\(link.account)'s devices" : "Your devices, one Sarathi").font(.system(size: 12, weight: .semibold))
            if link.exists {
                ForEach(link.devices.filter(\.here)) { d in
                    HStack(spacing: 6) {
                        Image(systemName: d.icon).frame(width: 18); Text(d.name); Spacer()
                        Text(d.id == link.me ? "this Mac" : link.online.contains(d.id) ? "connected" : "not reachable").foregroundStyle(link.online.contains(d.id) ? Color.green : .secondary)
                        if d.id != link.me { Button("Remove") { dropping = d } }
                    }
                }
                if let d = dropping { HStack { Text("Remove \(d.name)? It can't reach your other devices any more.").fixedSize(horizontal: false, vertical: true); Spacer(); Button("Remove") { link.remove(d); dropping = nil }; Button("Keep") { dropping = nil } } }
                if link.code.isEmpty { HStack { Button("Add a device") { link.invite() }; Spacer(); if leaving { Text("Leave the account on this Mac?"); Button("Leave") { link.leave(); leaving = false }; Button("Stay") { leaving = false } } else { Button("Leave") { leaving = true } } } }
                else {
                    HStack(alignment: .top, spacing: 10) {
                        if let q = qr { Image(nsImage: q).interpolation(.none).accessibilityLabel("Code to scan with a phone") }
                        VStack(alignment: .leading, spacing: 6) { Text(link.code).font(.system(size: 14, weight: .bold, design: .monospaced)).textSelection(.enabled); Text("In Sarathi on the other device, choose Join, and type this. It works once, for 10 minutes. Only use it on your own devices.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true); Button("Cancel") { link.cancel() } }
                    }
                }
                Text("Try: open YouTube on the \(link.others.first?.name ?? "Dell"), or send my essay to my phone.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            } else if joining {
                HStack { TextField("Code from your other device", text: $code).textFieldStyle(.roundedBorder).onSubmit(go); Button(busy ? "Joining…" : "Join", action: go).disabled(busy || code.isEmpty); Button("Back") { joining = false; wrong = "" } }
            } else {
                HStack { TextField("Your name", text: $name).textFieldStyle(.roundedBorder).onSubmit { link.create(name) }; Button("Create") { link.create(name) }; Button("Join") { joining = true } }
                Text("Control your computers and phone from any of them. Create the account on one, then join from the others. It lives only on your devices, and there's no password to steal.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if !wrong.isEmpty || !link.state.isEmpty { Text(wrong.isEmpty ? link.state : wrong).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true) }
        }.font(.system(size: 11)).controlSize(.small)
    }
    private func go() { busy = true; wrong = ""; Task { @MainActor in wrong = await link.join(code) ?? ""; busy = false; if wrong.isEmpty { joining = false; code = "" } } }
}
