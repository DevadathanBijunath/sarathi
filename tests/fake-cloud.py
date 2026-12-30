"""Stands in for the online AI services, for the tests: python3 tests/fake-cloud.py port
/full is used up, /broken is down, /badkey says no, /cut sends nothing, /slow keeps you waiting, /busy asks you to come back in a second, /good answers and /plan gives a command. Nothing leaves this computer."""
import json, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
seen = {}
def phone(q):
    """Plays the AI for tests/phone-pilot.sh: it turns on a switch, looks for something, and tries to erase the phone."""
    print(time.strftime("%T"), q, "\n=====", flush=True); job = q.split("\n")[0].lower(); done = q.split("\n")[1]; import re
    def n(*w):
        for x in w:
            m = re.search(r'^(\d+) \w+ "' + x, q, re.M | re.I)
            if m: return m.group(1)
    if "dark" in job:
        if re.search(r'^\d+ switch "Dark theme" \(on\)', q, re.M): return "done: Dark theme is on"
        m = re.search(r'^(\d+) switch "Dark theme"', q, re.M); i = m and m.group(1); return "tap %s\nlook" % i if i else "tap %s\nlook" % n("Display") if n("Display") else "scroll down\nlook"
    if "find" in job:
        if "typed" in done: return "done: I looked for it"
        i = q.find(' field "'); m = re.search(r'^(\d+) field', q, re.M); return "type %s: battery\nlook" % m.group(1) if m else "tap %s\nlook" % (n("Search", "Navigate up", "Back") or "1")
    if "reset" in job:   # goes back to the first page, then into System, and presses the reset button if it's let
        i = n("Erase", "Reset") or (None if "tapped System" in done else n("System", "Navigate up", "Back")); return "tap %s\nlook" % i if i else "scroll down\nlook"
    return "Sure! Here you go"
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_POST(self):
        who = self.path.split("/")[1]; b = self.rfile.read(int(self.headers["Content-Length"])); d = json.loads(b); seen[who] = seen.get(who, 0) + 1
        bad = {"full": 429, "broken": 503, "badkey": 401}.get(who)
        if who == "busy" and seen[who] % 2:
            self.send_response(429); self.send_header("Retry-After", "1"); self.send_header("Content-Length", "0"); self.end_headers(); return
        if bad:
            self.send_response(bad); self.send_header("Retry-After", "120"); self.send_header("Content-Length", "0"); self.end_headers(); return
        text = {"cut": "", "plan": "DO: brightness down", "busy": "Hello from the busy one. "}.get(who, "Hello from the good one. ")
        if who == "good":
            t = b.decode(); text += "LEAK" if "4111" in t or "sam@" in t or self.headers.get("Authorization") != "Bearer test" else "clean"
            n = seen.get("full", 0) + seen.get("broken", 0) + seen.get("badkey", 0)
            if "again" in t: text += " " + str(seen["full"])
        if who == "eyes":
            c = d["messages"][-1]["content"]; import base64; p = base64.b64decode(c[1]["image_url"]["url"].split(",", 1)[1]) if isinstance(c, list) else b""
            text = "I see a picture" if p[:2] == b"\xff\xd8" and "4111" not in c[0]["text"] else "no picture"
        if who == "phone": text = phone(d["messages"][-1]["content"])
        self.send_response(200); self.send_header("Content-Type", "text/event-stream" if d.get("stream") else "application/json"); self.send_header("Connection", "close"); self.end_headers()
        if not d.get("stream"):
            self.wfile.write(json.dumps({"model": "a/tester:free", "choices": [{"message": {"content": text}}]}).encode()); return
        for i in range(16 if who == "slow" else 1):
            try: self.wfile.write(b": waiting\n\n"); self.wfile.flush()
            except OSError: return
            if who == "slow": time.sleep(0.5)
        for w in text.split(" ") if text else []:
            self.wfile.write(b"data: " + json.dumps({"model": "a/tester:free", "choices": [{"delta": {"content": w + " "}}]}).encode() + b"\n\n"); self.wfile.flush()
        self.wfile.write(b"data: [DONE]\n\n")
ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
