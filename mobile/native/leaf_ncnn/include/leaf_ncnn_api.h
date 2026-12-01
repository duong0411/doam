#pragma once

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32)
#define LEAF_API __declspec(dllexport)
#else
#define LEAF_API __attribute__((visibility("default")))
#endif

/** Load ncnn param/bin. Returns 0 on success. */
LEAF_API int leaf_ncnn_init(const char* param_path, const char* bin_path);

LEAF_API void leaf_ncnn_release(void);

/**
 * Classify leaf health from RGBA8888 frame.
 * out_scores: float[2] = {green, yellow} probabilities (softmax).
 * Returns winning class index (0=green, 1=yellow) or negative on error.
 */
LEAF_API int leaf_ncnn_classify(const unsigned char* rgba, int width, int height,
                                float* out_scores);

/** Expected input size (e.g. 224). */
LEAF_API int leaf_ncnn_input_size(void);

#ifdef __cplusplus
}
#endif
