using System;
using System.Collections.Generic;
using System.Collections.Concurrent;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Net;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace Sarathi {
/// The natural voice and the offline speech reader are a free download, so the app itself stays small. They run on this PC, with no internet.
public static class Pack {
    class Part { public string Url, Sha, Into, Inside; public int Mb; }
    const string From = "https://github.com/k2-fsa/sherpa-onnx/releases/download/";
    static readonly Part[] Parts = {
        new Part { Url = From + "v2.0.4/sherpa-onnx-v2.0.4-win-x64-shared-MD-Release-lib.tar.bz2", Sha = "02b6a651f12fbddab0264a5cacc91a99507e591e0407de3c3a136495797bb838", Into = "engine", Inside = @"sherpa-onnx-v2.0.4-win-x64-shared-MD-Release-lib\lib", Mb = 8 },
        new Part { Url = From + "tts-models/sherpa-onnx-supertonic-tts-int8-2026-03-06.tar.bz2", Sha = "8c74359f63edd5045d47747f65331f0f6dbcbc91d7e898dd756d631295fe3259", Into = "speaker", Inside = "sherpa-onnx-supertonic-tts-int8-2026-03-06", Mb = 84 },
        new Part { Url = From + "asr-models/sherpa-onnx-moonshine-base-en-quantized-2026-02-27.tar.bz2", Sha = "43232c1d13013d37317163baec3135bd771a186a4356f28c889bab453bb0e891", Into = "listener", Inside = "sherpa-onnx-moonshine-base-en-quantized-2026-02-27", Mb = 111 },
        new Part { Url = From + "speaker-recongition-models/3dspeaker_speech_campplus_sv_en_voxceleb_16k.onnx", Sha = "98daf9bcf1c8abf3db374fec4c27a5eda7c58705bb3f180d057b085a72a88bb5", Into = "owner.onnx", Mb = 29 } };
    public static bool Whole { get { return Ready && File.Exists(At("owner.onnx")); } }
    public static string Dir = Path.Combine(Life.Folder, "voice");
    public static int Mb { get { return Parts.Sum(p => p.Mb); } }
    public static string At(string n) { return Path.Combine(Dir, n); }
    public static bool Ready { get { return File.Exists(At(@"engine\sherpa-onnx-c-api.dll")) && File.Exists(At(@"speaker\vocoder.int8.onnx")) && File.Exists(At(@"listener\encoder_model.ort")); } }
    /// Checks each file is exactly the one this version was tested with before unpacking it.
    public static void Install(Action<string> progress) {
        ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12; Directory.CreateDirectory(Dir); if (new DriveInfo(Path.GetPathRoot(Path.GetFullPath(Dir))).AvailableFreeSpace < 900000000L) throw new Exception("There isn't enough free disk space. It needs about 0.9 GB while it unpacks.");
        for (int n = 0; n < Parts.Length; n++) {
            var p = Parts[n]; if (Directory.Exists(At(p.Into)) || File.Exists(At(p.Into))) continue; string file = At(p.Into + ".part"), tmp = At("new-" + p.Into), at = "Getting the voice, part " + (n + 1) + " of " + Parts.Length;
            var q = (HttpWebRequest)WebRequest.Create(p.Url); q.UserAgent = "sarathi"; q.Timeout = 30000; q.ReadWriteTimeout = 60000;
            using (var r = q.GetResponse()) using (var i = r.GetResponseStream()) using (var o = File.Create(file)) { var b = new byte[131072]; long have = 0; int k, last = -1; while ((k = i.Read(b, 0, b.Length)) > 0) { o.Write(b, 0, k); have += k; int c = (int)(have * 100 / Math.Max(1, r.ContentLength)); if (c != last) progress(at + ", " + (last = c) + "%"); } }
            string sha; using (var h = SHA256.Create()) using (var f = File.OpenRead(file)) sha = BitConverter.ToString(h.ComputeHash(f)).Replace("-", "").ToLower();
            if (sha != p.Sha) { File.Delete(file); throw new Exception("The download wasn't the file I expected, so I didn't use it. Please try again."); }
            if (p.Inside == null) { File.Move(file, At(p.Into)); continue; }
            progress("Unpacking part " + (n + 1) + "\u2026"); if (Directory.Exists(tmp)) Directory.Delete(tmp, true); Directory.CreateDirectory(tmp);
            var t = Process.Start(new ProcessStartInfo(Path.Combine(Environment.SystemDirectory, "tar.exe"), "-xjf \"" + file + "\" -C \"" + tmp + "\"") { UseShellExecute = false, CreateNoWindow = true }); t.WaitForExit(); if (t.ExitCode != 0) throw new Exception("I couldn't unpack the voice.");
            Directory.Move(Path.Combine(tmp, p.Inside), At(p.Into)); Directory.Delete(tmp, true); File.Delete(file);
        }
    }
    /// The three small models that know my name travel inside the program.
    public static string Model(string n) {
        string f = At(n); using (var s = Assembly.GetExecutingAssembly().GetManifestResourceStream(n)) { if (s == null) return null; if (!File.Exists(f) || new FileInfo(f).Length != s.Length || n == "sarathi.onnx") { Directory.CreateDirectory(Dir); try { using (var o = File.Create(f)) s.CopyTo(o); } catch (IOException) { if (!File.Exists(f)) throw; } } } return f;
    }
}

/// Talks to the voice engine (sherpa-onnx) and to ONNX Runtime. The numbers are places in their C structs and function table.
static class Native {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr LoadLibraryEx(string f, IntPtr z, uint how);
    [DllImport("kernel32.dll", CharSet = CharSet.Ansi)] static extern IntPtr GetProcAddress(IntPtr l, string n);
    static IntPtr so, ort, api, env, mem; static readonly object gate = new object();
    static T Fn<T>(string n) { return (T)(object)Marshal.GetDelegateForFunctionPointer(GetProcAddress(so, n), typeof(T)); }
    static T Ort<T>(int i) { return (T)(object)Marshal.GetDelegateForFunctionPointer(Marshal.ReadIntPtr(api, i * 8), typeof(T)); }
    const CallingConvention C = CallingConvention.Cdecl;
    [UnmanagedFunctionPointer(C)] delegate IntPtr Create(byte[] config);
    [UnmanagedFunctionPointer(C)] delegate IntPtr Make(IntPtr tts, byte[] text, byte[] how, IntPtr a, IntPtr b);
    [UnmanagedFunctionPointer(C)] delegate IntPtr Get1(IntPtr a);
    [UnmanagedFunctionPointer(C)] delegate void Free1(IntPtr a);
    [UnmanagedFunctionPointer(C)] delegate void Two(IntPtr a, IntPtr b);
    [UnmanagedFunctionPointer(C)] delegate void Accept(IntPtr s, int rate, float[] x, int n);
    [UnmanagedFunctionPointer(C)] delegate IntPtr Base(); [UnmanagedFunctionPointer(C)] delegate IntPtr GetApi(uint v);
    [UnmanagedFunctionPointer(C)] delegate IntPtr NewEnv(int level, byte[] id, out IntPtr o); [UnmanagedFunctionPointer(C)] delegate IntPtr NewMem(int a, int b, out IntPtr o); [UnmanagedFunctionPointer(C)] delegate IntPtr NewOpt(out IntPtr o); [UnmanagedFunctionPointer(C)] delegate IntPtr Num(IntPtr o, int n);
    [UnmanagedFunctionPointer(C)] delegate IntPtr NewSession(IntPtr env, [MarshalAs(UnmanagedType.LPWStr)] string f, IntPtr o, out IntPtr s);
    [UnmanagedFunctionPointer(C)] delegate IntPtr NewTensor(IntPtr mem, IntPtr data, UIntPtr size, long[] shape, UIntPtr dims, int type, out IntPtr v);
    [UnmanagedFunctionPointer(C)] delegate IntPtr RunIt(IntPtr s, IntPtr o, IntPtr[] ins, IntPtr[] vals, UIntPtr n, IntPtr[] outs, UIntPtr m, [In, Out] IntPtr[] res);
    [UnmanagedFunctionPointer(C)] delegate IntPtr Data(IntPtr v, out IntPtr p);
    static Make make; static Free1 freeSound, freeResult, freeStream; static Get1 newStream, result; static Accept accept; static Two decode; static NewTensor newTensor; static RunIt run; static Data data; static Free1 freeValue, freeStatus;

    static byte[] Utf(string s) { return Encoding.UTF8.GetBytes(s + "\0"); }
    static IntPtr Keep(string s) { var b = Utf(s); var p = Marshal.AllocHGlobal(b.Length); Marshal.Copy(b, 0, p, b.Length); return p; }   // a few short strings, kept for good
    static void Put(byte[] c, int at, string s) { BitConverter.GetBytes(Keep(s).ToInt64()).CopyTo(c, at); }
    static void Put(byte[] c, int at, int n) { BitConverter.GetBytes(n).CopyTo(c, at); } static void Put(byte[] c, int at, float n) { BitConverter.GetBytes(n).CopyTo(c, at); }

    public static bool Open() {
        lock (gate) {
            if (api != IntPtr.Zero) return true; if (!Pack.Ready) return false;
            ort = LoadLibraryEx(Pack.At(@"engine\onnxruntime.dll"), IntPtr.Zero, 8); so = LoadLibraryEx(Pack.At(@"engine\sherpa-onnx-c-api.dll"), IntPtr.Zero, 8); if (ort == IntPtr.Zero || so == IntPtr.Zero) return false;
            make = Fn<Make>("SherpaOnnxOfflineTtsGenerateWithConfig"); freeSound = Fn<Free1>("SherpaOnnxDestroyOfflineTtsGeneratedAudio");
            newStream = Fn<Get1>("SherpaOnnxCreateOfflineStream"); freeStream = Fn<Free1>("SherpaOnnxDestroyOfflineStream"); accept = Fn<Accept>("SherpaOnnxAcceptWaveformOffline"); decode = Fn<Two>("SherpaOnnxDecodeOfflineStream"); result = Fn<Get1>("SherpaOnnxGetOfflineStreamResult"); freeResult = Fn<Free1>("SherpaOnnxDestroyOfflineRecognizerResult");
            IntPtr b = ((Base)Marshal.GetDelegateForFunctionPointer(GetProcAddress(ort, "OrtGetApiBase"), typeof(Base)))(), a = ((GetApi)Marshal.GetDelegateForFunctionPointer(Marshal.ReadIntPtr(b), typeof(GetApi)))(17); if (a == IntPtr.Zero) return false;
            api = a; freeStatus = Ort<Free1>(93); freeValue = Ort<Free1>(96); newTensor = Ort<NewTensor>(49); run = Ort<RunIt>(9); data = Ort<Data>(51);
            if (Bad(Ort<NewEnv>(3)(3, Utf("sarathi"), out env)) || Bad(Ort<NewMem>(69)(1, 0, out mem))) { api = IntPtr.Zero; return false; } return true;
        }
    }
    static bool Bad(IntPtr status) { if (status == IntPtr.Zero) return false; freeStatus(status); return true; }

    // --- speaking
    public static IntPtr Speaker() {
        if (!Open()) return IntPtr.Zero; var c = new byte[456]; Put(c, 56, Math.Max(2, Math.Min(4, Environment.ProcessorCount / 2))); Put(c, 64, "cpu"); Put(c, 432, 1); Put(c, 448, 0.2f); int i = 368;
        foreach (var f in new[] { "duration_predictor.int8.onnx", "text_encoder.int8.onnx", "vector_estimator.int8.onnx", "vocoder.int8.onnx", "tts.json", "unicode_indexer.bin", "voice.bin" }) { Put(c, i, Pack.At(@"speaker\" + f)); i += 8; }
        return Fn<Create>("SherpaOnnxCreateOfflineTts")(c);
    }
    public static void CloseSpeaker(IntPtr s) { Fn<Free1>("SherpaOnnxDestroyOfflineTts")(s); }
    static IntPtr english;
    public static float[] Say(IntPtr s, string text, int who, out int rate) {
        rate = 44100; if (english == IntPtr.Zero) english = Keep("{\"lang\":\"en\"}"); var g = new byte[104]; Put(g, 0, 0.2f); Put(g, 4, 1.05f); Put(g, 8, who); Put(g, 40, 8); BitConverter.GetBytes(english.ToInt64()).CopyTo(g, 48);
        IntPtr a = make(s, Utf(text), g, IntPtr.Zero, IntPtr.Zero); if (a == IntPtr.Zero) return null;
        try { int n = Marshal.ReadInt32(a, 8); rate = Marshal.ReadInt32(a, 12); if (n <= 0) return null; var x = new float[n]; Marshal.Copy(Marshal.ReadIntPtr(a), x, 0, n); return x; } finally { freeSound(a); }
    }
    // --- reading speech
    public static IntPtr Reader() {
        if (!Open()) return IntPtr.Zero; var c = new byte[640]; Put(c, 0, 16000); Put(c, 4, 80); Put(c, 104, Pack.At(@"listener\tokens.txt")); Put(c, 112, Math.Max(2, Math.Min(4, Environment.ProcessorCount / 2))); Put(c, 120, "cpu");
        Put(c, 184 + 8, Pack.At(@"listener\encoder_model.ort")); Put(c, 184 + 32, Pack.At(@"listener\decoder_model_merged.ort")); Put(c, 544, "greedy_search"); Put(c, 552, 4); return Fn<Create>("SherpaOnnxCreateOfflineRecognizer")(c);
    }
    public static void CloseReader(IntPtr r) { Fn<Free1>("SherpaOnnxDestroyOfflineRecognizer")(r); }
    public static string Read(IntPtr r, float[] x) {
        IntPtr s = newStream(r); try { accept(s, 16000, x, x.Length); decode(r, s); IntPtr o = result(s); if (o == IntPtr.Zero) return ""; try { IntPtr t = Marshal.ReadIntPtr(o); int n = 0; if (t == IntPtr.Zero) return ""; while (Marshal.ReadByte(t, n) != 0) n++; var b = new byte[n]; Marshal.Copy(t, b, 0, n); return Encoding.UTF8.GetString(b).Trim(); } finally { freeResult(o); } } finally { freeStream(s); }
    }
    // --- whose voice it is
    static IntPtr who; static int whoSize;
    /// Turns 16 kHz speech into a list of numbers that describes the voice, or null.
    public static float[] Print(float[] x) {
        if (who == IntPtr.Zero) { if (!Open() || !Pack.Whole) return null; var c = new byte[24]; Put(c, 0, Pack.At("owner.onnx")); Put(c, 8, 1); Put(c, 16, "cpu"); who = Fn<Create>("SherpaOnnxCreateSpeakerEmbeddingExtractor")(c); if (who == IntPtr.Zero) return null; whoSize = Fn<Size>("SherpaOnnxSpeakerEmbeddingExtractorDim")(who); }
        IntPtr s = Fn<Get1>("SherpaOnnxSpeakerEmbeddingExtractorCreateStream")(who);
        try {
            Fn<Accept>("SherpaOnnxOnlineStreamAcceptWaveform")(s, 16000, x, x.Length); Fn<Free1>("SherpaOnnxOnlineStreamInputFinished")(s); if (Fn<Ask2>("SherpaOnnxSpeakerEmbeddingExtractorIsReady")(who, s) == 0) return null;
            IntPtr v = Fn<Get2>("SherpaOnnxSpeakerEmbeddingExtractorComputeEmbedding")(who, s); if (v == IntPtr.Zero) return null; var o = new float[whoSize]; Marshal.Copy(v, o, 0, whoSize); Fn<Free1>("SherpaOnnxSpeakerEmbeddingExtractorDestroyEmbedding")(v); return o;
        } finally { Fn<Free1>("SherpaOnnxDestroyOnlineStream")(s); }
    }
    [UnmanagedFunctionPointer(C)] delegate int Size(IntPtr a); [UnmanagedFunctionPointer(C)] delegate int Ask2(IntPtr a, IntPtr b); [UnmanagedFunctionPointer(C)] delegate IntPtr Get2(IntPtr a, IntPtr b);
    // --- small models
    public class Net {
        readonly IntPtr s; readonly IntPtr[] ins, outs;
        public Net(string file, string i, string o) { IntPtr opt; if (Bad(Ort<NewOpt>(10)(out opt))) throw new Exception("no options"); Bad(Ort<Num>(24)(opt, 1)); Bad(Ort<Num>(25)(opt, 1)); if (Bad(Ort<NewSession>(7)(env, file, opt, out s))) throw new Exception("I can't open " + Path.GetFileName(file)); ins = new[] { Keep(i) }; outs = new[] { Keep(o) }; }
        public float[] Run(float[] x, int n, params long[] shape) {
            var h = GCHandle.Alloc(x, GCHandleType.Pinned); IntPtr v = IntPtr.Zero; var r = new IntPtr[1];
            try { if (Bad(newTensor(mem, h.AddrOfPinnedObject(), (UIntPtr)(ulong)(x.Length * 4), shape, (UIntPtr)(ulong)shape.Length, 1, out v)) || Bad(run(s, IntPtr.Zero, ins, new[] { v }, (UIntPtr)1, outs, (UIntPtr)1, r))) return null; IntPtr p; if (Bad(data(r[0], out p))) return null; var y = new float[n]; Marshal.Copy(p, y, 0, n); return y; }
            finally { if (r[0] != IntPtr.Zero) freeValue(r[0]); if (v != IntPtr.Zero) freeValue(v); h.Free(); }
        }
    }
}

/// Knows "Hey Sarathi" when it hears it. A small model trained only for this, so nothing is written down until you call.
public class Wake {
    readonly Native.Net mel, sound, name; List<float> wait, frames, heard; int high, since; public float Top;
    public const float Hey = 0.5f, Alone = 0.8f, Certain = 0.99f; public bool Sure;   // Sure: no need to check the words before answering
    public Wake() { if (!Native.Open()) throw new Exception("The voice isn't downloaded."); mel = new Native.Net(Pack.Model("melspectrogram.onnx"), "input", "output"); sound = new Native.Net(Pack.Model("embedding_model.onnx"), "input_1", "conv2d_19"); name = new Native.Net(Pack.Model("sarathi.onnx"), "x", "p"); Reset(); }
    public void Reset() { wait = Enumerable.Repeat(0f, 480).ToList(); frames = Enumerable.Repeat(2f, 76 * 32).ToList(); heard = new List<float>(); high = 0; since = 99; Top = 0; }
    /// Takes 16 kHz sound. True when the name was just said.
    public bool Add(float[] x) {
        wait.AddRange(x); bool called = false;
        while (wait.Count >= 1760) {
            var a = new float[1760]; for (int i = 0; i < 1760; i++) a[i] = Math.Max(-32768, Math.Min(32767, wait[i] * 32767)); wait.RemoveRange(0, 1280);
            var m = mel.Run(a, 256, 1, 1760); if (m == null) return false; frames.RemoveRange(0, 256); frames.AddRange(m.Select(v => v / 10 + 2));
            var e = sound.Run(frames.ToArray(), 96, 1, 76, 32, 1); if (e == null) return false; heard.AddRange(e); if (heard.Count > 1440) heard.RemoveRange(0, 96); since++; if (heard.Count < 1440) continue;
            var p = name.Run(heard.ToArray(), 2, 1, 15, 96); if (p == null) return false; Top = Math.Max(p[0], p[1] - (Alone - Hey)); if (Top > Hey) high++; else high = 0; if (high == 2 && since > 12) { since = 0; called = true; Sure = p[0] > Certain; }
        }
        return called;
    }
}

[StructLayout(LayoutKind.Sequential)] struct WaveFormat { public short Tag, Channels; public int Rate, Bytes; public short Align, Bits, Extra; public WaveFormat(int rate) { Tag = 1; Channels = 1; Rate = rate; Bits = 16; Align = 2; Bytes = rate * 2; Extra = 0; } }
[StructLayout(LayoutKind.Sequential)] struct WaveHeader { public IntPtr Data; public int Length, Recorded; public IntPtr User; public int Flags, Loops; public IntPtr Next, Reserved; }

/// Answers out loud. Uses the natural voice when it's there, and Windows' own voice without the download.
public static class Voice {
    [DllImport("winmm.dll")] static extern int waveOutOpen(out IntPtr h, int dev, ref WaveFormat f, IntPtr cb, IntPtr u, int flags); [DllImport("winmm.dll")] static extern int waveOutPrepareHeader(IntPtr h, IntPtr p, int n); [DllImport("winmm.dll")] static extern int waveOutUnprepareHeader(IntPtr h, IntPtr p, int n); [DllImport("winmm.dll")] static extern int waveOutWrite(IntPtr h, IntPtr p, int n); [DllImport("winmm.dll")] static extern int waveOutReset(IntPtr h); [DllImport("winmm.dll")] static extern int waveOutClose(IntPtr h);
    static System.Speech.Synthesis.SpeechSynthesizer mouth; static IntPtr speaker; static readonly object gate = new object(); static volatile int turn; static volatile int busy; static Timer rest;
    public static bool Quiet; public static int Who; public static string Saying = ""; public static Action Finished = () => { };
    public static readonly string[] Names = { "Aria", "Bella", "Clara", "Dana", "Ella", "Adam", "Ben", "Carl", "Dan", "Evan" };
    /// Turns written text into words that sound right.
    public static string Clean(string s) {
        s = Regex.Replace(s, @"https?://\S+", ""); s = Regex.Replace(s, "(\\d)\\s?\u00b0\\s?C\\b", "$1 degrees"); s = Regex.Replace(s, "(\\d)\\s?\u00b0\\s?F\\b", "$1 degrees Fahrenheit").Replace("\u00b0", " degrees"); s = Regex.Replace(s, "(\\d)\\s?\u2013\\s?(\\d)", "$1 to $2"); s = Regex.Replace(s, "\\s[\u2013\u2014]\\s", ", ");
        s = Regex.Replace(s, @"(\d) ?km/h\b", "$1 kilometres an hour"); s = Regex.Replace(s, @"(\d) ?GB\b", "$1 gigabytes"); s = Regex.Replace(s, @"(\d) ?MB\b", "$1 megabytes"); s = Regex.Replace(s, @"(\d) ?km\b", "$1 kilometres").Replace(" & ", " and ");
        return Regex.Replace(Regex.Replace(s, "[\u2022\u23F0\u266A\u201C\u201D\"*_#`\uFE0F]|[\uD83C-\uD83E][\uDC00-\uDFFF]", ""), "[ \t]{2,}", " ").Trim();
    }
    /// One sentence at a time, so talking starts almost at once. A long first sentence is cut at a comma.
    public static List<string> Pieces(string s, bool first = true) {
        var o = new List<string>();
        foreach (var l in Clean(s).Split('\n')) foreach (var y in Regex.Split(l.Trim(), @"(?<=[a-z0-9)%][.!?])\s+(?=\S)|(?<=[A-Z]{2}[.!?])\s+(?=[A-Z])")) {
            string x = y.Trim(); if (!x.Any(char.IsLetterOrDigit)) continue; string p = o.LastOrDefault();
            if (p != null && (x.Length < 12 && p.Length < 60 || Regex.IsMatch(p, @"\b(?:Dr|Mr|Mrs|Ms|St|Prof|vs|etc|No|approx)\.$"))) o[o.Count - 1] = p + " " + x; else o.Add(x);
        }
        if (first && o.Count > 0 && o[0].Length > 70) { int c = o[0].IndexOf(','); if (c > 15 && o[0].Length - c > 15) { string f = o[0]; o[0] = f.Substring(0, c + 1); o.Insert(1, f.Substring(c + 1).Trim()); } }
        return o;
    }
    public static void Say(string s) {
        Stop(); hushed = false; if (Quiet) return; if (s.Length > 900) s = s.Substring(0, 900); Saying = Clean(s);
        if (!Pack.Ready) { try { if (mouth == null) mouth = new System.Speech.Synthesis.SpeechSynthesizer(); mouth.SpeakAsync(Saying); } catch (Exception) { } return; }
        int mine = turn; var all = Pieces(s); if (all.Count == 0) return; busy = mine + 1; new Thread(() => Speak(all, mine)) { IsBackground = true }.Start();
    }
    // --- an answer that's spoken while it's still being written
    static BlockingCollection<string> line; static string told = ""; static bool hushed; static readonly object talk = new object(); public static Action<string> Trace;
    static string Letters(string s) { return new string(s.ToLower().Where(char.IsLetterOrDigit).ToArray()); }
    /// What follows `old` in `t`, going by letters and numbers only. Null when `t` doesn't start with it.
    public static string Rest(string t, string old) {
        string o = Letters(old), l = t.ToLower(); int k = 0, i = 0; for (; k < o.Length && i < l.Length; i++) if (char.IsLetterOrDigit(l[i])) { if (l[i] != o[k]) return null; k++; } return k < o.Length ? null : t.Substring(i).Trim(' ', '.', ',', '!', '?', '\n');
    }
    /// A new request: whatever I was saying ends, and I may speak again.
    public static void Next() { lock (talk) { Stop(); hushed = false; } }
    /// Speaks an answer sentence by sentence while it's still being written. Give it everything so far; `done` when that's all of it.
    public static void Follow(string s, bool done) {
        lock (talk) {
            if (hushed || Quiet && Trace == null) return; if (!Pack.Ready && Trace == null) { if (done) Say(s); return; }
            string t = Clean(s.Length > 900 ? s.Substring(0, 900) : s), more = Rest(t, told); if (more == null) { if (done) Say(s); return; }   // it was rewritten, so start again
            var p = Pieces(more, told == ""); if (!done && p.Count > 0) p.RemoveAt(p.Count - 1);   // the last sentence may not be finished
            foreach (var x in p) { Put(x); told += x + " "; Saying = told; }
            if (done) { if (line != null) line.CompleteAdding(); line = null; told = ""; }
        }
    }
    /// A few words straight away, when the answer will take a moment.
    public static void Filler() { lock (talk) { if (hushed || told != "" || Talking || Quiet || !Pack.Ready) return; string x = new[] { "Let me check.", "One second.", "Let me see." }[Environment.TickCount / 1000 % 3]; Put(x); Saying = x; } }
    static void Put(string x) {
        if (Trace != null) { Trace(x); return; } if (line == null) { Stop(); var l = line = new BlockingCollection<string>(); int mine = turn; busy = mine + 1; new Thread(() => Speak(l.GetConsumingEnumerable(), mine)) { IsBackground = true }.Start(); } line.Add(x);
    }
    /// Loads the voice early, so it's ready by the time there's an answer.
    public static void Warm() { if (Pack.Ready && !Quiet) ThreadPool.QueueUserWorkItem(z => { lock (gate) if (speaker == IntPtr.Zero) { speaker = Native.Speaker(); int r; if (speaker != IntPtr.Zero) Native.Say(speaker, "Hi.", Who, out r); } if (rest != null) rest.Dispose(); rest = new Timer(y => Sleep(), null, 300000, Timeout.Infinite); }); }
    static short[] Sound(string p, out int rate) {
        lock (gate) {
            rate = 44100; if (speaker == IntPtr.Zero) speaker = Native.Speaker(); if (speaker == IntPtr.Zero) return null; var x = Native.Say(speaker, p, Who, out rate); if (x == null) return null;
            int i = 0, j = x.Length - 1; while (i < j && Math.Abs(x[i]) < 0.01) i++; while (j > i && Math.Abs(x[j]) < 0.01) j--; i = Math.Max(0, i - 800); j = Math.Min(x.Length - 1, j + 1500); var o = new short[j - i + 1 + rate / 7]; for (int k = i; k <= j; k++) o[k - i] = (short)(Math.Max(-1, Math.Min(1, x[k])) * (mute ? 0 : 32767)); return o;
        }
    }
    static void Speak(IEnumerable<string> all, int mine) {
        IntPtr h = IntPtr.Zero; int size = Marshal.SizeOf(typeof(WaveHeader)); var sent = new List<IntPtr>(); bool whole = false;
        try {
            foreach (var p in all) {
                if (mine != turn) return; int rate; var x = Sound(p, out rate); if (x == null || mine != turn) return;
                if (h == IntPtr.Zero) { var f = new WaveFormat(rate); if (waveOutOpen(out h, -1, ref f, IntPtr.Zero, IntPtr.Zero, 0) != 0) { h = IntPtr.Zero; return; } }
                IntPtr d = Marshal.AllocHGlobal(x.Length * 2), w = Marshal.AllocHGlobal(size); Marshal.Copy(x, 0, d, x.Length); Marshal.StructureToPtr(new WaveHeader { Data = d, Length = x.Length * 2 }, w, false); waveOutPrepareHeader(h, w, size); waveOutWrite(h, w, size); sent.Add(w);
            }
            foreach (var w in sent) while ((((WaveHeader)Marshal.PtrToStructure(w, typeof(WaveHeader))).Flags & 1) == 0) { if (mine != turn) return; Thread.Sleep(15); } whole = true;
        } catch (Exception) { } finally {
            if (h != IntPtr.Zero) { waveOutReset(h); foreach (var w in sent) { waveOutUnprepareHeader(h, w, size); Marshal.FreeHGlobal(((WaveHeader)Marshal.PtrToStructure(w, typeof(WaveHeader))).Data); Marshal.FreeHGlobal(w); } waveOutClose(h); }
            if (busy == mine + 1) busy = 0; if (whole && mine == turn) Finished(); if (rest != null) rest.Dispose(); rest = new Timer(z => Sleep(), null, 300000, Timeout.Infinite);
        }
    }
    static void Sleep() { if (busy != 0) return; lock (gate) if (speaker != IntPtr.Zero) { Native.CloseSpeaker(speaker); speaker = IntPtr.Zero; } }   // gives the memory back
    public static void Stop() { lock (talk) { if (line != null) { if (told != "") hushed = true; line.CompleteAdding(); line = null; } told = ""; } turn++; busy = 0; Saying = ""; if (mouth != null) mouth.SpeakAsyncCancelAll(); }
    public static bool Talking { get { return busy != 0 || mouth != null && mouth.State == System.Speech.Synthesis.SynthesizerState.Speaking; } }
    static bool mute;
    /// SARATHI.exe --follow voice-folder : speaks silently while the words are still coming, then once more with an interruption.
    public static int FollowTest() {
        mute = true; int ends = 0; Finished = () => ends++; var w = "The sky looks blue because the air spreads blue light around. Red light goes straight through instead. That is why sunsets look red.".Split(' ');
        foreach (bool cut in new[] { false, true }) {
            Next(); lock (gate) if (speaker == IntPtr.Zero) speaker = Native.Speaker(); var t = Stopwatch.StartNew(); bool loud = false; ends = 0; if (!cut) Filler();
            for (int i = 0; i < w.Length; i++) { Follow(string.Join(" ", w.Take(i + 1)), false); Thread.Sleep(60); if (cut && i == 18) Stop(); if (cut && i > 18 && Talking) loud = true; }
            double wrote = t.Elapsed.TotalSeconds; Follow(string.Join(" ", w), true); while (Talking && t.Elapsed.TotalSeconds < 40) Thread.Sleep(20); Thread.Sleep(100);
            Console.WriteLine(cut ? "interrupted: " + (loud || ends > 0 ? "WRONG, it kept talking" : "stayed quiet") : "last word written " + wrote.ToString("0.0") + "s, stopped " + t.Elapsed.TotalSeconds.ToString("0.0") + "s, finished " + ends + " time(s)");
        }
        return 0;
    }
    /// SARATHI.exe --say voice-folder out.wav text : writes the natural voice to a file and prints how long it took.
    public static int Test(string f, string text) {
        var t = Stopwatch.StartNew(); double first = 0, len = 0; var all = new List<short>(); int rate = 44100;
        foreach (var p in Pieces(text)) { var x = Sound(p, out rate); if (x == null) { Console.WriteLine("no voice"); return 1; } if (first == 0) first = t.Elapsed.TotalSeconds; all.AddRange(x); len += x.Length / (double)rate; Console.WriteLine("  " + p); }
        Console.WriteLine("first sound after " + first.ToString("0.00") + "s, all " + t.Elapsed.TotalSeconds.ToString("0.00") + "s for " + len.ToString("0.0") + "s of speech, memory " + Process.GetCurrentProcess().PrivateMemorySize64 / 1048576 + " MB");
        using (var w = new BinaryWriter(File.Create(f))) { int n = all.Count * 2; w.Write(Encoding.ASCII.GetBytes("RIFF")); w.Write(36 + n); w.Write(Encoding.ASCII.GetBytes("WAVEfmt ")); w.Write(16); w.Write((short)1); w.Write((short)1); w.Write(rate); w.Write(rate * 2); w.Write((short)2); w.Write((short)16); w.Write(Encoding.ASCII.GetBytes("data")); w.Write(n); foreach (var s in all) w.Write(s); } return 0;
    }
}

/// Listens for "Sarathi" or "Hey Sarathi", then turns what you say into words. All of it happens on this PC, and no sound is saved or sent.
/// Knows whose voice it is, so it can answer only you. What's saved is a list of numbers that describes the voice, never a recording, and it stays on this PC.
/// This is for convenience, not a lock: a recording of you, or someone who sounds like you, could get past it.
public static class VoiceMatch {
    public const int Needed = 5; public const float Never = 0.12f, Near = 0.3f;   // near: enough to open the window, not enough to obey
    /// How alike a voice must be. Measured on 25 people, then raised a little for someone whose five clips are very alike.
    public static float Sure = 0.44f;
    static float[] mine; static bool looked; static readonly List<float[]> first = new List<float[]>(); static readonly object gate = new object();
    static string File0 { get { return Pack.At("my-voice.txt"); } }
    public static bool Known { get { lock (gate) { if (!looked) { looked = true; try { if (File.Exists(File0)) mine = File.ReadAllText(File0).Split(' ').Select(x => float.Parse(x, System.Globalization.CultureInfo.InvariantCulture)).ToArray(); if (mine != null) { Sure = mine[mine.Length - 1]; mine = mine.Take(mine.Length - 1).ToArray(); } } catch (Exception) { mine = null; } } return mine != null; } } }
    public static void Forget() { lock (gate) { mine = null; looked = true; first.Clear(); if (File.Exists(File0)) File.Delete(File0); } }
    public static void Restart() { lock (gate) first.Clear(); }
    /// Only the talking, at a steady loudness.
    public static float[] Talking(float[] x) {
        const int k = 800; int n = x.Length / k; var l = new double[n]; for (int i = 0; i < n; i++) { double p = 0; for (int j = i * k; j < (i + 1) * k; j++) p += x[j] * x[j]; l[i] = Math.Sqrt(p / k); }
        double top = n == 0 ? 0 : l.Max(); if (top <= 0.002) return new float[0]; int a = Array.FindIndex(l, v => v > top * 0.12), b = Array.FindLastIndex(l, v => v > top * 0.12); a = Math.Max(0, a - 1) * k; b = Math.Min(x.Length, (b + 2) * k);
        var y = x.Skip(a).Take(b - a).ToArray(); float g = 0.5f / Math.Max(0.01f, y.Max(v => Math.Abs(v))); return y.Select(v => v * g).ToArray();
    }
    static float[] Unit(float[] v) { float n = (float)Math.Max(1e-6, Math.Sqrt(v.Sum(z => (double)z * z))); return v.Select(z => z / n).ToArray(); }
    static float Like(float[] a, float[] b) { float s = 0; if (a.Length == b.Length) for (int i = 0; i < a.Length; i++) s += a[i] * b[i]; return s; }
    static float[] Mean() { return Mean(first); } static float[] Mean(List<float[]> f) { return Unit(Enumerable.Range(0, f[0].Length).Select(i => f.Sum(v => v[i])).ToArray()); }
    static float[] Print(float[] x) { x = Talking(x); if (x.Length < 4800) return null; var p = Native.Print(x); return p == null ? null : Unit(p); }
    /// How much this sounds like you, from about 0 to 1. Less than 0 when it can't tell.
    public static float Score(float[] x) { if (!Known) return 1; lock (gate) { var p = Print(x); return p == null || mine == null ? -1 : Like(p, mine); } }
    /// One "Hey Sarathi" while learning. Returns how many it has, or 0 if this one sounded like someone else.
    public static int Learn(float[] x) {
        lock (gate) {
            var p = Print(x); if (p == null || first.Count > 0 && Like(p, Mean()) < 0.35f) return 0; first.Add(p); if (first.Count < Needed) return first.Count;
            float own = Enumerable.Range(0, first.Count).Average(i => Like(first[i], Mean(first.Where((z, j) => j != i).ToList()))); Sure = Math.Min(0.55f, Math.Max(0.44f, own * 0.65f));
            mine = Mean(); looked = true; first.Clear(); File.WriteAllText(File0, string.Join(" ", mine.Concat(new[] { Sure }).Select(v => v.ToString("R", System.Globalization.CultureInfo.InvariantCulture)))); return Needed;
        }
    }
}

public class Talk : IDisposable {
    [DllImport("winmm.dll")] static extern int waveInOpen(out IntPtr h, int dev, ref WaveFormat f, IntPtr cb, IntPtr u, int flags); [DllImport("winmm.dll")] static extern int waveInPrepareHeader(IntPtr h, IntPtr p, int n); [DllImport("winmm.dll")] static extern int waveInUnprepareHeader(IntPtr h, IntPtr p, int n); [DllImport("winmm.dll")] static extern int waveInAddBuffer(IntPtr h, IntPtr p, int n); [DllImport("winmm.dll")] static extern int waveInStart(IntPtr h); [DllImport("winmm.dll")] static extern int waveInReset(IntPtr h); [DllImport("winmm.dll")] static extern int waveInClose(IntPtr h);
    public Action Woke = () => { }; public Action<string> Heard = x => { }, Words = x => { };   // Words(null) means I've stopped listening
    readonly Wake wake = new Wake(); IntPtr reader; readonly List<float> kept = new List<float>(); volatile bool quit, begin; Thread loop;
    public volatile bool Learning; public Action<int> Lesson = n => { }; bool owed;   // owed: called, but not sure yet that it's you
    bool awake, called, maybe; int spoke; double quiet, since, checkedAt, floor = 0.004; string text = ""; bool fresh; public bool Always = true;
    const int Step = 1280;

    static readonly Regex HeyR = new Regex(@"\b(?:hey|hi|okay|ok|hello)[, ]+(?:sar+a+th?[iey]+|sar+a+f[iey]+|ser+a+(?:ph|f|th)[iey]+|sarth?[iy]|sara ?th?[iey]+|sar(?:a|ah),? (?:tea|tee|the|thee|t|v|vee)|surat[hi]+|sorority)\b[,.!? ]*", RegexOptions.IgnoreCase), Bare = new Regex(@"(?:^|[.!?] )\s*(?:sar+a+th?[iey]+|sar+a+f[iey]+|ser+a+(?:ph|f|th)[iey]+)\b[,.!? ]*", RegexOptions.IgnoreCase);
    static readonly HashSet<string> Starts = new HashSet<string> { "search", "show", "set", "start", "stop", "send", "save", "say", "spell", "sing", "shut", "scroll", "skip", "sort", "summarize", "summarise", "switch", "sleep", "see", "snooze", "share", "spotify", "sum", "should", "some", "screenshot", "slack", "safari" };
    /// What was said after the name. The wake model has already heard it, so any odd spelling is dropped too: "hey Zara tea, open notes".
    public static string After(string t) {
        var m = HeyR.Matches(t); if (m.Count == 0) m = Bare.Matches(t); if (m.Count > 0) return t.Substring(m[m.Count - 1].Index + m[m.Count - 1].Length).Trim();
        var w = t.Split(new[] { ' ' }, StringSplitOptions.RemoveEmptyEntries).ToList(); Func<string, string> bare = s => new string(s.ToLower().Where(char.IsLetter).ToArray());
        bool hi = w.Count > 0 && new[] { "hey", "hi", "hello", "ok", "okay", "hay", "a", "he", "they" }.Contains(bare(w[0])); if (hi) w.RemoveAt(0); else if (w.Count > 0 && bare(w[0]).Length > 7 && Far(bare(w[0]), "heysarathi") <= 4) return string.Join(" ", w.Skip(1)).Trim(' ', ',', '.', '!'); int best = 99, n = 0; for (int k = 1; k <= 3 && k <= w.Count; k++) { int d = Far(string.Concat(w.Take(k).Select(bare)), "sarathi"); if (d < best) { best = d; n = k; } }
        if (best <= 4 && (hi || "sczth".Contains((bare(w[0]) + "-")[0]))) w.RemoveRange(0, n); else if (hi && w.Count > 0 && (w.Count == 1 || "sz".Contains((bare(w[0]) + "-")[0]) && !Starts.Contains(bare(w[0])))) w.RemoveAt(0);
        return string.Join(" ", w).Trim(' ', ',', '.', '!', '?') + (t.EndsWith("?") && w.Count > 0 ? "?" : "");
    }
    /// A second look, once there are words: "hey Sarah" and "on Saturday" sound close to my name but aren't it. Null means there isn't enough to tell yet.
    public static bool? Meant(string t) {
        if (HeyR.IsMatch(t) || Bare.IsMatch(t)) return true; var w = Regex.Matches(t.ToLower(), "[a-z']+").Cast<Match>().Select(m => m.Value).ToList(); if (w.Count > 0 && new[] { "hey", "hi", "hello", "ok", "okay", "hay", "he", "a" }.Contains(w[0])) w.RemoveAt(0); if (w.Count == 0) return null;
        if (new[] { "sarah", "sara", "siri", "sorry", "there", "saturday", "sir", "sahara", "strategy", "everybody", "everyone", "sam", "zara", "so", "sat", "alexa", "google", "guys", "man", "ceremony", "certainly", "marathi", "parvathi" }.Contains(w[0])) return w.Count == 1 ? (bool?)null : new[] { "t", "tea", "tee", "thee", "ti", "v" }.Contains(w[1]);
        if (Enumerable.Range(1, Math.Min(3, w.Count)).Any(n => { string x = string.Concat(w.Take(n)); return Far(x, "sarathi") <= (n == 1 && x.Length > 4 ? 4 : 3); })) return true;
        return w.Count == 1 ? (bool?)null : false;   // one word may still be half said
    }
    /// How many letters have to change to turn one word into the other.
    public static int Far(string a, string b) { var d = Enumerable.Range(0, b.Length + 1).ToArray(); for (int i = 0; i < a.Length; i++) { int p = d[0]; d[0] = i + 1; for (int j = 0; j < b.Length; j++) { int q = d[j + 1]; d[j + 1] = Math.Min(Math.Min(q, d[j]) + 1, p + (a[i] == b[j] ? 0 : 1)); p = q; } } return d[b.Length]; }
    /// How long to wait in the quiet before acting. Someone who stops at "and" or "to" is still thinking.
    public static double Pause(string c) { if (Regex.IsMatch(c.Trim(' ', '.', ',', '!', '?'), @"^(?:(?:please )?(?:(?:un)?mute|(?:next|previous|skip)(?: (?:the |this )?(?:song|track))?|(?:pause|resume)(?: (?:the |this )?(?:music|song|video))?|volume (?:up|down)|louder|quieter|turn (?:it|the volume) (?:up|down)|(?:turn|switch) (?:on|off) (?:the )?(?:dark mode|wi-?fi|bluetooth|torch)|lock (?:my |the )?(?:screen|mac|pc|laptop|computer)|take a screenshot|show (?:the |my )?desktop|(?:what's my |how's my )?battery|what time is it|what's the time|scroll (?:up|down)|go back))$", RegexOptions.IgnoreCase)) return 0.35;   // nothing can come after these
       
        var w = Regex.Matches(c.ToLower(), "[a-z0-9']+").Cast<Match>().Select(m => m.Value).ToList(); if (w.Count == 0) return 8; string l = w[w.Count - 1];
        if (new[] { "and", "or", "but", "to", "the", "a", "an", "of", "for", "with", "in", "on", "at", "my", "your", "is", "are", "that", "because", "if", "from", "about", "so", "um", "uh", "er", "like" }.Contains(l) && w.Count < 40) return 2.2;
        return w.Count == 1 && !new[] { "stop", "help", "thanks", "cancel", "nothing", "pause", "yes", "no", "please" }.Contains(l) ? 1.3 : 0.6;
    }
    public static bool Enough(string c) { return Regex.IsMatch(c.Trim(), @"^(?:please )?(?:stop|stop (?:it|talking)|never ?mind|cancel|that's (?:all|it)|nothing|thanks|thank you(?: so much| very much)?|no thanks|no thank you|be quiet|quiet|shut up|okay thanks|ok thanks|bye|goodbye)[.! ]*$", RegexOptions.IgnoreCase); }

    public void Start() { IntPtr h; var f = new WaveFormat(16000); if (waveInOpen(out h, -1, ref f, IntPtr.Zero, IntPtr.Zero, 0) != 0) throw new InvalidOperationException("no microphone"); loop = new Thread(() => Run(h)) { IsBackground = true, Priority = ThreadPriority.AboveNormal }; loop.Start(); }
    void Run(IntPtr h) {
        int size = Marshal.SizeOf(typeof(WaveHeader)); var hs = new List<IntPtr>(); for (int i = 0; i < 100; i++) { IntPtr w = Marshal.AllocHGlobal(size); Marshal.StructureToPtr(new WaveHeader { Data = Marshal.AllocHGlobal(Step * 2), Length = Step * 2 }, w, false); waveInPrepareHeader(h, w, size); waveInAddBuffer(h, w, size); hs.Add(w); }
        Read0(); waveInStart(h); int at = 0; var s = new short[Step];
        while (!quit) {
            var x = (WaveHeader)Marshal.PtrToStructure(hs[at], typeof(WaveHeader)); if ((x.Flags & 1) == 0) { Thread.Sleep(10); continue; }
            Marshal.Copy(x.Data, s, 0, Step); x.Flags &= ~1; Marshal.StructureToPtr(x, hs[at], false); waveInAddBuffer(h, hs[at], size); at = (at + 1) % hs.Count; try { Take(s.Select(v => v / 32768f).ToArray()); } catch (Exception) { Close(); }
        }
        waveInReset(h); foreach (var w in hs) { var x = (WaveHeader)Marshal.PtrToStructure(w, typeof(WaveHeader)); waveInUnprepareHeader(h, w, size); Marshal.FreeHGlobal(x.Data); Marshal.FreeHGlobal(w); } waveInClose(h); if (reader != IntPtr.Zero) Native.CloseReader(reader);
    }
    /// The microphone button, and carrying on after an answer: listens now, without the name.
    public void Now() { begin = true; }
    /// Every 80 ms of sound comes through here. Until the name is heard, only the small wake model gets it and the last two seconds are kept in memory.
    public void Take(float[] x) {
        kept.AddRange(x); if (!awake && kept.Count > 32000) kept.RemoveRange(0, kept.Count - 32000);
        double p = 0; foreach (var v in x) p += v * v; p = Math.Sqrt(p / x.Length); Fx.Loud = awake ? (float)Math.Min(1, p * 9) : 0; floor = p < floor ? Math.Max(0.0005, p) : Math.Min(0.02, floor * 1.004); bool loud = p > Math.Max(0.004, floor * 3); double dt = x.Length / 16000.0; since += dt;
        if (wake.Add(x) && Always && !(Voice.Talking && Voice.Saying.ToLower().Contains("sarathi"))) {
            var name = kept.Skip(Math.Max(0, kept.Count - 20800)).ToArray(); if (Learning) { int n = VoiceMatch.Learn(name); if (n == VoiceMatch.Needed) Learning = false; Lesson(n); return; }
            float like = VoiceMatch.Score(name); if (VoiceMatch.Known && like >= 0 && like < VoiceMatch.Never) return; bool me = !VoiceMatch.Known || like >= VoiceMatch.Sure; near = !VoiceMatch.Known || like >= VoiceMatch.Near;
            if (wake.Sure && me) Voice.Stop(); bool n0 = near; Open(true); near = n0; owed = !me; maybe = !(wake.Sure && near); if (!maybe) { Words(""); Woke(); } return; }
        if (begin) { begin = false; if (!awake) { kept.Clear(); Open(false); owed = VoiceMatch.Known; } } if (!awake || Voice.Talking && !maybe) return;
        if (loud) { spoke++; quiet = 0; if (spoke > 2) fresh = true; } else quiet += dt;
        if (maybe) {   // not certain it was my name, so check the words before making a sound
            if (since < 0.25) return; if (checkedAt > 0 && since - checkedAt < 0.5) return; checkedAt = since; bool? yes = Meant(Read()); if (yes == false && since > 0.8 || since > 2.5) { Close(); return; } if (yes != true) return; maybe = false; fresh = true; if (!owed) Voice.Stop(); if (!owed || near) { Words(""); Woke(); } return; }
        if (fresh && quiet > 0.3) { fresh = false; string t = Read(); if (t == "" && text != "") return; text = called ? After(t) : t; if (!called && since < 2.5 && Voice.Saying != "" && Voice.Saying.ToLower().Contains(text.ToLower().Trim(' ', '.', ',', '!', '?'))) text = ""; if (!owed || !called || near) Words(text); }
        else if (fresh && since > 1 && spoke % 12 == 0 && loud) { string t = Read(); if (!owed || !called || near) Words(called ? After(t) : t); }
        if (text.Count(char.IsLetter) > 1 && !fresh && quiet > Pause(text)) { string c = text; if (!Mine()) { Close(); Refused(); return; } Close(); if (!Enough(c)) Heard(c); }
        else if (text.Count(char.IsLetter) <= 1 && quiet > (called ? 7 : 8) || kept.Count > 16000 * 30) { string c = text; if (c.Count(char.IsLetter) > 1 && !Mine()) c = ""; Close(); if (c.Count(char.IsLetter) > 1 && !Enough(c)) Heard(c); }
    }
    /// When the name alone wasn't enough to go by, there's now a whole sentence to judge by.
    bool Mine() { if (!owed) return true; var x = kept.Skip(Math.Max(0, kept.Count - 160000)).ToArray(); if (VoiceMatch.Score(x) < (VoiceMatch.Talking(x).Length < 16000 ? 0.3f : VoiceMatch.Sure)) return false; owed = false; if (called) { Voice.Stop(); if (!near) Woke(); } return true; }
    bool near = true; public Action Refused = () => { };   // it was someone else
    /// Loading the reader takes a few seconds on a busy PC, so it happens before anyone speaks.
    void Read0() { if (reader == IntPtr.Zero) reader = Native.Reader(); if (reader != IntPtr.Zero) Native.Read(reader, new float[16000]); }
    string Read() { if (reader == IntPtr.Zero) reader = Native.Reader(); string t = reader == IntPtr.Zero ? "" : Native.Read(reader, Spoken()); Note("read " + (kept.Count / 16000.0).ToString("0.0") + "s: " + t); return t; }
    /// Only the part with talking in it, at a steady loudness. The reader gives nothing back when there's a lot of quiet around the words.
    float[] Spoken() {
        int n = kept.Count / Step, a = -1, b = 0; float top = 0.01f; double low = Math.Max(0.003, floor * 2.5);
        for (int i = 0; i < n; i++) { double p = 0; for (int k = i * Step; k < (i + 1) * Step; k++) { p += kept[k] * kept[k]; } if (Math.Sqrt(p / Step) < low) continue; if (a < 0) a = i; b = i; }
        if (a < 0) return new float[Step]; a = Math.Max(0, a - 2) * Step; b = Math.Min(kept.Count, (b + 4) * Step); var x = kept.GetRange(a, b - a).ToArray(); foreach (var v in x) top = Math.Max(top, Math.Abs(v)); float g = Math.Min(8, 0.6f / top); for (int i = 0; i < x.Length; i++) x[i] *= g; return x;
    }
    public Action<string> Trace; void Note(string s) { if (Trace != null) Trace(since.ToString("0.0") + " " + s); }
    void Open(bool byName) { Note("open"); awake = true; called = byName; owed = false; near = true; text = ""; quiet = 0; since = 0; spoke = 0; fresh = byName; checkedAt = 0; maybe = false; if (!byName) Words(""); }
    void Close() { Note("close, quiet " + quiet.ToString("0.0") + ", text " + text); awake = maybe = false; text = ""; kept.Clear(); Words(null); }
    public void Dispose() { quit = true; if (loop != null && Thread.CurrentThread != loop) loop.Join(2000); }

    static float[] Wav(string f) { var b = File.ReadAllBytes(f); int i = 12; while (i + 8 < b.Length && Encoding.ASCII.GetString(b, i, 4) != "data") { int c = BitConverter.ToInt32(b, i + 4); i += 8 + c + (c & 1); } if (i + 8 >= b.Length) return new float[0]; int n = Math.Min(BitConverter.ToInt32(b, i + 4), b.Length - i - 8) / 2; var x = new float[n]; for (int k = 0; k < n; k++) x[k] = BitConverter.ToInt16(b, i + 8 + k * 2) / 32768f; return x; }
    /// SARATHI.exe --talk voice-folder a.wav ... : plays 16 kHz sound files through the same path as the microphone.
    public static int Test(string[] files) {
        Voice.Quiet = true; var t = Stopwatch.StartNew(); double all = 0; var r = new Random(1);
        IntPtr rd = Native.Reader(); Native.Read(rd, new float[16000]); Console.WriteLine("reader ready after " + t.Elapsed.TotalSeconds.ToString("0.0") + "s");
        foreach (var f in files.SelectMany(p => Directory.Exists(p) ? Directory.GetFiles(p, "*.wav") : new[] { p }).Where(p => !Path.GetFileName(p).StartsWith("._"))) { string got = "-", saw = ""; int woke = 0; double slow = 0; var k = new Talk { Woke = () => woke++, Heard = c => got = c, Words = c => saw += c == null ? "" : c + "/", reader = rd }; if (Environment.GetEnvironmentVariable("TRACE") != null) k.Trace = z => Console.WriteLine("      " + z); var x = Enumerable.Repeat(0f, 32000).Concat(Wav(f)).Concat(Enumerable.Repeat(0f, 40000)).Select(v => v + (float)(r.NextDouble() - .5) * 0.0004f).ToArray(); all += x.Length / 16000.0;
            if (Path.GetFileName(f).Contains("@") && !VoiceMatch.Known) k.Learning = true; if (Path.GetFileName(f).StartsWith("+")) k.Now(); k.Lesson = n => got = "lesson " + n;
            for (int i = 0; i + Step <= x.Length; i += Step) { var s = Stopwatch.StartNew(); k.Take(x.Skip(i).Take(Step).ToArray()); slow = Math.Max(slow, s.Elapsed.TotalMilliseconds); } Console.WriteLine(Path.GetFileName(f) + " | " + (woke > 0 ? "WOKE" : "-") + " | " + got + (got == "-" && woke > 0 ? " (saw " + saw + " raw " + k.Read() + ")" : "") + " | slowest step " + slow.ToString("0") + " ms"); }
        Console.WriteLine(all.ToString("0") + "s of sound in " + t.Elapsed.TotalSeconds.ToString("0.0") + "s, memory " + Process.GetCurrentProcess().PrivateMemorySize64 / 1048576 + " MB"); return 0;
    }
}
}
