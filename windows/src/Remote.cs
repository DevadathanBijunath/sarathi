using System;
using System.Collections;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Web.Script.Serialization;

namespace Sarathi {
/// Talk to Sarathi from your phone through your own Telegram bot. Off until you add the bot.
/// It answers one chat only, the one that sent the code shown here, and it can't press, open, send or delete anything.
/// The Mac version of this is app/Remote.swift.
public class Remote {
    public string Code = "", State = "", Base = "https://api.telegram.org/bot", TestToken; public long Chat; public Func<string, string> Ask = x => ""; public Action Changed = () => { };
    static string KeyFile { get { return Path.Combine(Life.Folder, "telegram.bin"); } } int round, wrong;
    public static bool Saved { get { return File.Exists(KeyFile); } }
    /// What a message from outside may do. Everything else is refused, whatever the message says.
    public static bool Allowed(Act a) { return Regex.IsMatch(a.Skill, "^(?:todo|done|list|remind|focus|stop|break|extend|left|diary|weather|brief|status|battery|calc|now|remember)$"); }
    public const string Refusal = "I can't do that from Telegram. Here I do lists, reminders, timers, your calendar, the weather, how the computer is doing, and questions.";

    public string Save(string token) {
        token = token.Trim(); if (token != "" && !Regex.IsMatch(token, @"^\d{6,12}:[A-Za-z0-9_-]{30,50}$")) return "That isn't a bot token. BotFather gives you one like 123456789:ABC\u2026"; Chat = 0;
        if (token == "") File.Delete(KeyFile); else { Directory.CreateDirectory(Path.GetDirectoryName(KeyFile)); File.WriteAllBytes(KeyFile, ProtectedData.Protect(Encoding.UTF8.GetBytes(token), null, DataProtectionScope.CurrentUser)); } Start(); return null;
    }
    public void Stop() { round++; }
    public void Start() {
        int mine = ++round; Code = State = ""; if (TestToken == null && !Saved) return; string t; try { t = TestToken ?? Encoding.UTF8.GetString(ProtectedData.Unprotect(File.ReadAllBytes(KeyFile), null, DataProtectionScope.CurrentUser)); } catch (CryptographicException) { State = "I couldn't read the token. Remove it and add it again."; return; }
        if (Chat == 0) NewCode(); if (TestToken != null) { Tell(); } new Thread(() => Listen(t, mine)) { IsBackground = true }.Start();
    }
    void Tell() { using (var c = new WebClient()) c.DownloadString(Base.Replace("/bot", "/code/") + Code); }   // for the tests
    void NewCode() { var b = new byte[4]; using (var r = new RNGCryptoServiceProvider()) r.GetBytes(b); Code = (BitConverter.ToUInt32(b, 0) % 1000000).ToString("000000"); wrong = 0; }
    object Call(string t, string m, object body) {
        ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12; var js = new JavaScriptSerializer(); var q = (HttpWebRequest)WebRequest.Create(Base + t + "/" + m); q.Method = "POST"; q.ContentType = "application/json"; q.UserAgent = "sarathi"; q.AllowAutoRedirect = false; q.Timeout = q.ReadWriteTimeout = 45000; var b = Encoding.UTF8.GetBytes(js.Serialize(body));
        using (var o = q.GetRequestStream()) o.Write(b, 0, b.Length); using (var r = q.GetResponse()) using (var s = new StreamReader(r.GetResponseStream(), Encoding.UTF8)) return Get(js.Deserialize<Dictionary<string, object>>(s.ReadToEnd()), "result");
    }
    static object Get(object d, string k) { object v; var x = d as Dictionary<string, object>; return x != null && x.TryGetValue(k, out v) ? v : null; }
    void Listen(string t, int mine) {
        long next = 0; bool first = true;
        while (mine == round) {
            try {
                var l = Call(t, "getUpdates", new { timeout = first ? 0 : 30, offset = next, allowed_updates = new[] { "message" } }) as ArrayList ?? new ArrayList(); if (State != "") { State = ""; Changed(); }
                foreach (var u in l) {
                    next = Math.Max(next, Convert.ToInt64(Get(u, "update_id")) + 1); if (first && Chat != 0) continue;   // old messages from while I was closed
                    object m = Get(u, "message"), c = Get(m, "chat"); string text = Get(m, "text") as string; if (text == null || (Get(c, "type") as string) != "private" || mine != round) continue;
                    long id = Convert.ToInt64(Get(c, "id")); string r = Reply(id, text.Length > 500 ? text.Substring(0, 500) : text); if (!string.IsNullOrEmpty(r)) try { Call(t, "sendMessage", new { chat_id = id, text = r.Length > 3500 ? r.Substring(0, 3500) : r }); } catch (WebException) { }
                }
                first = false;
            } catch (Exception e) { if (mine != round) return; var w = e as WebException; var h = w == null ? null : w.Response as HttpWebResponse; State = h != null && ((int)h.StatusCode == 401 || (int)h.StatusCode == 404) ? "Telegram didn't accept that token. Remove it and add it again." : "I can't reach Telegram. I'll keep trying."; Changed(); Thread.Sleep(20000); }
        }
    }
    /// Null means say nothing, so strangers learn nothing.
    public string Reply(long id, string text) {
        if (Chat == 0) {
            if (Code != "" && Regex.Replace(text, "[^0-9]", "") == Code) { Chat = id; Code = ""; Changed(); return "Hello! I'm listening to this chat only. Ask me what's on your list, or say: remind me at 6pm to call Sam"; }
            if (++wrong > 4) { NewCode(); Changed(); } return null;
        }
        return id == Chat ? Ask(text) : null;
    }
}
}
