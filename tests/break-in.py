"""Tries to break into a test device: wrong codes, a stranger, a copied id, and junk. Usage: break-in.py PORT ID-OF-A-REAL-MEMBER ID-OF-THIS-DEVICE"""
import base64, json, os, socket, struct, sys
port, member, me = int(sys.argv[1]), sys.argv[2], sys.argv[3]; bad = 0
def talk(first, then=None):
    s = socket.create_connection(("127.0.0.1", port), 5); s.settimeout(20); b = json.dumps(first).encode() if isinstance(first, dict) else first
    s.sendall(struct.pack(">I", len(b)) + b)
    def read():
        try:
            h = s.recv(4, socket.MSG_WAITALL); return s.recv(struct.unpack(">I", h)[0], socket.MSG_WAITALL) if len(h) == 4 else None
        except OSError: return None
    r = read()
    if r and then: s.sendall(struct.pack(">I", len(then)) + then); return r, read(), read()
    return r
def check(what, ok):
    global bad; bad += not ok; print("ok  " if ok else "BAD ", what)
junk = lambda n: base64.b64encode(os.urandom(n)).decode()
for k in range(5): r = json.loads(talk({"v": 1, "join": junk(64), "name": "x", "kind": "mac", "proof": junk(32)})); check("wrong code %d is refused" % (k + 1), "no" in r and "pub" not in r)
r = json.loads(talk({"v": 1, "join": junk(64), "name": "x", "kind": "mac", "proof": junk(32)})); check("after five, the code is cancelled", "waiting" in r.get("no", ""))
check("a stranger gets no answer", not talk({"v": 1, "from": "0" * 16, "to": me, "eph": junk(64)}))
check("a key that isn't on the curve is refused", not talk({"v": 1, "from": member, "to": me, "eph": base64.b64encode(b"\0" * 63 + b"\1").decode()}))
check("a huge message is refused", not talk(b"x" * 5000)); check("junk is refused", not talk(b"not json")); check("an empty message is refused", not talk(b""))
# a real point on the curve (the generator), so the first step passes: but without the member's key nothing can be read or sent
g = bytes.fromhex("6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c2964fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5")
r = talk({"v": 1, "from": member, "to": me, "eph": base64.b64encode(g).decode()}, os.urandom(16 + 64 + 32)); check("someone using a member's id is cut off at the first message", isinstance(r, tuple) and r[2] is None)
print("failures:", bad); sys.exit(bad > 0)
