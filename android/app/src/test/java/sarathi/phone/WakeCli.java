package sarathi.phone;

import java.io.*;

/** WakeCli MODELS a.wav b.wav: which 16 kHz sound files have the name in them. Needs onnxruntime for Java. */
public class WakeCli {
    public static void main(String[] a) throws Exception {
        Wake w = new Wake(n -> new FileInputStream(new File(a[0], n))); for (int k = 1; k < a.length; k++) { byte[] b = java.nio.file.Files.readAllBytes(new File(a[k]).toPath()); w.reset(); short[] x = new short[32000 + (b.length - 44) / 2 + 8000]; java.nio.ByteBuffer.wrap(b, 44, (b.length - 44) / 2 * 2).order(java.nio.ByteOrder.LITTLE_ENDIAN).asShortBuffer().get(x, 32000, (b.length - 44) / 2); java.util.Random r = new java.util.Random(1); for (int n = 0; n < x.length; n++) x[n] += (short) (r.nextInt(7) - 3); boolean woke = false; float top = 0; for (int n = 0; n < x.length; n += 1280) { woke |= w.add(java.util.Arrays.copyOfRange(x, n, Math.min(x.length, n + 1280)), Math.min(1280, x.length - n)); top = Math.max(top, w.top); } System.out.printf("%s %s %.2f%n", new File(a[k]).getName(), woke ? "WOKE" : "-", top); }
    }
}
