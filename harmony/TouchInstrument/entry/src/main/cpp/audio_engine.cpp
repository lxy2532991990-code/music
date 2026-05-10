#define TSF_IMPLEMENTATION
#include "third_party/tsf.h"

#include "audio_engine.h"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstring>

namespace {

constexpr float kGlobalGainDb = -6.0f;
constexpr float kSoftLimitThreshold = 0.82f;
constexpr float kSoftLimitCeiling = 0.98f;

inline float softLimitSample(float sample) {
    const float absSample = sample < 0.0f ? -sample : sample;
    if (absSample <= kSoftLimitThreshold) return sample;

    const float knee = 1.0f - kSoftLimitThreshold;
    const float over = absSample - kSoftLimitThreshold;
    const float shaped = kSoftLimitThreshold + over / (1.0f + over / knee);
    const float limited = std::min(shaped, kSoftLimitCeiling);
    return sample < 0.0f ? -limited : limited;
}

void softLimitBuffer(float* output, int32_t numFrames, int channelCount) {
    const size_t sampleCount = static_cast<size_t>(numFrames) * static_cast<size_t>(channelCount);
    for (size_t i = 0; i < sampleCount; ++i) {
        output[i] = softLimitSample(output[i]);
    }
}

}  // namespace

namespace touchinstrument {

AudioEngine::AudioEngine() = default;

AudioEngine::~AudioEngine() {
    release();
}

bool AudioEngine::start() {
    std::lock_guard<std::mutex> lock(controlMutex_);
    return startLocked();
}

bool AudioEngine::startLocked() {
    if (renderer_ != nullptr) return true;

    OH_AudioStreamBuilder* builder = nullptr;
    if (OH_AudioStreamBuilder_Create(&builder, AUDIOSTREAM_TYPE_RENDERER) != AUDIOSTREAM_SUCCESS ||
        builder == nullptr) {
        return false;
    }

    builder_ = builder;
    OH_AudioStreamBuilder_SetSamplingRate(builder_, sampleRate_);
    OH_AudioStreamBuilder_SetChannelCount(builder_, channelCount_);
    OH_AudioStreamBuilder_SetSampleFormat(builder_, AUDIOSTREAM_SAMPLE_F32LE);
    OH_AudioStreamBuilder_SetEncodingType(builder_, AUDIOSTREAM_ENCODING_TYPE_RAW);
    OH_AudioStreamBuilder_SetRendererInfo(builder_, AUDIOSTREAM_USAGE_MUSIC);
    // FAST mode is safe again now that the audio callback only memcpy's from a ring
    // buffer pre-filled by a dedicated render thread — TSF rendering can no longer
    // miss the callback deadline and trigger underrun zip noise.
    OH_AudioStreamBuilder_SetLatencyMode(builder_, AUDIOSTREAM_LATENCY_MODE_FAST);
    OH_AudioStreamBuilder_SetFrameSizeInCallback(builder_, 48);
    OH_AudioStreamBuilder_SetRendererWriteDataCallback(builder_, &AudioEngine::onWriteData, this);

    if (OH_AudioStreamBuilder_GenerateRenderer(builder_, &renderer_) != AUDIOSTREAM_SUCCESS ||
        renderer_ == nullptr) {
        OH_AudioStreamBuilder_Destroy(builder_);
        builder_ = nullptr;
        return false;
    }

    int32_t actualRate = 0;
    if (OH_AudioRenderer_GetSamplingRate(renderer_, &actualRate) == AUDIOSTREAM_SUCCESS &&
        actualRate > 0) {
        sampleRate_ = actualRate;
    }
    int32_t actualChannels = 0;
    if (OH_AudioRenderer_GetChannelCount(renderer_, &actualChannels) == AUDIOSTREAM_SUCCESS &&
        actualChannels > 0) {
        channelCount_ = actualChannels;
    }

    ringHead_.store(0, std::memory_order_relaxed);
    ringTail_.store(0, std::memory_order_relaxed);
    renderThreadRunning_.store(true, std::memory_order_release);
    renderThread_ = std::thread(&AudioEngine::renderThreadFunc, this);

    if (OH_AudioRenderer_Start(renderer_) != AUDIOSTREAM_SUCCESS) {
        renderThreadRunning_.store(false, std::memory_order_release);
        if (renderThread_.joinable()) renderThread_.join();
        OH_AudioRenderer_Release(renderer_);
        renderer_ = nullptr;
        OH_AudioStreamBuilder_Destroy(builder_);
        builder_ = nullptr;
        return false;
    }

    return true;
}

bool AudioEngine::loadSoundFont(const uint8_t* data, size_t length) {
    std::lock_guard<std::mutex> lock(controlMutex_);
    if ((renderer_ == nullptr && !startLocked()) || data == nullptr || length == 0) {
        return false;
    }

    tsf* handle = tsf_load_memory(data, static_cast<int>(length));
    if (!handle) {
        return false;
    }

    tsf_set_output(handle, TSF_STEREO_INTERLEAVED, sampleRate_, kGlobalGainDb);
    tsf_set_max_voices(handle, kMaxVoices);

    int idx = tsf_get_presetindex(handle, 0, 0);
    if (idx < 0) idx = 0;
    presetIndex_ = idx;
    tsf_channel_set_presetindex(handle, 0, presetIndex_);

    tsf* old = tsfHandle_.exchange(handle, std::memory_order_acq_rel);
    if (old) {
        tsf_close(old);
    }
    return true;
}

void AudioEngine::enqueue(const Event& event) {
    const size_t head = queueHead_.load(std::memory_order_relaxed);
    const size_t next = (head + 1) & kQueueMask;
    if (next == queueTail_.load(std::memory_order_acquire)) return;
    queue_[head] = event;
    queueHead_.store(next, std::memory_order_release);
}

void AudioEngine::noteOn(int midiNote, float velocity) {
    const float clampedVel = std::clamp(velocity, 0.0f, 1.0f);
    enqueue({EventKind::NoteOn, static_cast<int16_t>(midiNote), 0, 0, clampedVel});
}

void AudioEngine::setInstrument(int bank, int program) {
    enqueue({
        EventKind::SetInstrument,
        0,
        static_cast<int16_t>(bank),
        static_cast<int16_t>(program),
        0.0f,
    });
}

void AudioEngine::noteOff(int midiNote) {
    enqueue({EventKind::NoteOff, static_cast<int16_t>(midiNote), 0, 0, 0.0f});
}

void AudioEngine::stopAll() {
    enqueue({EventKind::NoteOffAll, 0, 0, 0, 0.0f});
}

void AudioEngine::release() {
    std::lock_guard<std::mutex> lock(controlMutex_);
    if (renderer_) {
        OH_AudioRenderer_Stop(renderer_);
        OH_AudioRenderer_Flush(renderer_);
        OH_AudioRenderer_Release(renderer_);
        renderer_ = nullptr;
    }

    // Audio callback is no longer firing — safe to stop the producer and reclaim TSF.
    if (renderThread_.joinable()) {
        renderThreadRunning_.store(false, std::memory_order_release);
        renderThread_.join();
    }

    if (builder_) {
        OH_AudioStreamBuilder_Destroy(builder_);
        builder_ = nullptr;
    }

    tsf* old = tsfHandle_.exchange(nullptr, std::memory_order_acq_rel);
    if (old) tsf_close(old);
    queueHead_.store(0, std::memory_order_relaxed);
    queueTail_.store(0, std::memory_order_relaxed);
    ringHead_.store(0, std::memory_order_relaxed);
    ringTail_.store(0, std::memory_order_relaxed);
}

void AudioEngine::drainEvents(tsf* handle) {
    size_t tail = queueTail_.load(std::memory_order_relaxed);
    const size_t head = queueHead_.load(std::memory_order_acquire);
    while (tail != head) {
        const Event& e = queue_[tail];
        switch (e.kind) {
            case EventKind::NoteOn:
                stealQuietestVoiceIfNeeded(handle);
                tsf_channel_note_on(handle, 0, e.midi, e.velocity);
                break;
            case EventKind::NoteOff:
                tsf_channel_note_off(handle, 0, e.midi);
                break;
            case EventKind::NoteOffAll:
                tsf_note_off_all(handle);
                break;
            case EventKind::SetInstrument:
                if (tsf_channel_set_bank_preset(handle, 0, static_cast<int>(e.bank), static_cast<int>(e.program))) {
                    presetIndex_ = tsf_channel_get_preset_index(handle, 0);
                }
                break;
        }
        tail = (tail + 1) & kQueueMask;
    }
    queueTail_.store(tail, std::memory_order_release);
}

void AudioEngine::stealQuietestVoiceIfNeeded(tsf* handle) {
    const int stealThreshold = kMaxVoices - kStealHeadroom;
    int activeCount = 0;
    tsf_voice* victim = nullptr;
    float victimLevel = 1e9f;
    unsigned int victimPlayIndex = ~0u;

    for (int i = 0; i < handle->voiceNum; ++i) {
        tsf_voice& v = handle->voices[i];
        if (v.playingPreset == -1) continue;
        ++activeCount;

        const float level = v.ampenv.level;
        const bool quieter = level < victimLevel;
        const bool sameAndOlder =
            !quieter && level <= victimLevel + 1e-4f && v.playIndex < victimPlayIndex;
        if (quieter || sameAndOlder) {
            victim = &v;
            victimLevel = level;
            victimPlayIndex = v.playIndex;
        }
    }

    if (activeCount < stealThreshold || victim == nullptr) return;
    tsf_voice_endquick(handle, victim);
}

OH_AudioData_Callback_Result AudioEngine::onWriteData(OH_AudioRenderer* renderer,
                                                      void* userData,
                                                      void* audioData,
                                                      int32_t audioDataSize) {
    if (userData == nullptr || audioData == nullptr || audioDataSize <= 0) {
        return AUDIO_DATA_CALLBACK_RESULT_INVALID;
    }

    auto* engine = static_cast<AudioEngine*>(userData);
    engine->render(static_cast<float*>(audioData), audioDataSize);
    return AUDIO_DATA_CALLBACK_RESULT_VALID;
}

void AudioEngine::render(float* output, int32_t byteCount) {
    const int32_t numFrames =
        byteCount / (static_cast<int32_t>(sizeof(float)) * channelCount_);
    if (numFrames <= 0) return;
    const size_t samplesNeeded =
        static_cast<size_t>(numFrames) * static_cast<size_t>(channelCount_);

    const size_t tail = ringTail_.load(std::memory_order_relaxed);
    const size_t head = ringHead_.load(std::memory_order_acquire);
    if (head - tail < samplesNeeded) {
        // Producer hasn't caught up — emit silence and try again next callback. Don't
        // advance the tail; partial reads waste rendered audio that's still in the ring.
        std::memset(output, 0, static_cast<size_t>(byteCount));
        return;
    }

    const size_t readPos = tail & kRingMask;
    const size_t firstChunk = std::min(samplesNeeded, kRingCapacity - readPos);
    std::memcpy(output, ringBuffer_.data() + readPos, firstChunk * sizeof(float));
    if (firstChunk < samplesNeeded) {
        std::memcpy(output + firstChunk, ringBuffer_.data(),
                    (samplesNeeded - firstChunk) * sizeof(float));
    }
    ringTail_.store(tail + samplesNeeded, std::memory_order_release);
}

void AudioEngine::renderThreadFunc() {
    std::array<float, static_cast<size_t>(kRenderChunkFrames) * 2> staging{};

    while (renderThreadRunning_.load(std::memory_order_acquire)) {
        const size_t channels = static_cast<size_t>(channelCount_);
        const size_t chunkSamples = static_cast<size_t>(kRenderChunkFrames) * channels;

        const size_t head = ringHead_.load(std::memory_order_relaxed);
        const size_t tail = ringTail_.load(std::memory_order_acquire);
        if (kRingCapacity - (head - tail) < chunkSamples) {
            // Ring full — wait for the consumer. 200µs is well under the 1ms callback
            // period at 48-frame chunks, so the ring drains promptly after this nap.
            std::this_thread::sleep_for(std::chrono::microseconds(200));
            continue;
        }

        tsf* handle = tsfHandle_.load(std::memory_order_acquire);
        if (handle == nullptr) {
            std::memset(staging.data(), 0, chunkSamples * sizeof(float));
        } else {
            drainEvents(handle);
            tsf_render_float(handle, staging.data(), kRenderChunkFrames, 0);
            softLimitBuffer(staging.data(), kRenderChunkFrames, channelCount_);
        }

        const size_t writePos = head & kRingMask;
        const size_t firstChunk = std::min(chunkSamples, kRingCapacity - writePos);
        std::memcpy(ringBuffer_.data() + writePos, staging.data(),
                    firstChunk * sizeof(float));
        if (firstChunk < chunkSamples) {
            std::memcpy(ringBuffer_.data(), staging.data() + firstChunk,
                        (chunkSamples - firstChunk) * sizeof(float));
        }
        ringHead_.store(head + chunkSamples, std::memory_order_release);
    }
}

}  // namespace touchinstrument
