// Talks to the voice engine (sherpa-onnx) and to ONNX Runtime, which are opened only once you've downloaded the voice.
// The structs below are copied, without their comments, from sherpa-onnx v2.0.4's c-api.h (Apache License 2.0, https://github.com/k2-fsa/sherpa-onnx).
#pragma once
#include <stdint.h>
typedef struct SoTtsVitsModelConfig { const char *model; const char *lexicon; const char *tokens; const char *data_dir; float noise_scale; float noise_scale_w; float length_scale; const char *dict_dir; } SoTtsVitsModelConfig;
typedef struct SoTtsMatchaModelConfig { const char *acoustic_model; const char *vocoder; const char *lexicon; const char *tokens; const char *data_dir; float noise_scale; float length_scale; const char *dict_dir; } SoTtsMatchaModelConfig;
typedef struct SoTtsKokoroModelConfig { const char *model; const char *voices; const char *tokens; const char *data_dir; float length_scale; const char *dict_dir; const char *lexicon; const char *lang; } SoTtsKokoroModelConfig;
typedef struct SoTtsKittenModelConfig { const char *model; const char *voices; const char *tokens; const char *data_dir; float length_scale; const char *lexicon; } SoTtsKittenModelConfig;
typedef struct SoTtsZipvoiceModelConfig { const char *tokens; const char *encoder; const char *decoder; const char *vocoder; const char *data_dir; const char *lexicon; float feat_scale; float t_shift; float target_rms; float guidance_scale; } SoTtsZipvoiceModelConfig;
typedef struct SoTtsPocketModelConfig { const char *lm_flow; const char *lm_main; const char *encoder; const char *decoder; const char *text_conditioner; const char *vocab_json; const char *token_scores_json; int32_t voice_embedding_cache_capacity; } SoTtsPocketModelConfig;
typedef struct SoTtsSupertonicModelConfig { const char *duration_predictor; const char *text_encoder; const char *vector_estimator; const char *vocoder; const char *tts_json; const char *unicode_indexer; const char *voice_style; } SoTtsSupertonicModelConfig;
typedef struct SoTtsModelConfig { SoTtsVitsModelConfig vits; int32_t num_threads; int32_t debug; const char *provider; SoTtsMatchaModelConfig matcha; SoTtsKokoroModelConfig kokoro; SoTtsKittenModelConfig kitten; SoTtsZipvoiceModelConfig zipvoice; SoTtsPocketModelConfig pocket; SoTtsSupertonicModelConfig supertonic; } SoTtsModelConfig;
typedef struct SoTtsConfig { SoTtsModelConfig model; const char *rule_fsts; int32_t max_num_sentences; const char *rule_fars; float silence_scale; } SoTtsConfig;
typedef struct SoGeneratedAudio { const float *samples; int32_t n; int32_t sample_rate; } SoGeneratedAudio;
typedef struct SoGenerationConfig { float silence_scale; float speed; int32_t sid; const float *reference_audio; int32_t reference_audio_len; int32_t reference_sample_rate; const char *reference_text; int32_t num_steps; const char *extra; const int32_t *phoneme_codepoints; const int32_t *phoneme_codepoints_lens; int32_t phoneme_codepoints_num_sentences; const char *const *tokens; const int32_t *tokens_lens; int32_t tokens_num_sentences; } SoGenerationConfig;

/// The functions are explained in voice.c.
int voice_libs(const char *ort, const char *so);
const void *voice_open(const char *dir);
void voice_close(const void *v);
const SoGeneratedAudio *voice_make(const void *v, const char *text, int who, float speed, const char *extra);
void voice_free(const SoGeneratedAudio *a);
void *ort_open(const char *path);
int ort_run(void *s, const char *in, float *x, const int64_t *shape, int dims, const char *out, float *y, int n);
typedef struct SoWhoConfig { const char *model; int32_t num_threads; int32_t debug; const char *provider; } SoWhoConfig;
const void *who_open(const char *model);
void who_close(const void *w);
int who_size(const void *w);
int who_print(const void *w, const float *x, int n, float *out);
