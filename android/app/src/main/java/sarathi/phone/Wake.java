package sarathi.phone;

import ai.onnxruntime.*;
import java.io.*;
import java.nio.FloatBuffer;
import java.util.*;

/** Knows "Hey Sarathi" when it hears it. The same three small models, and the same steps, as Wake in app/Speech.swift. Nothing is written down or sent. */
class Wake {
    private final OrtEnvironment env = OrtEnvironment.getEnvironment(); private final OrtSession mel, sound, name; private float[] wait, frames, heard; private int have, high, since; float top;
    /** How sure it has to be, and for how many looks in a row. "Sarathi" alone is off (2 is never reached): two hours of other people talking woke it 19 times with it on, and 3 times like this. */
    static float HEY = .95f, ALONE = 2, GATE = 2.5f; static int NEED = 3;
    interface Files { InputStream open(String name) throws IOException; }
    Wake(Files c) throws IOException, OrtException { OrtSession.SessionOptions o = new OrtSession.SessionOptions(); o.setIntraOpNumThreads(1); o.setInterOpNumThreads(1); mel = open(c, "melspectrogram.onnx", o); sound = open(c, "embedding_model.onnx", o); name = open(c, "sarathi.onnx", o); reset(); }
    private OrtSession open(Files c, String f, OrtSession.SessionOptions o) throws IOException, OrtException { try (InputStream s = c.open(f)) { ByteArrayOutputStream b = new ByteArrayOutputStream(); byte[] x = new byte[65536]; int n; while ((n = s.read(x)) > 0) b.write(x, 0, n); return env.createSession(b.toByteArray(), o); } }
    void reset() { wait = new float[480]; got = 0; loud = 0; hush = 60; before.clear(); frames = new float[76 * 32]; Arrays.fill(frames, 2); heard = new float[1440]; have = 0; high = 0; since = 99; top = 0; }
    private float[] run(OrtSession s, String in, float[] x, long[] shape, String out, int n) throws OrtException { try (OnnxTensor t = OnnxTensor.createTensor(env, FloatBuffer.wrap(x), shape); OrtSession.Result r = s.run(Collections.singletonMap(in, t), Collections.singleton(out))) { float[] y = new float[n]; ((OnnxTensor) r.get(0)).getFloatBuffer().get(y); return y; } }
    /** Takes 16 kHz sound. True when the name was just said. */
    boolean add(short[] x, int n) throws OrtException {
        boolean called = false; for (int k = 0; k < n; k++) { piece[got++] = x[k]; if (got == STEP) { got = 0; called |= hear(piece.clone()); } } return called;
    }
    static final int STEP = 1280; private final float[] piece = new float[STEP]; private int got, loud; private float hush = 60; private final ArrayDeque<float[]> before = new ArrayDeque<>(); long ran, skipped;
    /** A quiet room costs almost nothing: the models rest, and the last second or two is kept so the start of your words isn't lost. */
    private boolean hear(float[] b) throws OrtException {
        double t = 0; for (float v : b) t += v * v; float r = (float) Math.sqrt(t / b.length), up = hush * 1.01f + .05f; hush = r < up ? Math.min(up, Math.max(r, 8)) : up; loud = r > Math.max(hush * GATE, 40) ? 13 : loud - 1;
        if (loud <= 0) { loud = 0; before.add(b); if (before.size() > 22) before.poll(); have = 0; high = 0; skipped++; return false; }
        while (!before.isEmpty()) step(before.poll()); return step(b);
    }
    private boolean step(float[] b) throws OrtException {
        ran++; float[] a = new float[1760]; System.arraycopy(wait, 0, a, 0, 480); System.arraycopy(b, 0, a, 480, STEP); System.arraycopy(b, STEP - 480, wait, 0, 480);
        float[] m = run(mel, "input", a, new long[]{1, 1760}, "output", 256); System.arraycopy(frames, 256, frames, 0, frames.length - 256); for (int k = 0; k < 256; k++) frames[frames.length - 256 + k] = m[k] / 10 + 2;
        float[] e = run(sound, "input_1", frames, new long[]{1, 76, 32, 1}, "conv2d_19", 96); System.arraycopy(heard, 96, heard, 0, 1344); System.arraycopy(e, 0, heard, 1344, 96); since++; if (++have < 15) return false;
        float[] p = run(name, "x", heard, new long[]{1, 15, 96}, "p", 2); top = Math.max(top, p[0]); high = p[0] > HEY || p[1] > ALONE ? high + 1 : 0; if (high != NEED || since <= 12) return false; since = 0; return true;
    }
}
