package sarathi.phone;

import java.io.*;
import java.math.BigInteger;
import java.net.Socket;
import java.nio.ByteBuffer;
import java.nio.charset.StandardCharsets;
import java.security.*;
import java.security.interfaces.ECPublicKey;
import java.security.spec.*;
import java.util.*;
import java.util.concurrent.*;
import javax.crypto.*;
import javax.crypto.spec.*;
import org.json.*;

/** One encrypted connection to one of your devices. The same as Wire in app/Link.swift; docs/devices.md explains it. */
public class Wire {
    private final Socket s; private final DataInputStream in; private final OutputStream out; String peer = ""; private byte[] o, om, i, im; private long sent, got; private int next = 1; private boolean closed;
    private final Map<Integer, CompletableFuture<JSONObject>> waiting = new HashMap<>(); private static final SecureRandom dice = new SecureRandom();
    Wire(Socket s) throws IOException { this.s = s; s.setTcpNoDelay(true); in = new DataInputStream(new BufferedInputStream(s.getInputStream())); out = s.getOutputStream(); }
    void patience(int sec) throws IOException { s.setSoTimeout(sec * 1000); }

    // --- keys: P-256, written as 64 bytes
    static KeyPair pair() throws GeneralSecurityException { KeyPairGenerator g = KeyPairGenerator.getInstance("EC"); g.initialize(new ECGenParameterSpec("secp256r1")); return g.generateKeyPair(); }
    private static byte[] fixed(BigInteger n) { byte[] b = n.toByteArray(), r = new byte[32]; int k = Math.min(32, b.length); System.arraycopy(b, b.length - k, r, 32 - k, k); return r; }
    static byte[] raw(PublicKey k) { ECPoint w = ((ECPublicKey) k).getW(); return join(fixed(w.getAffineX()), fixed(w.getAffineY())); }
    static byte[] shared(KeyPair mine, byte[] pub) throws GeneralSecurityException {
        if (pub.length != 64) throw new GeneralSecurityException("not a key"); ECParameterSpec p = ((ECPublicKey) mine.getPublic()).getParams(); BigInteger x = new BigInteger(1, Arrays.copyOf(pub, 32)), y = new BigInteger(1, Arrays.copyOfRange(pub, 32, 64)), q = ((ECFieldFp) p.getCurve().getField()).getP();
        // A made-up point that isn't on the curve could give my key away, so check first.
        if (x.compareTo(q) >= 0 || y.compareTo(q) >= 0 || !y.modPow(BigInteger.valueOf(2), q).equals(x.modPow(BigInteger.valueOf(3), q).add(p.getCurve().getA().multiply(x)).add(p.getCurve().getB()).mod(q))) throw new GeneralSecurityException("not a key");
        KeyAgreement a = KeyAgreement.getInstance("ECDH"); a.init(mine.getPrivate()); a.doPhase(KeyFactory.getInstance("EC").generatePublic(new ECPublicKeySpec(new ECPoint(x, y), p)), true); return hash(a.generateSecret());
    }
    static byte[] join(byte[]... a) { int n = 0; for (byte[] b : a) n += b.length; ByteBuffer r = ByteBuffer.allocate(n); for (byte[] b : a) r.put(b); return r.array(); }
    static byte[] hash(byte[]... a) throws GeneralSecurityException { return MessageDigest.getInstance("SHA-256").digest(join(a)); }
    static byte[] mac(byte[] k, byte[]... a) throws GeneralSecurityException { Mac m = Mac.getInstance("HmacSHA256"); m.init(new SecretKeySpec(k, "HmacSHA256")); return m.doFinal(join(a)); }
    static byte[] utf(String x) { return x.getBytes(StandardCharsets.UTF_8); }
    static String b64(byte[] b) { return Base64.getEncoder().encodeToString(b); }
    static byte[] un64(String x) { try { return Base64.getDecoder().decode(x); } catch (IllegalArgumentException e) { return new byte[0]; } }

    // --- talking
    private byte[] readBlock(int most) throws IOException { int n = in.readInt(); if (n <= 0 || n > most) throw new IOException("That isn't Sarathi."); byte[] b = new byte[n]; in.readFully(b); return b; }
    private void writeBlock(byte[] b) throws IOException { out.write(join(ByteBuffer.allocate(4).putInt(b.length).array(), b)); out.flush(); }
    JSONObject readPlain() throws IOException, JSONException { return new JSONObject(new String(readBlock(4096), StandardCharsets.UTF_8)); }
    void writePlain(JSONObject x) throws IOException { writeBlock(utf(x.toString())); }
    void agree(byte[] fixedKey, byte[] fresh, byte[] ephC, byte[] ephS, String idC, String idS, boolean client) throws GeneralSecurityException {
        byte[] k = hash(fixedKey, fresh, utf("sarathi1"), ephC, ephS, utf(idC), utf(idS)), ce = mac(k, utf("c enc")), cm = mac(k, utf("c mac")), se = mac(k, utf("s enc")), sm = mac(k, utf("s mac"));
        if (client) { o = ce; om = cm; i = se; im = sm; peer = idS; } else { o = se; om = sm; i = ce; im = cm; peer = idC; }
    }
    private static byte[] count(long n) { return ByteBuffer.allocate(8).putLong(n).array(); }
    private static byte[] aes(int mode, byte[] key, byte[] iv, byte[] d, int from) throws GeneralSecurityException { Cipher c = Cipher.getInstance("AES/CBC/PKCS5Padding"); c.init(mode, new SecretKeySpec(key, "AES"), new IvParameterSpec(iv)); return c.doFinal(d, from, d.length - from); }
    synchronized void send(JSONObject x) throws IOException { try { byte[] iv = new byte[16]; dice.nextBytes(iv); byte[] body = join(iv, aes(Cipher.ENCRYPT_MODE, o, iv, utf(x.toString()), 0)); writeBlock(join(body, mac(om, count(sent++), body))); } catch (GeneralSecurityException e) { throw new IOException(e); } }
    JSONObject receive() throws IOException, JSONException {
        byte[] b = readBlock(3000000); if (b.length < 64) throw new IOException("A message arrived damaged."); byte[] body = Arrays.copyOf(b, b.length - 32);
        try { if (!MessageDigest.isEqual(Arrays.copyOfRange(b, b.length - 32, b.length), mac(im, count(got), body))) throw new IOException("That device isn't in your account."); got++; return new JSONObject(new String(aes(Cipher.DECRYPT_MODE, i, Arrays.copyOf(body, 16), body, 16), StandardCharsets.UTF_8)); } catch (GeneralSecurityException e) { throw new IOException("A message arrived damaged."); }
    }
    /** Asks the other device something and waits. Null if the answer never comes. */
    JSONObject ask(JSONObject x, int seconds) {
        CompletableFuture<JSONObject> f = new CompletableFuture<>(); int id; synchronized (waiting) { if (closed) return null; id = next++; waiting.put(id, f); }
        try { x.put("id", id); send(x); return f.get(seconds, TimeUnit.SECONDS); } catch (Exception e) { return null; } finally { synchronized (waiting) { waiting.remove(id); } }
    }
    void answered(JSONObject x) { CompletableFuture<JSONObject> f; synchronized (waiting) { f = waiting.remove(x.optInt("re")); } if (f != null) f.complete(x); }
    void close() { List<CompletableFuture<JSONObject>> w; synchronized (waiting) { closed = true; w = new ArrayList<>(waiting.values()); waiting.clear(); } try { s.close(); } catch (IOException e) { } for (CompletableFuture<JSONObject> f : w) f.complete(null); }
}
