#include "voice.h"
#include <dlfcn.h>
#include <stdlib.h>
#include <string.h>

// MARK: speaking
static const void *(*so_create)(const SoTtsConfig *);
static void (*so_destroy)(const void *);
static const SoGeneratedAudio *(*so_generate)(const void *, const char *, const SoGenerationConfig *, void *, void *);
static void (*so_free)(const SoGeneratedAudio *);
static void *ort_lib, *so_lib;

/// Opens the two libraries. Returns 0 when both are there.
int voice_libs(const char *ort, const char *so) {
    if (!ort_lib) ort_lib = dlopen(ort, RTLD_NOW | RTLD_GLOBAL);
    if (!ort_lib) return 1;
    if (so && !so_create) {
        void *l = dlopen(so, RTLD_NOW); if (!l) return 2; so_lib = l;
        *(void **)&so_destroy = dlsym(l, "SherpaOnnxDestroyOfflineTts"); *(void **)&so_generate = dlsym(l, "SherpaOnnxOfflineTtsGenerateWithConfig");
        *(void **)&so_free = dlsym(l, "SherpaOnnxDestroyOfflineTtsGeneratedAudio"); *(void **)&so_create = dlsym(l, "SherpaOnnxCreateOfflineTts");
        if (!so_create || !so_destroy || !so_generate || !so_free) { so_create = 0; return 3; }
    }
    return 0;
}
const void *voice_open(const char *dir) {
    char p[7][1200]; const char *f[7] = {"duration_predictor.int8.onnx", "text_encoder.int8.onnx", "vector_estimator.int8.onnx", "vocoder.int8.onnx", "tts.json", "unicode_indexer.bin", "voice.bin"};
    if (!so_create || strlen(dir) > 1100) return 0;
    for (int i = 0; i < 7; i++) { strcpy(p[i], dir); strcat(p[i], "/"); strcat(p[i], f[i]); }
    SoTtsConfig c; memset(&c, 0, sizeof c); c.model.num_threads = 2; c.model.provider = "cpu"; c.max_num_sentences = 1; c.silence_scale = 0.2f;
    SoTtsSupertonicModelConfig s = {p[0], p[1], p[2], p[3], p[4], p[5], p[6]}; c.model.supertonic = s;
    return so_create(&c);
}
void voice_close(const void *v) { if (v) so_destroy(v); }
/// Makes the sound for one sentence. Free it with voice_free.
const SoGeneratedAudio *voice_make(const void *v, const char *text, int who, float speed, const char *extra) {
    SoGenerationConfig g; memset(&g, 0, sizeof g); g.sid = who; g.speed = speed; g.silence_scale = 0.2f; g.num_steps = 8; g.extra = extra;
    return so_generate(v, text, &g, 0, 0);
}
void voice_free(const SoGeneratedAudio *a) { if (a) so_free(a); }

// MARK: whose voice it is
#define SO(ret, name, ...) ((ret (*)(__VA_ARGS__))dlsym(so_lib, "SherpaOnnx" name))
const void *who_open(const char *model) {
    if (!so_lib || !dlsym(so_lib, "SherpaOnnxCreateSpeakerEmbeddingExtractor")) return 0;
    SoWhoConfig c = {model, 1, 0, "cpu"}; return SO(const void *, "CreateSpeakerEmbeddingExtractor", const SoWhoConfig *)(&c);
}
void who_close(const void *w) { if (w) SO(void, "DestroySpeakerEmbeddingExtractor", const void *)(w); }
int who_size(const void *w) { return w ? SO(int32_t, "SpeakerEmbeddingExtractorDim", const void *)(w) : 0; }
/// Turns 16 kHz speech into a list of numbers that describes the voice. Returns 1 when it worked.
int who_print(const void *w, const float *x, int n, float *out) {
    if (!w) return 0; const void *s = SO(const void *, "SpeakerEmbeddingExtractorCreateStream", const void *)(w); const float *v = 0;
    SO(void, "OnlineStreamAcceptWaveform", const void *, int32_t, const float *, int32_t)(s, 16000, x, n); SO(void, "OnlineStreamInputFinished", const void *)(s);
    if (SO(int32_t, "SpeakerEmbeddingExtractorIsReady", const void *, const void *)(w, s)) v = SO(const float *, "SpeakerEmbeddingExtractorComputeEmbedding", const void *, const void *)(w, s);
    if (v) { memcpy(out, v, sizeof(float) * (size_t)who_size(w)); SO(void, "SpeakerEmbeddingExtractorDestroyEmbedding", const float *)(v); }
    SO(void, "DestroyOnlineStream", const void *)(s); return v != 0;
}

// MARK: small models, for hearing the name
// ONNX Runtime hands out one table of functions. The numbers are places in that table, which never change between versions.
typedef struct { const void *(*GetApi)(uint32_t); const char *(*GetVersionString)(void); } OrtBase;
static void *const *ort_api; static void *ort_env, *ort_mem;
#define ORT(i, ...) ((void *(*)(__VA_ARGS__))ort_api[i])
static inline int ort_bad(void *status) { if (!status) return 0; ((void (*)(void *))ort_api[93])(status); return 1; }
void *ort_open(const char *path) {
    if (!ort_api) {
        const OrtBase *(*get)(void); *(void **)&get = ort_lib ? dlsym(ort_lib, "OrtGetApiBase") : 0; if (!get) return 0;
        ort_api = (void *const *)get()->GetApi(17); if (!ort_api) return 0;
        if (ort_bad(ORT(3, int, const char *, void **)(3, "sarathi", &ort_env)) || ort_bad(ORT(69, int, int, void **)(1, 0, &ort_mem))) { ort_api = 0; return 0; }
    }
    void *o = 0, *s = 0; if (ort_bad(ORT(10, void **)(&o))) return 0;
    ort_bad(ORT(24, void *, int)(o, 1)); ort_bad(ORT(25, void *, int)(o, 1));
    if (ort_bad(ORT(7, void *, const char *, void *, void **)(ort_env, path, o, &s))) return 0;
    return s;
}
/// Runs a model with one input and one output. Returns 0 when it worked.
int ort_run(void *s, const char *in, float *x, const int64_t *shape, int dims, const char *out, float *y, int n) {
    size_t size = sizeof(float); for (int i = 0; i < dims; i++) size *= (size_t)shape[i];
    void *a = 0, *b = 0; float *p = 0; if (!s) return 1;
    if (ort_bad(ORT(49, void *, void *, size_t, const int64_t *, size_t, int, void **)(ort_mem, x, size, shape, (size_t)dims, 1, &a))) return 2;
    int bad = ort_bad(ORT(9, void *, void *, const char *const *, void *const *, size_t, const char *const *, size_t, void **)(s, 0, &in, &a, 1, &out, 1, &b))
        || ort_bad(ORT(51, void *, float **)(b, &p));
    if (!bad) memcpy(y, p, sizeof(float) * (size_t)n);
    if (b) ((void (*)(void *))ort_api[96])(b);
    ((void (*)(void *))ort_api[96])(a); return bad ? 3 : 0;
}
