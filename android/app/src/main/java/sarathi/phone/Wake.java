package sarathi.phone;

import ai.onnxruntime.*;
import java.io.*;
import java.nio.FloatBuffer;
import java.util.*;

/** Knows "Hey Sarathi" when it hears it. The same three small models, and the same steps, as Wake in app/Speech.swift. Nothing is written down or sent. */
class Wake {
    private final OrtEnvironment env = OrtEnvironment.getEnvironment(); private final OrtSession mel, sound, name; private float[] wait, frames, heard; private int held, have, high, since; float top;
    interface Files { InputStream open(String name) throws IOException; }
    Wake(Files c) throws IOException, OrtException { OrtSession.SessionOptions o = new OrtSession.SessionOptions(); o.setIntraOpNumThreads(1); o.setInterOpNumThreads(1); mel = open(c, "melspectrogram.onnx", o); sound = open(c, "embedding_model.onnx", o); name = open(c, "sarathi.onnx", o); reset(); }
    private OrtSession open(Files c, String f, OrtSession.SessionOptions o) throws IOException, OrtException { try (InputStream s = c.open(f)) { ByteArrayOutputStream b = new ByteArrayOutputStream(); byte[] x = new byte[65536]; int n; while ((n = s.read(x)) > 0) b.write(x, 0, n); return env.createSession(b.toByteArray(), o); } }
    void reset() { wait = new float[32000]; held = 480; frames = new float[76 * 32]; Arrays.fill(frames, 2); heard = new float[1440]; have = 0; high = 0; since = 99; top = 0; }
    private float[] run(OrtSession s, String in, float[] x, long[] shape, String out, int n) throws OrtException { try (OnnxTensor t = OnnxTensor.createTensor(env, FloatBuffer.wrap(x), shape); OrtSession.Result r = s.run(Collections.singletonMap(in, t), Collections.singleton(out))) { float[] y = new float[n]; ((OnnxTensor) r.get(0)).getFloatBuffer().get(y); return y; } }
    /** Takes 16 kHz sound. True when the name was just said. */
    boolean add(short[] x, int n) throws OrtException {
        for (int k = 0; k < n && held < wait.length; k++) wait[held++] = x[k]; boolean called = false;
        while (held >= 1760) {
            float[] a = Arrays.copyOf(wait, 1760); System.arraycopy(wait, 1280, wait, 0, held - 1280); held -= 1280; float[] m = run(mel, "input", a, new long[]{1, 1760}, "output", 256); System.arraycopy(frames, 256, frames, 0, frames.length - 256); for (int k = 0; k < 256; k++) frames[frames.length - 256 + k] = m[k] / 10 + 2;
            float[] e = run(sound, "input_1", frames, new long[]{1, 76, 32, 1}, "conv2d_19", 96); System.arraycopy(heard, 96, heard, 0, 1344); System.arraycopy(e, 0, heard, 1344, 96); since++; if (++have < 15) continue;
            float[] p = run(name, "x", heard, new long[]{1, 15, 96}, "p", 2); top = Math.max(p[0], p[1] - .3f); high = top > .5f ? high + 1 : 0; if (high == 2 && since > 12) { since = 0; called = true; }
        }
        return called;
    }
}
