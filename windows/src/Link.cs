using System;
using System.Collections;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;

namespace Sarathi {
/// One of your devices, in your private account. The Mac version of all this is app/Link.swift, and docs/devices.md says how they talk.
public class Member {
    public string id = "", name = "", kind = "", pub = "", addr = ""; public int port; public double added, gone;
    public bool Here { get { return gone == 0 || gone < added; } }
}
public class LinkError : Exception { public LinkError(string s) : base(s) { } }

/// Elliptic-curve keys, the kind all three systems share: P-256, written as 64 bytes.
public class Key : IDisposable {
    readonly CngKey k; public readonly byte[] Pub;
    Key(CngKey c) { k = c; Pub = c.Export(CngKeyBlobFormat.EccPublicBlob).Skip(8).ToArray(); }
    public static Key New() { return new Key(CngKey.Create(CngAlgorithm.ECDiffieHellmanP256, null, new CngKeyCreationParameters { ExportPolicy = CngExportPolicies.AllowPlaintextExport })); }
    public static Key Load(byte[] b) { return new Key(CngKey.Import(b, CngKeyBlobFormat.EccPrivateBlob)); }
    public byte[] Save() { return k.Export(CngKeyBlobFormat.EccPrivateBlob); }
    public byte[] Shared(byte[] pub) {
        if (pub.Length != 64) throw new LinkError("That isn't Sarathi."); var head = new byte[] { 0x45, 0x43, 0x4B, 0x31, 32, 0, 0, 0 };
        using (var o = CngKey.Import(head.Concat(pub).ToArray(), CngKeyBlobFormat.EccPublicBlob)) using (var d = new ECDiffieHellmanCng(k) { KeyDerivationFunction = ECDiffieHellmanKeyDerivationFunction.Hash, HashAlgorithm = CngAlgorithm.Sha256 }) return d.DeriveKeyMaterial(o);
    }
    public void Dispose() { k.Dispose(); }
}

/// One encrypted connection to one of your devices.
public class Wire {
    readonly TcpClient c; readonly NetworkStream s; public string Peer = ""; byte[] o, om, i, im; ulong sent, got; readonly object gate = new object(); readonly Dictionary<int, Action<Dictionary<string, object>>> waiting = new Dictionary<int, Action<Dictionary<string, object>>>(); int next = 1; bool closed;
    public Wire(TcpClient t) { c = t; c.NoDelay = true; s = c.GetStream(); }
    public void Patience(int sec) { s.ReadTimeout = s.WriteTimeout = sec * 1000; }
    public static JavaScriptSerializer Js { get { return new JavaScriptSerializer { MaxJsonLength = 8000000, RecursionLimit = 20 }; } }
    byte[] Read(int n) { var b = new byte[n]; int k = 0; while (k < n) { int r = s.Read(b, k, n - k); if (r <= 0) throw new LinkError("The connection closed."); k += r; } return b; }
    byte[] ReadBlock(int most) { var h = Read(4); long n = (long)h[0] << 24 | (long)h[1] << 16 | (long)h[2] << 8 | h[3]; if (n <= 0 || n > most) throw new LinkError("That isn't Sarathi."); return Read((int)n); }
    void WriteBlock(byte[] b) { var a = new byte[b.Length + 4]; a[0] = (byte)(b.Length >> 24); a[1] = (byte)(b.Length >> 16); a[2] = (byte)(b.Length >> 8); a[3] = (byte)b.Length; b.CopyTo(a, 4); s.Write(a, 0, a.Length); }
    public Dictionary<string, object> ReadPlain() { return Js.Deserialize<Dictionary<string, object>>(Encoding.UTF8.GetString(ReadBlock(4096))); }
    public void WritePlain(object x) { WriteBlock(Encoding.UTF8.GetBytes(Js.Serialize(x))); }
    public static byte[] Hash(params byte[][] a) { using (var h = SHA256.Create()) return h.ComputeHash(a.SelectMany(x => x).ToArray()); }
    public static byte[] Mac(byte[] k, params byte[][] a) { using (var h = new HMACSHA256(k)) return h.ComputeHash(a.SelectMany(x => x).ToArray()); }
    public static bool Same(byte[] a, byte[] b) { if (a.Length != b.Length) return false; int d = 0; for (int n = 0; n < a.Length; n++) d |= a[n] ^ b[n]; return d == 0; }
    static byte[] U(string x) { return Encoding.UTF8.GetBytes(x); }
    public void Agree(byte[] fixedKey, byte[] fresh, byte[] ephC, byte[] ephS, string idC, string idS, bool client) {
        var k = Hash(fixedKey, fresh, U("sarathi1"), ephC, ephS, U(idC), U(idS)); byte[] ce = Mac(k, U("c enc")), cm = Mac(k, U("c mac")), se = Mac(k, U("s enc")), sm = Mac(k, U("s mac"));
        if (client) { o = ce; om = cm; i = se; im = sm; Peer = idS; } else { o = se; om = sm; i = ce; im = cm; Peer = idC; }
    }
    static byte[] Count(ulong n) { var b = BitConverter.GetBytes(n); Array.Reverse(b); return b; }
    static byte[] Aes(bool enc, byte[] key, byte[] iv, byte[] d, int from) { using (var a = new AesCryptoServiceProvider { Mode = CipherMode.CBC, Padding = PaddingMode.PKCS7, KeySize = 256 }) using (var t = enc ? a.CreateEncryptor(key, iv) : a.CreateDecryptor(key, iv)) return t.TransformFinalBlock(d, from, d.Length - from); }
    public void Send(object x) {
        var d = U(Js.Serialize(x)); lock (gate) { var iv = new byte[16]; using (var r = new RNGCryptoServiceProvider()) r.GetBytes(iv); var e = Aes(true, o, iv, d, 0); var body = new byte[16 + e.Length]; iv.CopyTo(body, 0); e.CopyTo(body, 16); var m = Mac(om, Count(sent++), body); var all = new byte[body.Length + 32]; body.CopyTo(all, 0); m.CopyTo(all, body.Length); WriteBlock(all); }
    }
    public Dictionary<string, object> Receive() {
        var b = ReadBlock(3000000); if (b.Length < 64) throw new LinkError("A message arrived damaged."); var body = new byte[b.Length - 32]; Array.Copy(b, body, body.Length); var m = new byte[32]; Array.Copy(b, body.Length, m, 0, 32);
        if (!Same(m, Mac(im, Count(got), body))) throw new LinkError("That device isn't in your account."); got++; var iv = new byte[16]; Array.Copy(body, iv, 16); return Js.Deserialize<Dictionary<string, object>>(Encoding.UTF8.GetString(Aes(false, i, iv, body, 16)));
    }
    /// Asks the other device something and waits. Null if the answer never comes.
    public Dictionary<string, object> Ask(Dictionary<string, object> x, int seconds) {
        Dictionary<string, object> r = null; using (var e = new ManualResetEvent(false)) { int id; lock (waiting) { if (closed) return null; id = next++; waiting[id] = v => { r = v; try { e.Set(); } catch (ObjectDisposedException) { } }; } x["id"] = id; try { Send(x); e.WaitOne(seconds * 1000); } catch (Exception) { } lock (waiting) waiting.Remove(id); } return r;
    }
    public void Answered(Dictionary<string, object> x) { Action<Dictionary<string, object>> w; int id = Convert.ToInt32(x["re"]); lock (waiting) { if (!waiting.TryGetValue(id, out w)) return; waiting.Remove(id); } w(x); }
    public void Close() { Action<Dictionary<string, object>>[] w; lock (waiting) { closed = true; w = waiting.Values.ToArray(); waiting.Clear(); } try { c.Close(); } catch (Exception) { } foreach (var f in w) f(null); }
}

/// Your private account: your own computers and phones, joined straight to each other, with no server.
public class Link {
    public const int Port = 47821;
    public static readonly Link One = new Link();
    public List<Member> Devices = new List<Member>(); public string Me = "", Account = "", Code = "", State = ""; Key key; readonly Dictionary<string, Wire> wires = new Dictionary<string, Wire>(); readonly HashSet<string> calling = new HashSet<string>(); DateTime until; int tries, inside; TcpListener ear; bool running, listens;
    public string Folder = Path.Combine(Life.Folder, "account"), Address; public int At = Port, JoinPort = Port;
    /// Does what another of your devices asked: words, already sure, and back come the answer and whether it needs a yes.
    public Func<string, bool, KeyValuePair<string, bool>> Handle = (t, s) => new KeyValuePair<string, bool>("I'm not ready yet.", false);
    public Action<string, Member, bool> Arrived = (f, d, show) => { }; public Action<string> Say = s => { }; public Action Changed = () => { }; public Action<string> SetClip = s => { };
    public Func<string> GetClip = () => ""; public Func<string> Picture = () => null;
    public bool Exists { get { return Me != ""; } }
    public List<Member> Here { get { lock (this) return Devices.Where(d => d.Here).ToList(); } }
    public List<Member> Others { get { return Here.Where(d => d.id != Me).ToList(); } }
    public Member Mine { get { lock (this) return Devices.FirstOrDefault(d => d.id == Me); } }
    string MyName { get { var m = Mine; return m == null ? "This PC" : m.name; } }
    public bool Online(string id) { lock (this) return wires.ContainsKey(id); }
    static double Now { get { return (DateTime.UtcNow - new DateTime(1970, 1, 1)).TotalSeconds; } }
    static byte[] U(string x) { return Encoding.UTF8.GetBytes(x); }
    public static string Name(byte[] pub) { return string.Concat(Wire.Hash(pub).Take(8).Select(b => b.ToString("x2"))); }

