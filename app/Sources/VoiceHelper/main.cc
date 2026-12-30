// KeyDoVoice: the small program that speaks for KeyDo. It runs next to the app, loads the speech model once and waits for sentences.
//   KeyDoVoice <folder with the model>
// One line in:   voice <tab> steps <tab> speed <tab> language <tab> text
// Back:          "ok <bytes>\n" and then that many bytes of 16-bit sound at 44100 Hz, or "no <reason>\n"
// It reads only the model folder, opens no network connection and ends when KeyDo closes its input.
#include <onnxruntime_cxx_api.h>
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <iostream>
#include <memory>
#include <random>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

using std::string;
using std::vector;

static vector<char> bytes(const string &path) {
  std::ifstream file(path, std::ios::binary);
  if (!file) throw std::runtime_error("missing " + path.substr(path.find_last_of('/') + 1));
  return vector<char>((std::istreambuf_iterator<char>(file)), std::istreambuf_iterator<char>());
}

static vector<uint32_t> letters(const string &text) {
  vector<uint32_t> out;
  for (size_t i = 0; i < text.size();) {
    unsigned char c = text[i];
    int more = c < 0x80 ? 0 : c >> 5 == 6 ? 1 : c >> 4 == 14 ? 2 : c >> 3 == 30 ? 3 : 0;
    uint32_t point = more == 0 ? c : c & (0x3F >> more);
    for (int k = 1; k <= more && i + k < text.size(); k++) point = point << 6 | (text[i + k] & 0x3F);
    out.push_back(point);
    i += more + 1;
  }
  return out;
}

class Voice {
 public:
  explicit Voice(const string &folder) : env(ORT_LOGGING_LEVEL_ERROR, "KeyDoVoice"), memory(Ort::MemoryInfo::CreateCpu(OrtArenaAllocator, OrtMemTypeDefault)) {
    Ort::SessionOptions options;
    // The fast cores only. More threads than that make it slower.
    options.SetIntraOpNumThreads(std::max(1u, std::min(4u, std::thread::hardware_concurrency() / 2)));
    options.SetGraphOptimizationLevel(GraphOptimizationLevel::ORT_ENABLE_ALL);
    auto open = [&](const char *name) { return std::make_unique<Ort::Session>(env, (folder + "/" + name + ".int8.onnx").c_str(), options); };
    length = open("duration_predictor");
    meaning = open("text_encoder");
    estimate = open("vector_estimator");
    vocoder = open("vocoder");
    auto styles = bytes(folder + "/voice.bin");
    if (styles.size() < 48) throw std::runtime_error("voice.bin is broken");
    memcpy(dims, styles.data(), 48);
    all.resize((styles.size() - 48) / 4);
    memcpy(all.data(), styles.data() + 48, all.size() * 4);
    auto raw = bytes(folder + "/unicode_indexer.bin");
    index.resize(raw.size() / 4);
    memcpy(index.data(), raw.data(), index.size() * 4);
    if (dims[0] < 1 || dims[0] > 64 || all.size() < size_t(dims[0] * (dims[1] * dims[2] + dims[4] * dims[5]))) throw std::runtime_error("voice.bin is broken");
  }

