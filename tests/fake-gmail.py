"""A stand-in for Gmail on this computer, for the tests. It fails the test if anything tries to change the mailbox."""
import base64, re, socket, sys, threading
M = {
 7: b'From: =?UTF-8?B?UHJpeWEgTuKAmQ==?= <priya@example.org>\r\nSubject: =?UTF-8?Q?Trip_on_Friday=2C_caf=C3=A9_first?=\r\nDate: Sun, 27 Dec 2026 10:00:00 +0530\r\nContent-Type: multipart/alternative; boundary="b1"\r\n\r\n--b1\r\nContent-Type: text/plain; charset="utf-8"\r\nContent-Transfer-Encoding: quoted-printable\r\n\r\nHi! The bus leaves at 7 on Friday. Please bring =E2=82=B9500 and=\r\n a water bottle.\r\n--b1\r\nContent-Type: text/html\r\n\r\n<b>no</b>\r\n--b1--\r\n',
 5: b'From: "Shop" <shop@example.org>\r\nSubject: Your invoice {42}\r\nDate: Sat, 26 Dec 2026 10:00:00 +0530\r\nContent-Type: text/html; charset=utf-8\r\nContent-Transfer-Encoding: base64\r\n\r\n' + base64.b64encode(b'<style>x{}</style><p>Invoice total: 1,200 &amp; paid</p>') + b'\r\n'}
def one(c):
    f = c.makefile('rb'); c.sendall(b'* OK ready\r\n')
    for l in f:
        t, _, r = l.decode().strip().partition(' '); u = r.upper(); ok = b' OK done\r\n'
        if u.startswith('LOGIN'): ok = ok if 'abcdabcdabcdabcd' in r else b' NO wrong\r\n'
        elif u.startswith('EXAMINE'): c.sendall(b'* 2 EXISTS\r\n')
        elif u.startswith('UID SEARCH'): c.sendall(b'* SEARCH' + (b' 7' if 'priya' in r else b' 5' if 'invoice' in r else b'' if 'nobody' in r else b' 5 7') + b'\r\n')
        elif u.startswith('UID FETCH'):
            i = int(r.split()[2]); d = M[i] if 'BODY.PEEK[]' in r else M[i].split(b'\r\nContent-Type')[0] + b'\r\n\r\n'; k = b'BODY[]<0>' if 'PEEK[]' in r else b'BODY[HEADER.FIELDS (FROM SUBJECT DATE)]'
            c.sendall(b'* 1 FETCH (UID %d %s {%d}\r\n' % (i, k, len(d)) + d + b')\r\n')
        elif not u.startswith('LOGOUT'): print('TRIED TO CHANGE SOMETHING:', r, flush=True); ok = b' BAD no\r\n'
        c.sendall(t.encode() + ok)
s = socket.socket(); s.bind(('127.0.0.1', 0)); s.listen(); print(s.getsockname()[1], flush=True)
while True: threading.Thread(target=one, args=(s.accept()[0],), daemon=True).start()