    // --- keeping it, encrypted for this Windows user
    string FileName { get { return Path.Combine(Folder, "account.bin"); } }
    public class Saved { public string account = "", key = ""; public bool listens; public List<Member> devices = new List<Member>(); }
    public void Load() { try { if (!File.Exists(FileName)) return; var s = Wire.Js.Deserialize<Saved>(Encoding.UTF8.GetString(ProtectedData.Unprotect(File.ReadAllBytes(FileName), null, DataProtectionScope.CurrentUser))); key = Key.Load(Convert.FromBase64String(s.key)); Account = s.account; Devices = s.devices; listens = s.listens; Me = Name(key.Pub); } catch (Exception) { State = "I couldn't open your Sarathi account. Join it again."; } }
    void Save() { lock (this) try { Directory.CreateDirectory(Folder); File.WriteAllBytes(FileName + ".new", ProtectedData.Protect(U(Wire.Js.Serialize(new Saved { account = Account, key = Convert.ToBase64String(key.Save()), devices = Devices, listens = listens })), null, DataProtectionScope.CurrentUser)); if (File.Exists(FileName)) File.Replace(FileName + ".new", FileName, null); else File.Move(FileName + ".new", FileName); } catch (IOException) { State = "I couldn't save the account. Is the disk full?"; } }
    Member Myself(string name) { return new Member { id = Me, name = name, kind = "windows", pub = Convert.ToBase64String(key.Pub), addr = listens ? Address ?? Ip() ?? "" : "", port = listens ? At : 0, added = Now }; }
    /// The maker's name if it says something, or the PC's.
    public static string Called { get { try { using (var k = Microsoft.Win32.Registry.LocalMachine.OpenSubKey(@"HARDWARE\DESCRIPTION\System\BIOS")) { var m = Regex.Match(((k.GetValue("SystemManufacturer") ?? "") + " " + (k.GetValue("SystemProductName") ?? "")), "Dell|HP|Lenovo|Asus|Acer|Surface|MSI|Samsung|Razer|LG", RegexOptions.IgnoreCase); if (m.Success) return m.Value; } } catch (Exception) { } return "Windows PC"; } }
    /// The first device of an account has to be reachable, so this one listens. Windows asks you about its firewall then.
    public void Create(string name, string called) { key = Key.New(); Me = Name(key.Pub); Account = name.Trim() == "" ? "Sarathi" : name.Trim(); listens = true; Devices = new List<Member> { Myself(called) }; Save(); Start(); }
    public void Leave() { lock (this) { var m = Mine; if (m != null) m.gone = Now + 1; } Tell(""); Thread.Sleep(300); Stop(); lock (this) { Me = ""; Devices = new List<Member>(); } try { File.Delete(FileName); } catch (IOException) { } Changed(); }
    public void Remove(Member d) { d.gone = Now + 1; Save(); Tell(""); Thread.Sleep(200); Cut(d.id); Changed(); }
    void Cut(string id) { Wire w; lock (this) { if (!wires.TryGetValue(id, out w)) return; wires.Remove(id); } w.Close(); }
    List<Dictionary<string, object>> List() { lock (this) return Devices.Select(d => { var o = new Dictionary<string, object> { {"id",d.id},{"name",d.name},{"kind",d.kind},{"pub",d.pub},{"addr",d.addr},{"port",d.port},{"added",d.added} }; if (d.gone > 0) o["gone"] = d.gone; return o; }).ToList(); }
    void Tell(string but) { var l = List(); KeyValuePair<string, Wire>[] w; lock (this) w = wires.ToArray(); foreach (var x in w) if (x.Key != but) { var y = x.Value; ThreadPool.QueueUserWorkItem(z => { try { y.Send(new Dictionary<string, object> { {"do","list"},{"devices",l} }); } catch (Exception) { } }); } }
    static object Get(object d, string k) { object v; var x = d as Dictionary<string, object>; return x != null && x.TryGetValue(k, out v) ? v : null; }
    static string Str(object d, string k) { return Get(d, k) as string; } static double Num(object d, string k) { var v = Get(d, k); try { return v == null ? 0 : Convert.ToDouble(v); } catch (Exception) { return 0; } } static bool Yes(object d, string k) { return Get(d, k) is bool && (bool)Get(d, k); }
    static byte[] Raw(object d, string k) { try { return Convert.FromBase64String(Str(d, k) ?? ""); } catch (FormatException) { return new byte[0]; } }
    static string Short(string s, int n) { return s.Length > n ? s.Substring(0, n) : s; }
    /// The newest word on each device wins, and a removal always counts until it's added again.
    void Merge(IEnumerable l, string from) {
        bool changed = false, out0 = false; var moved = new List<string>(); lock (this) {
            foreach (var o in l.Cast<object>().Take(64)) {
                string id = Str(o, "id"), pub = Str(o, "pub"), n = Str(o, "name"), k = Str(o, "kind"), a = Str(o, "addr"); double t = Num(o, "added"), g = Num(o, "gone"); int p = (int)Num(o, "port"); if (id == null || pub == null || n == null || k == null || a == null || t > Now + 86400 || Name(Raw(o, "pub")) != id) continue;
                var x = Devices.FirstOrDefault(d => d.id == id); if (x == null) { Devices.Add(new Member { id = id, name = Short(n, 30), kind = k, pub = pub, addr = a, port = p, added = t, gone = g }); changed = true; continue; }
                string was = Wire.Js.Serialize(x); if (t > x.added && id != from && id != Me) moved.Add(id); if (t > x.added || t == x.added && id == from) { x.name = Short(n, 30); x.kind = k; x.added = t; if (id != Me) { x.addr = a; x.port = p; } } x.gone = Math.Max(g, x.gone); if (Wire.Js.Serialize(x) != was) changed = true;
            }
            var m = Mine; out0 = m != null && !m.Here;
        }
        if (out0) { Stop(); lock (this) { Me = ""; Devices = new List<Member>(); } try { File.Delete(FileName); } catch (IOException) { } Say("This PC was removed from your Sarathi account."); Changed(); return; }
        if (!changed) return; Save(); Tell(from); List<Member> gone; lock (this) gone = Devices.Where(d => !d.Here).ToList(); foreach (var d in gone) Cut(d.id); foreach (var i in moved) Cut(i); nudges++;   // it moved to another network, so the old connection is dead
        foreach (var d in Others) Call(d.id); Changed();
    }

