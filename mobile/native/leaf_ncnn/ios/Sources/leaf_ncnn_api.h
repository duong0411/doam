#pragma once

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32)
#define LEAF_API __declspec(dllexport)
#else
#define LEAF_API __attribute__((visibility("default")))
#endif

LEAF_API int leaf_ncnn_init(const char* param_path, const char* bin_path);
LEAF_API void leaf_ncnn_release(void);
LEAF_API int leaf_ncnn_classify(const unsigned char* rgba, int width, int height,
                                float* out_scores);
LEAF_API int leaf_ncnn_input_size(void);

#ifdef __cplusplus
}
#endif
