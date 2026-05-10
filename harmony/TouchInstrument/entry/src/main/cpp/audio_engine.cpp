#define TSF_IMPLEMENTATION
#include "third_party/tsf.h"

#include "audio_engine.h"

#include <algorithm>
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
    // FAST mode produces zip noise on this device under heavy polyphony (likely the
    // OH_Audio fast path is not RT priority and gets preempted). NORMAL is the only
    // alternative; keeping the per-callback frame count small to minimize the system's
    // pre-buffer depth and therefore perceived input-to-sound latency.
    OH_AudioStreamBuilder_SetLatencyMode(builder_, AUDIOSTREAM_LATENCY_MODE_NORMAL);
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
    if (OH_AudioRenderer_Start(renderer_) != AUDIOSTREAM_SUCCESS) {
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
    if (builder_) {
        OH_AudioStreamBuilder_Destroy(builder_);
        builder_ = nullptr;
    }

    tsf* old = tsfHandle_.exchange(nullptr, std::memory_order_acq_rel);
    if (old) tsf_close(old);
    queueHead_.store(0, std::memory_order_relaxed);
    queueTail_.store(0, std::memory_order_relaxed);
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

    tsf* handle = tsfHandle_.load(std::memory_order_acquire);
    if (handle == nullptr) {
        std::memset(output, 0, static_cast<size_t>(byteCount));
        return;
    }

    drainEvents(handle);
    tsf_render_float(handle, output, numFrames, 0);
    softLimitBuffer(output, numFrames, channelCount_);
}

}  // namespace touchinstrument