    // --- adding a device
    const string Letters = "ABCDEFGHJKMNPQRSTUVWXYZ234567890";
    public static string Pack(string ip, byte[] secret) {
        var b = ip.Split('.').Select(byte.Parse).Concat(secret).ToArray(); var bits = b.SelectMany(x => Enumerable.Range(0, 8).Select(n => x >> (7 - n) & 1)).ToList(); byte c = Wire.Hash(b)[0]; bits.AddRange(Enumerable.Range(0, 3).Select(n => c >> (7 - n) & 1)); string s = "";
        for (int n = 0; n < 75; n += 5) { if (n == 25 || n == 50) s += "-"; s += Letters[bits.Skip(n).Take(5).Aggregate(0, (x, y) => x << 1 | y)]; } return s;
    }
    public static bool Unpack(string t, out string ip, out byte[] secret) {
        ip = null; secret = null; var v = t.ToUpper().Select(c => Letters.IndexOf(c)).Where(n => n >= 0).ToArray(); if (v.Length != 15) return false; var bits = v.SelectMany(x => Enumerable.Range(0, 5).Select(n => x >> (4 - n) & 1)).ToArray();
        var b = Enumerable.Range(0, 9).Select(n => (byte)bits.Skip(n * 8).Take(8).Aggregate(0, (x, y) => x << 1 | y)).ToArray(); byte c0 = Wire.Hash(b)[0]; if (Enumerable.Range(0, 3).Any(n => bits[72 + n] != (c0 >> (7 - n) & 1))) return false; ip = string.Join(".", b.Take(4)); secret = b.Skip(4).ToArray(); return true;
    }
    static byte[] Stretch(byte[] secret) {   // PBKDF2 with SHA-256, one block
        byte[] u = Wire.Mac(secret, U("sarathi join"), new byte[] { 0, 0, 0, 1 }), o = (byte[])u.Clone(); using (var h = new HMACSHA256(secret)) for (int n = 1; n < 60000; n++) { u = h.ComputeHash(u); for (int k = 0; k < 32; k++) o[k] ^= u[k]; } return o;
    }
    public void Invite() {
        string ip = Address ?? Ip(); if (ip == null) { State = "I can't find this PC's network address. Is Wi-Fi or Tailscale on?"; Changed(); return; } State = ""; if (!listens) { listens = true; lock (this) { var m = Mine; m.addr = ip; m.port = At; m.added = Now; } Save(); Tell(""); }
        var s = new byte[5]; using (var r = new RNGCryptoServiceProvider()) r.GetBytes(s); Code = Pack(ip, s); until = DateTime.Now.AddMinutes(10); tries = 0; Listen(); Changed();
    }
    public void Cancel() { Code = ""; Changed(); }
    /// Joins the account whose code this is. Null when it worked.
    public string Join(string text, string called) {
        string ip; byte[] s; if (!Unpack(text, out ip, out s)) return "That code isn't right. Check each letter."; var k = Key.New(); Wire w = null;
        try {
            w = new Wire(Dial(ip, JoinPort)); w.Patience(15); var q = Stretch(s); w.WritePlain(new Dictionary<string, object> { {"v",1},{"join",Convert.ToBase64String(k.Pub)},{"name",called},{"kind","windows"},{"proof",Convert.ToBase64String(Wire.Mac(q, k.Pub, U(called + "|windows")))} });
            var a = w.ReadPlain(); if (Str(a, "no") != null) return Str(a, "no"); var b = Raw(a, "pub"); if (b.Length != 64 || !Wire.Same(Raw(a, "proof"), Wire.Mac(q, b, k.Pub))) return "That device didn't prove it knows the code.";
            lock (this) { key = k; Me = Name(k.Pub); Account = Str(a, "account") ?? "Sarathi"; listens = false; Devices = new List<Member> { Myself(called), new Member { id = Name(b), name = Str(a, "name") ?? "Device", kind = Str(a, "kind") ?? "", pub = Convert.ToBase64String(b), addr = ip, port = JoinPort, added = Num(a, "added") } }; } Save(); Start(); return null;
        } catch (LinkError e) { return e.Message; } catch (Exception) { return "I couldn't reach that device. Is it on, with Tailscale connected?"; } finally { if (w != null) w.Close(); }
    }
    void Welcome(Wire w, Dictionary<string, object> o) {
        Dictionary<string, object> a; string ip; byte[] s = null; string joined = null; lock (this) {
            if (Code == "" || DateTime.Now > until || tries > 4 || !Unpack(Code, out ip, out s)) { Code = ""; a = new Dictionary<string, object> { {"no","There's no code waiting. Press Add a device to get a new one."} }; }
            else {
                byte[] pub = Raw(o, "join"), q = Stretch(s); string n = Str(o, "name") ?? "", k = Str(o, "kind") ?? "";
                if (pub.Length != 64 || !Wire.Same(Raw(o, "proof"), Wire.Mac(q, pub, U(n + "|" + k)))) { if (++tries > 4) Code = ""; a = new Dictionary<string, object> { {"no","That code is wrong or has run out."} }; }
                else { Code = ""; string id = Name(pub); Devices.RemoveAll(d => d.id == id); Devices.Add(new Member { id = id, name = Short(n, 30), kind = k, pub = Convert.ToBase64String(pub), added = Now }); joined = n; a = new Dictionary<string, object> { {"pub",Convert.ToBase64String(key.Pub)},{"proof",Convert.ToBase64String(Wire.Mac(q, key.Pub, pub))},{"account",Account},{"name",MyName},{"kind","windows"},{"added",Mine.added} }; }
            } }
        if (joined != null) { Save(); Tell(""); Say(joined + " joined your Sarathi account."); } Changed(); w.WritePlain(a); Thread.Sleep(200); w.Close();
    }