  vector<int16_t> say(int voice, int steps, float speed, const string &language, const string &text) {
    voice = std::max(0, std::min<int>(voice, dims[0] - 1));
    steps = std::max(1, std::min(steps, 12));
    speed = std::max(0.6f, std::min(speed, 1.8f));
    vector<int64_t> ids;
    for (uint32_t point : letters("<" + language + ">" + text + "</" + language + ">")) if (point < index.size() && index[point] >= 0) ids.push_back(index[point]);
    const int64_t n = ids.size();
    vector<float> mask(n, 1.f);
    const int64_t big = dims[1] * dims[2], small = dims[4] * dims[5];
    const int64_t idShape[] = {1, n}, maskShape[] = {1, 1, n}, toneShape[] = {1, dims[1], dims[2]}, paceShape[] = {1, dims[4], dims[5]}, one[] = {1};
    float *tone = all.data() + voice * big, *pace = all.data() + dims[0] * big + voice * small;
    auto wave = [&](float *data, size_t count, const int64_t *shape, size_t rank) { return Ort::Value::CreateTensor<float>(memory, data, count, shape, rank); };
    auto words = [&] { return Ort::Value::CreateTensor<int64_t>(memory, ids.data(), ids.size(), idShape, 2); };

    Ort::Value first[] = {words(), wave(pace, small, paceShape, 3), wave(mask.data(), n, maskShape, 3)};
    float seconds = run(*length, {"text_ids", "style_dp", "text_mask"}, first, "duration")[0].GetTensorData<float>()[0] / speed;
    if (!(seconds > 0.05f) || seconds > 60.f) throw std::runtime_error("this sentence is too long");
    Ort::Value second[] = {words(), wave(tone, big, toneShape, 3), wave(mask.data(), n, maskShape, 3)};
    auto said = run(*meaning, {"text_ids", "style_ttl", "text_mask"}, second, "text_emb");
    auto saidShape = said[0].GetTensorTypeAndShapeInfo().GetShape();
    size_t saidCount = said[0].GetTensorTypeAndShapeInfo().GetElementCount();

    const int64_t chunk = 512 * 6, longest = std::max<int64_t>(1, std::ceil(seconds * 44100 / chunk));
    vector<float> sound(144 * longest), open(longest, 1.f);
    std::normal_distribution<float> noise;
    for (float &x : sound) x = noise(random);
    const int64_t soundShape[] = {1, 144, longest}, openShape[] = {1, 1, longest};
    float total = steps;
    for (int i = 0; i < steps; i++) {
      float now = i;
      Ort::Value next[] = {wave(sound.data(), sound.size(), soundShape, 3), wave(said[0].GetTensorMutableData<float>(), saidCount, saidShape.data(), saidShape.size()), wave(tone, big, toneShape, 3),
                           wave(open.data(), longest, openShape, 3), wave(mask.data(), n, maskShape, 3), wave(&now, 1, one, 1), wave(&total, 1, one, 1)};
      auto out = run(*estimate, {"noisy_latent", "text_emb", "style_ttl", "latent_mask", "text_mask", "current_step", "total_step"}, next, "denoised_latent");
      std::copy_n(out[0].GetTensorData<float>(), sound.size(), sound.begin());
    }
    Ort::Value last[] = {wave(sound.data(), sound.size(), soundShape, 3)};
    auto made = run(*vocoder, {"latent"}, last, "wav_tts");
    const float *raw = made[0].GetTensorData<float>();
    size_t count = std::min<size_t>(made[0].GetTensorTypeAndShapeInfo().GetElementCount(), seconds * 44100);
    // The same loudness for every voice, and no click at the ends.
    float top = 0.01f;
    for (size_t i = 0; i < count; i++) top = std::max(top, std::fabs(raw[i]));
    float lift = std::min(3.f, 0.82f / top);
    vector<int16_t> pcm(count);
    for (size_t i = 0; i < count; i++) pcm[i] = std::max(-1.f, std::min(1.f, raw[i] * lift * std::min({1.f, i / 300.f, (count - i) / 300.f}))) * 32767;
    return pcm;
  }

 private:
  template <size_t N> vector<Ort::Value> run(Ort::Session &session, const char *const (&names)[N], Ort::Value (&in)[N], const char *out) {
    return session.Run(Ort::RunOptions{nullptr}, names, in, N, &out, 1);
  }
  Ort::Env env;
  Ort::MemoryInfo memory;
  std::unique_ptr<Ort::Session> length, meaning, estimate, vocoder;
  int64_t dims[6];
  vector<float> all;
  vector<int32_t> index;
  std::mt19937 random{std::random_device{}()};
};

int main(int count, char **words) {
  if (count < 2) return 2;
  std::unique_ptr<Voice> voice;
  try { voice = std::make_unique<Voice>(words[1]); } catch (const std::exception &problem) { std::cout << "no " << problem.what() << std::endl; return 1; }
  std::cout << "ready" << std::endl;
  string line;
  while (std::getline(std::cin, line)) {
    try {
      std::istringstream parts(line);
      string who, steps, speed, language, text;
      std::getline(parts, who, '\t'); std::getline(parts, steps, '\t'); std::getline(parts, speed, '\t'); std::getline(parts, language, '\t'); std::getline(parts, text);
      if (text.empty()) throw std::runtime_error("nothing to say");
      auto pcm = voice->say(std::stoi(who), std::stoi(steps), std::stof(speed), language, text);
      std::cout << "ok " << pcm.size() * 2 << "\n";
      std::cout.write(reinterpret_cast<const char *>(pcm.data()), pcm.size() * 2);
      std::cout.flush();
    } catch (const std::exception &problem) {
      string why = problem.what();
      std::replace(why.begin(), why.end(), '\n', ' ');
      std::cout << "no " << why << std::endl;
    }
  }
}
