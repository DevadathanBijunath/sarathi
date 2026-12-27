"""A stand-in for Telegram on this computer, for the tests. A stranger and the owner both write; only the owner should be answered."""
import http.server, json, sys, time
said, sent, code = [], [], ['']
def m(i, chat, text, kind='private'): return {'update_id': i, 'message': {'chat': {'id': chat, 'type': kind}, 'text': text}}
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def out(self, r): b = json.dumps({'ok': True, 'result': r}).encode(); self.send_response(200); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self): code[0] = self.path.split('/')[-1]; self.out(True)
    def do_POST(self):
        d = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        if self.path.endswith('sendMessage'): sent.append(d); print(d['chat_id'], '<-', d['text'].replace('\n', ' / ')[:160], flush=True); return self.out(True)
        n = d['offset']; all = [m(1, 66, 'open calculator'), m(2, 66, '000000'), m(3, 5, code[0]), m(4, 66, "what's on my list"), m(5, 5, 'add buy milk to my list'), m(6, 5, "what's on my list"), m(7, 5, 'open calculator'), m(8, 5, 'read my latest email'), m(9, 5, "what's on my list", 'group')]
        l = [x for x in all if x['update_id'] >= n][:3]
        if not l: time.sleep(.5)
        self.out(l)
s = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H); print(s.server_port, flush=True); s.serve_forever()