    // --- connecting
    /// This PC's Tailscale address, or its home network one.
    static string Ip() {
        var l = NetworkInterface.GetAllNetworkInterfaces().Where(n => n.OperationalStatus == OperationalStatus.Up).SelectMany(n => n.GetIPProperties().UnicastAddresses.Select(a => new { a.Address, g = n.GetIPProperties().GatewayAddresses.Count })).Where(a => a.Address.AddressFamily == AddressFamily.InterNetwork).ToList();
        var t = l.FirstOrDefault(a => { var b = a.Address.GetAddressBytes(); return b[0] == 100 && b[1] >= 64 && b[1] < 128; }) ?? l.FirstOrDefault(a => { var b = a.Address.GetAddressBytes(); return a.g > 0 && (b[0] == 10 || b[0] == 192 && b[1] == 168 || b[0] == 172 && b[1] >= 16 && b[1] < 32); }); return t == null ? null : t.Address.ToString();
    }
    static TcpClient Dial(string ip, int port) { var t = new TcpClient(); try { var r = t.BeginConnect(IPAddress.Parse(ip), port, null, null); if (!r.AsyncWaitHandle.WaitOne(8000)) throw new LinkError("I couldn't reach that device. Is it on, with Tailscale connected?"); t.EndConnect(r); return t; } catch (Exception) { t.Close(); throw; } }
    public void Start() {
        if (!Exists || running) return; running = true; if (listens) Listen(); foreach (var d in Others) Call(d.id); Changed();
        new Thread(() => { while (running) { Thread.Sleep(25000); Wire[] w; lock (this) w = wires.Values.ToArray(); foreach (var x in w) try { x.Send(new Dictionary<string, object> { {"do","ping"} }); } catch (Exception) { } if (listens && running) { string ip = Address ?? Ip(); var m = Mine; if (ip != null && m != null && m.addr != ip) { lock (this) { m.addr = ip; m.added = Now; } Save(); Tell(""); Listen(); } else if (ear == null) Listen(); } } }) { IsBackground = true }.Start();
    }
    public void Stop() { running = false; Code = ""; if (ear != null) { ear.Stop(); ear = null; } Wire[] w; lock (this) { w = wires.Values.ToArray(); wires.Clear(); } foreach (var x in w) x.Close(); }
    void Listen() {
        if (ear != null) { ear.Stop(); ear = null; } string ip = Address ?? Ip(); if (ip == null) return; var e = new TcpListener(IPAddress.Parse(ip), At); try { e.Start(16); } catch (SocketException) { State = "Something else is using Sarathi's connection."; return; } ear = e;
        new Thread(() => { while (true) { TcpClient t; try { t = e.AcceptTcpClient(); } catch (Exception) { if (ear == e) ear = null; return; } if (Interlocked.Increment(ref inside) > 24) { Interlocked.Decrement(ref inside); t.Close(); continue; } new Thread(() => { try { Answer(new Wire(t)); } catch (Exception) { t.Close(); } finally { Interlocked.Decrement(ref inside); } }) { IsBackground = true }.Start(); } }) { IsBackground = true }.Start();
    }
    Member Known(string id) { lock (this) return Devices.FirstOrDefault(d => d.id == id && d.Here && id != Me); }
    void Answer(Wire w) {
        w.Patience(15); try {
            var o = w.ReadPlain(); if (o.ContainsKey("join")) { Welcome(w, o); return; } string from = Str(o, "from") ?? ""; var d = Known(from); var e = Raw(o, "eph"); if (d == null || Str(o, "to") != Me) return;
            using (var mine = Key.New()) { var fresh = mine.Shared(e); w.WritePlain(new Dictionary<string, object> { {"eph",Convert.ToBase64String(mine.Pub)} }); w.Agree(key.Shared(Convert.FromBase64String(d.pub)), fresh, e, mine.Pub, from, Me, false); } Use(w);
        } finally { w.Close(); }
    }
    /// Keeps trying to reach a device that listens, a little less often each time.
    volatile int nudges;
    void Call(string id) {
        var d0 = Known(id); if (!running || d0 == null || d0.port <= 0 || d0.addr == "") return; lock (calling) if (!calling.Add(id)) return;
        new Thread(() => { double wait = 2; try {
            while (running) {
                var d = Known(id); if (d == null || d.port <= 0) break;
                if (!Online(id)) { Wire w = null; try {
                    w = new Wire(Dial(d.addr, d.port)); w.Patience(15); using (var mine = Key.New()) { w.WritePlain(new Dictionary<string, object> { {"v",1},{"from",Me},{"to",id},{"eph",Convert.ToBase64String(mine.Pub)} }); var e = Raw(w.ReadPlain(), "eph"); w.Agree(key.Shared(Convert.FromBase64String(d.pub)), mine.Shared(e), mine.Pub, e, Me, id, true); } wait = 2; Use(w);
                } catch (Exception) { } finally { if (w != null) w.Close(); } }
                int was = nudges; for (int n = 0; n < wait && running && nudges == was; n++) Thread.Sleep(1000); wait = nudges == was ? Math.Min(60, wait * 1.6) : 2;
            } } finally { lock (calling) calling.Remove(id); } }) { IsBackground = true }.Start();
    }
    void Use(Wire w) {
        w.Send(new Dictionary<string, object> { {"do","list"},{"devices",List()} }); bool first = true;
        try {
            while (running) {
                var o = w.Receive(); if (first) { first = false; w.Patience(90); lock (this) { if (Known(w.Peer) == null) return; wires[w.Peer] = w; } Changed(); }
                if (o.ContainsKey("re")) { w.Answered(o); continue; } string s = Str(o, "do"); if (s == "list") { var l = Get(o, "devices") as IEnumerable; if (l != null) Merge(l, w.Peer); } else if (s == "ping") w.Send(new Dictionary<string, object> { {"do","pong"} }); else if (s != null && s != "pong") {
                    var q = o; Action go = () => { Dictionary<string, object> r; try { r = Serve(s, q, w.Peer); } catch (Exception e) { r = T("That didn't work: " + e.Message); } r["re"] = Get(q, "id") ?? 0; try { w.Send(r); } catch (Exception) { } }; if (s == "file") go(); else new Thread(() => go()) { IsBackground = true }.Start(); }
            }
        } finally { bool was = false; lock (this) { Wire x; if (wires.TryGetValue(w.Peer, out x) && x == w) { wires.Remove(w.Peer); was = true; } } if (was) Changed(); }
    }

