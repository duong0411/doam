#include "leaf_ncnn_api.h"

#include <algorithm>
#include <cmath>
#include <mutex>
#include <vector>

#include <ncnn/net.h>

namespace {

std::mutex g_mu;
ncnn::Net* g_net = nullptr;
int g_input_size = 224;

const float kMean[3] = {0.485f * 255.f, 0.456f * 255.f, 0.406f * 255.f};
const float kNorm[3] = {1.f / (0.229f * 255.f), 1.f / (0.224f * 255.f),
                        1.f / (0.225f * 255.f)};

// Healthy class indices in PlantVillage-38 (Daksh159 / common ordering)
const int kHealthyIdx[] = {3, 4, 6, 10, 14, 17, 19, 22, 23, 24, 27, 37};
const int kHealthyCount = sizeof(kHealthyIdx) / sizeof(kHealthyIdx[0]);

void softmax_inplace(std::vector<float>& v) {
  if (v.empty()) return;
  float m = *std::max_element(v.begin(), v.end());
  double sum = 0.0;
  for (float& x : v) {
    x = std::exp(x - m);
    sum += x;
  }
  if (sum <= 0) return;
  for (float& x : v) x = static_cast<float>(x / sum);
}

}  // namespace

extern "C" int leaf_ncnn_init(const char* param_path, const char* bin_path) {
  std::lock_guard<std::mutex> lock(g_mu);
  leaf_ncnn_release();
  if (!param_path || !bin_path) return -1;
  g_net = new ncnn::Net();
  g_net->opt.use_vulkan_compute = false;
  g_net->opt.num_threads = 2;
  if (g_net->load_param(param_path) != 0) {
    delete g_net;
    g_net = nullptr;
    return -2;
  }
  if (g_net->load_model(bin_path) != 0) {
    delete g_net;
    g_net = nullptr;
    return -3;
  }
  return 0;
}

extern "C" void leaf_ncnn_release(void) {
  if (g_net) {
    delete g_net;
    g_net = nullptr;
  }
}

extern "C" int leaf_ncnn_input_size(void) { return g_input_size; }

extern "C" int leaf_ncnn_classify(const unsigned char* rgba, int width,
                                  int height, float* out_scores) {
  std::lock_guard<std::mutex> lock(g_mu);
  if (!g_net || !rgba || width <= 0 || height <= 0 || !out_scores) return -1;

  ncnn::Mat in = ncnn::Mat::from_pixels_resize(
      rgba, ncnn::Mat::PIXEL_RGBA2RGB, width, height, g_input_size,
      g_input_size);
  in.substract_mean_normalize(kMean, kNorm);

  ncnn::Extractor ex = g_net->create_extractor();
  if (ex.input("input", in) != 0) {
    // Some converters rename the input blob.
    const std::vector<int>& in_indexes = g_net->input_indexes();
    if (in_indexes.empty() || ex.input(in_indexes[0], in) != 0) return -4;
  }

  ncnn::Mat out;
  if (ex.extract("logits", out) != 0) {
    const std::vector<int>& out_indexes = g_net->output_indexes();
    if (out_indexes.empty() || ex.extract(out_indexes[0], out) != 0) return -5;
  }
  if (out.w <= 0) return -5;

  std::vector<float> logits(static_cast<size_t>(out.w));
  for (int i = 0; i < out.w; ++i) logits[static_cast<size_t>(i)] = out[i];
  softmax_inplace(logits);

  float green = 0.f;
  float yellow = 0.f;
  if (static_cast<int>(logits.size()) >= 38) {
    std::vector<char> is_h(logits.size(), 0);
    for (int i = 0; i < kHealthyCount; ++i) {
      int idx = kHealthyIdx[i];
      if (idx >= 0 && idx < static_cast<int>(logits.size())) {
        is_h[static_cast<size_t>(idx)] = 1;
      }
    }
    for (size_t i = 0; i < logits.size(); ++i) {
      if (is_h[i])
        green += logits[i];
      else
        yellow += logits[i];
    }
  } else if (logits.size() >= 2) {
    green = logits[0];
    yellow = logits[1];
  } else {
    return -6;
  }

  const float sum = green + yellow;
  if (sum > 0.f) {
    green /= sum;
    yellow /= sum;
  }
  out_scores[0] = green;
  out_scores[1] = yellow;
  return green >= yellow ? 0 : 1;
}