    // --- what another device can ask for
    class Coming { public FileStream F; public string Name; public long At; } readonly Dictionary<string, Coming> coming = new Dictionary<string, Coming>();
    static Dictionary<string, object> T(string s) { return new Dictionary<string, object> { {"text",s} }; } static Dictionary<string, object> No(string s) { return new Dictionary<string, object> { {"no",s} }; }
    Dictionary<string, object> Serve(string s, Dictionary<string, object> o, string from) {
        var d = Known(from); if (d == null) return T("This device isn't in the account.");
        switch (s) {
            case "say": { var r = Handle(Short(Str(o, "text") ?? "", 1000), Yes(o, "sure")); return new Dictionary<string, object> { {r.Value ? "ask" : "text", r.Key} }; }
            case "shot": { if (Locked) return T(MyName + " is locked, so I can't see its screen."); string f = Picture(); if (f == null) return T("I couldn't take that picture."); try { string r = Give(f, d, true); return T(r.StartsWith("Sent") ? "Here's " + MyName + "'s screen." : r); } finally { File.Delete(f); } }
            case "send": { string to = Str(o, "to"); var t = Known(to); return T(t == null || Str(o, "what") == null ? "I don't know that device." : Send(Str(o, "what"), t)); }
            case "ring": new Thread(() => { for (int n = 0; n < 6; n++) { System.Media.SystemSounds.Exclamation.Play(); Thread.Sleep(1200); } }) { IsBackground = true }.Start(); return T(MyName + " is making a sound.");
            case "think": {   // another of your devices borrows this one's online brain
                if (!Cloud.Ready) return new Dictionary<string, object> { {"no", MyName + "'s online brain is off, or resting."} }; string t = null; try { t = Cloud.Ask(Short(Str(o, "rules") ?? "", 6000), new List<string[]> { new[] { "user", Short(Str(o, "text") ?? "", 14000) } }, 900, null, false, null); } catch (Exception) { }
                return t != null ? T(t) : new Dictionary<string, object> { {"no", string.IsNullOrEmpty(Cloud.Trouble) ? "The online brain didn't answer." : Cloud.Trouble} }; }
            case "clip": SetClip(Short(Str(o, "text") ?? "", 100000)); Say("Copied from " + d.name + ". Paste it anywhere."); return T("It's on " + MyName + "'s clipboard.");
            case "file": {
                string n = Str(o, "name"), k = from + Str(o, "tag"); var b = Raw(o, "data"); long at = (long)Num(o, "at"); if (n == null || b.Length == 0) return No("That file didn't arrive properly."); Coming c;
                lock (coming) { if (at == 0) { if (coming.Count > 7) return No("Too many files at once."); string f = Place(n); coming[k] = new Coming { F = File.Create(f + ".part"), Name = f }; } if (!coming.TryGetValue(k, out c) || c.At != at) return No("Part of the file went missing."); }
                try { c.F.Write(b, 0, b.Length); c.At += b.Length; if (Yes(o, "last")) { c.F.Close(); lock (coming) coming.Remove(k); File.Move(c.Name + ".part", c.Name); try { File.WriteAllText(c.Name + ":Zone.Identifier", "[ZoneTransfer]\r\nZoneId=3\r\n"); } catch (Exception) { } Arrived(c.Name, d, Yes(o, "show")); } } catch (IOException) { c.F.Close(); lock (coming) coming.Remove(k); return No("I couldn't save the file. Is the disk full?"); }
                return new Dictionary<string, object> { {"ok",true} };
            }
        }
        return T(MyName + " needs a newer Sarathi for that.");
    }
    public static string TestFolder;
    /// Downloads, in a folder called Sarathi. Never writes over a file, and never opens one.
    public static string Place(string name) {
        string dir = Path.Combine(TestFolder ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), "Downloads"), "Sarathi"); Directory.CreateDirectory(dir); string n = name.Substring(name.LastIndexOfAny(new[] { '/', '\\' }) + 1); n = string.Concat(n.Where(c => c > 31 && "<>:\"|?*".IndexOf(c) < 0)).Trim(' ', '.'); if (n.Length > 120) n = n.Substring(n.Length - 120); if (n == "" || Regex.IsMatch(n, @"^(?:con|prn|aux|nul|com\d|lpt\d)(?:\.|$)", RegexOptions.IgnoreCase)) n = "file " + n;
        string f = Path.Combine(dir, n); for (int k = 2; File.Exists(f) || File.Exists(f + ".part"); k++) f = Path.Combine(dir, Path.GetFileNameWithoutExtension(n) + " " + k + Path.GetExtension(n)); return f;
    }
    /// The lock screen is its own program, running only while it's up.
    public static bool Locked { get { return Process.GetProcessesByName("LogonUI").Length > 0; } }

    // --- asking another device
    string Away(Member d) { return "I can't reach " + d.name + ". Is it on and awake, with Sarathi open" + (d.addr.StartsWith("100.") ? " and Tailscale connected" : "") + "?"; }
    Wire To(Member d) { Wire w; lock (this) return wires.TryGetValue(d.id, out w) ? w : null; }
    public KeyValuePair<string, bool> Tell(Member d, string text, bool sure) { var w = To(d); if (w == null) return new KeyValuePair<string, bool>(Away(d), false); var r = w.Ask(new Dictionary<string, object> { {"do","say"},{"text",text},{"sure",sure} }, 75); return r == null ? new KeyValuePair<string, bool>(d.name + " didn't answer.", false) : Str(r, "ask") != null ? new KeyValuePair<string, bool>(Str(r, "ask"), true) : new KeyValuePair<string, bool>(Str(r, "text") ?? "Done.", false); }
    public string Ask(Member d, int seconds, params object[] kv) { var w = To(d); if (w == null) return Away(d); var o = new Dictionary<string, object>(); for (int n = 0; n < kv.Length; n += 2) o[(string)kv[n]] = kv[n + 1]; var r = w.Ask(o, seconds); return r == null ? d.name + " didn't answer." : Str(r, "text") ?? "Done."; }
    public string Give(string f, Member d, bool show) {
        var w = To(d); if (w == null) return Away(d); string n = Path.GetFileName(f), tag = Guid.NewGuid().ToString(); try { using (var s = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)) {
            long at = 0, size = s.Length; if (size == 0) return n + " is empty."; var b = new byte[512 * 1024];
            while (at < size) { int k = 0, x; while (k < b.Length && (x = s.Read(b, k, b.Length - k)) > 0) k += x; if (k == 0) return "I couldn't read all of " + n + "."; var r = w.Ask(new Dictionary<string, object> { {"do","file"},{"name",n},{"tag",tag},{"at",at},{"data",Convert.ToBase64String(b, 0, k)},{"last",at + k >= size},{"show",show} }, 60); if (r == null) return d.name + " disconnected before all of it arrived."; if (!Yes(r, "ok")) return Str(r, "no") ?? d.name + " couldn't save it."; at += k; } }
        } catch (IOException) { return "I can't open " + n + "."; } catch (UnauthorizedAccessException) { return "I can't open " + n + "."; } return "Sent " + n + " to " + d.name + ".";
    }
    public string Send(string what, Member d) {
        if (Regex.IsMatch(what, "^(?:this|that|it|(?:the |my )?clipboard|what i(?:'ve)? (?:just )?copied|this text|this link)$", RegexOptions.IgnoreCase)) { string t = GetClip(); return t == null ? "That was copied from a password app, so I won't send it." : t == "" ? "Copy it first, then ask me to send it." : File.Exists(t) ? Give(t, d, false) : Ask(d, 30, "do", "clip", "text", t); }
        var f = Pc.FindFiles(what).Where(x => File.Exists(x)).ToList(); return f.Count == 0 ? "I couldn't find a file called \"" + what + "\" on " + MyName + "." : Give(f[0], d, false);
    }

    /// Carries out what Where worked out. Sure is set when it needs a yes first.
    public string Far(Where.Job j, out Func<string> sure) {
        sure = null; Func<string, Member> by = id => Here.FirstOrDefault(x => x.id == id); var a = j.A == null ? null : by(j.A); var b = j.B == null ? null : by(j.B);
        switch (j.Kind) {
            case "here": return Handle(j.Text, true).Key;
            case "list": return string.Join("\n", Here.Select(d => d.name + ": " + (d.id == Me ? "this one" : Online(d.id) ? "connected" : "not reachable")));
            case "shot": return a == null ? "I don't know that device." : Ask(a, 75, "do", "shot");
            case "ring": return a == null ? "I don't know that device." : a.id == Me ? (string)Serve("ring", new Dictionary<string, object>(), Others.First().id)["text"] : Ask(a, 20, "do", "ring");
            case "send": return b == null ? "I don't know that device." : a != null ? Ask(a, 600, "do", "send", "what", j.Text, "to", b.id) : Send(j.Text, b);
            case "say": { if (a == null) return "I don't know that device."; var r = Tell(a, j.Text, false); if (r.Value) { sure = () => Tell(a, j.Text, true).Key; return r.Key + " Say yes to go ahead."; } return r.Key; }
            default: { var o = new List<string>(); foreach (var d in Others) { var r = Tell(d, j.Text == "lock" && d.kind == "mac" ? "lock my screen" : j.Text, false); o.Add(d.name + ": " + (r.Value ? "that needs a yes. Ask it on its own." : r.Key)); } o.Add(MyName + ": " + Handle(j.Text == "lock" ? "lock my screen" : j.Text, false).Key); return string.Join("\n", o); }
        }
    }
}

/// Works out which device you mean. Only used once you have an account. The same rules as Where in app/Link.swift.
public static class Where {
    public class Job { public string Kind, A, B, Text = ""; public string Key { get { return Kind + "|" + A + "|" + B + "|" + Text; } } }
    static IEnumerable<string> Names(Member d) {
        string l = d.name.ToLower(); yield return Regex.Escape(l); foreach (Match m in Regex.Matches(l, @"[\p{L}\p{N}]+")) if (m.Length > 2 && !Regex.IsMatch(m.Value, "^(?:the|my|galaxy|samsung|air|pro|latitude)$")) yield return Regex.Escape(m.Value);
        foreach (var s in d.kind == "mac" ? new[] { "mac ?book(?: air| pro)?", "mac", "imac" } : d.kind == "windows" ? new[] { "windows(?: pc| laptop| computer)?", "pc", "laptop" } : new[] { "phone", "mobile(?: phone)?", "android(?: phone)?", "cell ?phone" }) yield return s;
    }
    public static string Last = ""; static DateTime at;
    /// The same as Parse, but it also knows what "do that on my Mac" and "on the Dell too" mean: the last thing you asked for.
    public static Job Said(string raw, List<Member> devices, string me) {
        Func<Job, string> text = k => k != null && (k.Kind == "say" || k.Kind == "here" || k.Kind == "all") ? k.Text : null;
        var j = Parse(raw, devices, me); if (j == null) { var k = Parse(Rules.Tidy(raw) + " instead", devices, me); if (text(k) == "instead") j = k; }
        if (text(j) == null || !Regex.IsMatch(text(j), @"^(?:(?:do|open|play|search|show|run) )?(?:that|it|this|(?:the )?same(?: thing)?|too|also|as well|instead)(?: too| also| again| as well| instead)?$", RegexOptions.IgnoreCase)) { Last = raw; at = DateTime.UtcNow; return j; } if (Last == "" || (DateTime.UtcNow - at).TotalMinutes > 10) return Parse(raw, devices, me);
        at = DateTime.UtcNow; j.Text = text(Parse(Last, devices, me)) ?? Rules.Tidy(Last); return j;
    }
    public static Job Parse(string raw, List<Member> devices, string me) {
        string t = Regex.Replace(Rules.Tidy(raw), @"\bmy(?=(?:mac(?:book)?|pc|laptop|phone|dell|mobile)\b)", "my ", RegexOptions.IgnoreCase); if (devices.Count < 2) return null; var words = new List<KeyValuePair<string, string>>(); foreach (var d in devices) foreach (var n in Names(d)) if (!words.Any(w => w.Key == n)) words.Add(new KeyValuePair<string, string>(n, d.id)); words = words.OrderByDescending(w => w.Key.Length).ToList();
        string any = "(?:the |my |your |this )?(" + string.Join("|", words.Select(w => w.Key)) + ")(?:'s)?", every = "(?:all|every|each)(?: of)?(?: my| the)? ?(?:devices?|computers?|screens?|things)?|everything|everywhere";
        Func<string, string> id = s => words.Where(w => Regex.IsMatch(s, "^(?:" + w.Key + ")$", RegexOptions.IgnoreCase)).Select(w => w.Value).FirstOrDefault(); Match x; Func<string, bool> m = p => (x = Regex.Match(t, "^(?:" + p + ")$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant)).Success; x = null; Func<int, string> g = n => x.Groups[n].Value;
        Func<string, string, Job> to = (i, s) => i == me ? new Job { Kind = "here", Text = s } : new Job { Kind = "say", A = i, Text = s };
        if (m("(?:show |list |what are |which )?(?:me )?(?:all )?(?:my |the )?(?:linked |connected |sarathi )?devices(?: (?:are )?(?:connected|online|linked|on|in my account|do i have))?")) return new Job { Kind = "list" };
        if (m("(?:send|copy|transfer|share|give|beam|put)(?: me)? (.+?) from " + any + " (?:to|on(?:to)?|over to) " + any)) { string a = id(g(2)), b = id(g(3)); return a == b ? null : new Job { Kind = "send", Text = Clean(g(1)), A = a == me ? null : a, B = b }; }
        if (m("(?:send|copy|transfer|share|beam)(?: me)? (.+?) (?:to|onto|over to) " + any) && !Regex.IsMatch(g(1), "^(?:a |an )?(?:text|message|msg|email|sms|whatsapp)", RegexOptions.IgnoreCase)) { string b = id(g(2)); return b == me ? null : new Job { Kind = "send", Text = Clean(g(1)), B = b }; }
        if (m("(?:send|get|fetch|bring|copy|give)(?: me)? (.+?) (?:from|off) " + any + "(?: (?:to )?(?:here|me|this (?:mac|pc|phone|computer)))?") && id(g(2)) != me) return new Job { Kind = "send", Text = Clean(g(1)), A = id(g(2)), B = me };
        if (m("(?:take |get |grab |show |send )?(?:me )?(?:an? |the )?(?:screen ?shot|picture|photo)(?: of)?(?: the)?(?: screen)? (?:of|on|from) " + any + "(?:(?: screen)?(?: and (?:show|send|give)(?: it)?(?: to)?(?: me)?(?: it)?(?: here)?)?)") || m("(?:show|see|what's on)(?: me)?(?: what's on)? " + any + " screen")) return id(g(1)) == me ? null : new Job { Kind = "shot", A = id(g(1)) };
        if (m("(?:find|ring|locate|where(?:'s| is)|make) " + any + "(?: (?:ring|beep|make a (?:sound|noise)|phone|laptop))*")) return new Job { Kind = "ring", A = id(g(1)) };
        if (m("lock (?:" + every + ")")) return new Job { Kind = "all", Text = "lock" };
        if (m("(lock|mute|unmute|restart|shut ?down|sleep) " + any)) return to(id(g(2)), g(1).ToLower() == "lock" ? "lock my screen" : g(1));
        if (m("(?:what's|whats|what is|how's|how is|check|show me)(?: the| my)?(?: battery)(?: level| percentage| charge)? (?:on|of|in|for|left on) " + any) || m("(?:what's|whats|what is|how's|check) " + any + " battery(?: level| percentage)?") || m("how much battery (?:does|is left on|is on) " + any + "(?: have(?: left)?)?")) return to(id(g(1)), "battery");
        if (m("(?:on|in) (?:" + every + "),? (.+)") || m("(.+) on (?:" + every + ")")) return new Job { Kind = "all", Text = g(1) };
        if (m("((?:open |launch |start )?(?:ms |microsoft )?paint)(?: app)?,? (?:in|on) " + any + ",?((?: and| then)+ .+)")) return to(id(g(2)), g(1) + g(3));   // "open Paint in Windows and draw a house"
        string doing = @"(?:draw|sketch|doodle|do|open|launch|start|close|quit|play|pause|resume|search|google|look up|type|write|turn|set|go to|make|create|run|read|skip|switch|increase|decrease|scroll|show|find)\b", inside = "(?:on|from|using|in (?=(?:the|my|your|this) ))";   // "open Chrome in my MacBook and search for cats"
        if (m("(" + doing + " .+?),? " + inside + " ?" + any + ",? ((?:and|then) .+)") && !Regex.IsMatch(g(3), "^.+ " + inside + " ?" + any + "$", RegexOptions.IgnoreCase)) return to(id(g(2)), g(1) + " " + g(3));
        if (m("(" + doing + " .+?),? " + inside + " ?" + any)) return to(id(g(2)), g(1));
        if (m("(?:on|in) " + any + "[,:]? (.+)")) return to(id(g(1)), g(2)); if (m("(?:tell|ask|get|make|have) " + any + " to (.+)")) return to(id(g(1)), g(2));
        if (m("(.+?),? (?:on|from) " + any) && g(1).Split(' ').Length < 40) return to(id(g(2)), g(1));
        // Only the Windows app can draw, in Paint.
        var win = devices.FirstOrDefault(d => d.kind == "windows"); if (win != null && m(@"(?:open |launch |start )(?:ms |microsoft )?paint\b.*|(?:draw|sketch|doodle) (?!(?:up|out|on|from|attention|it|that|this|conclusions?|a conclusion|the (?:curtains|line))\b).+")) return to(win.id, t);
        return null;
    }
    static string Clean(string s) { s = s.Trim(); return Regex.IsMatch(s, "^(?:the |my )?clipboard$", RegexOptions.IgnoreCase) ? s : Regex.Replace(s, "^(?:the |my |a )?(?:files? (?:called |named )?)?", "", RegexOptions.IgnoreCase); }
}
}
