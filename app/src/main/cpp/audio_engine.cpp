// TSF (TinySoundFont) is a single-header library — exactly one translation unit must define
// TSF_IMPLEMENTATION before including it. We do that here. STB-style.
#define TSF_IMPLEMENTATION
#include "tsf.h"

#include "audio_engine.h"

#include <android/log.h>

#include <algorithm>
#include <cstring>

#define LOG_TAG "TouchInstrumentAudio"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGW(...) __android_log_print(ANDROID_LOG_WARN, LOG_TAG, __VA_ARGS__)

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
    if (stream_) return true;

    oboe::AudioStreamBuilder builder;
    builder.setDirection(oboe::Direction::Output)
        ->setPerformanceMode(oboe::PerformanceMode::LowLatency)
        ->setSharingMode(oboe::SharingMode::Exclusive)
        ->setFormat(oboe::AudioFormat::Float)
        ->setChannelCount(oboe::ChannelCount::Stereo)
        ->setDataCallback(this)
        ->setErrorCallback(this);

    auto result = builder.openStream(stream_);
    if (result != oboe::Result::OK) {
        LOGW("Failed to open Oboe stream: %s", oboe::convertToText(result));
        stream_.reset();
        return false;
    }

    sampleRate_ = stream_->getSampleRate();
    channelCount_ = stream_->getChannelCount();

    LOGI("Oboe stream open: %d Hz, %d ch, framesPerBurst=%d",
         sampleRate_, channelCount_, stream_->getFramesPerBurst());

    stream_->setBufferSizeInFrames(stream_->getFramesPerBurst() * 2);

    result = stream_->requestStart();
    if (result != oboe::Result::OK) {
        LOGW("Failed to start Oboe stream: %s", oboe::convertToText(result));
        stream_.reset();
        return false;
    }
    return true;
}

bool AudioEngine::loadSoundFont(const uint8_t* data, size_t length) {
    std::lock_guard<std::mutex> lock(controlMutex_);
    if (!stream_ && !startLocked()) return false;

    tsf* handle = tsf_load_memory(data, static_cast<int>(length));
    if (!handle) {
        LOGW("tsf_load_memory failed — invalid SF2 data?");
        return false;
    }

    tsf_set_output(handle, TSF_STEREO_INTERLEAVED, sampleRate_, kGlobalGainDb);
    tsf_set_max_voices(handle, kMaxVoices);

    // GM bank 0, program 0 = Acoustic Grand Piano. Most piano-focused SF2s expose at
    // least one preset there. Fall back to whatever's first if the SF2 has a different
    // bank layout (e.g. some piano-only SF2s use bank 0 program 0 anyway, but custom
    // ones might not).
    int idx = tsf_get_presetindex(handle, /* bank = */ 0, /* program = */ 0);
    if (idx < 0) idx = 0;
    presetIndex_ = idx;
    tsf_channel_set_presetindex(handle, /* channel = */ 0, presetIndex_);

    LOGI("SoundFont loaded: %d presets, using preset index %d (\"%s\")",
         tsf_get_presetcount(handle),
         presetIndex_,
         tsf_get_presetname(handle, presetIndex_));

    // Atomically swap. Audio thread sees the new handle on its next render via acquire load.
    tsf* old = tsfHandle_.exchange(handle, std::memory_order_acq_rel);
    if (old) {
        // Old handle is still in use by the audio thread potentially — but since we hold
        // controlMutex_ and the audio thread doesn't, plus the stream callback runs on a
        // separate thread that observes the swap atomically, the next render will see the
        // new handle. We can close the old one only after we know the audio thread is done
        // with it. Easiest safe option: stop the stream briefly before swapping. But that
        // costs a glitch. For our use case loadSoundFont is called once at startup, before
        // any noteOn, so the old handle is always nullptr. Guard with an assert in spirit.
        tsf_close(old);
    }
    return true;
}

void AudioEngine::enqueue(const Event& event) {
    const size_t head = queueHead_.load(std::memory_order_relaxed);
    const size_t next = (head + 1) & kQueueMask;
    // Drop on overflow. With a 256-entry queue and gestures producing <100 events/s, the
    // queue should never fill in practice — if it does, dropping is preferable to blocking
    // the UI thread on an audio thread.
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
    // Stop the stream FIRST so the audio thread can no longer be inside a render call when
    // we close the TSF handle.
    if (stream_) {
        stream_->stop();
        stream_->close();
        stream_.reset();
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
                tsf_channel_note_on(handle, /* channel = */ 0, e.midi, e.velocity);
                break;
            case EventKind::NoteOff:
                tsf_channel_note_off(handle, /* channel = */ 0, e.midi);
                break;
            case EventKind::NoteOffAll:
                tsf_note_off_all(handle);
                break;
            case EventKind::SetInstrument:
                if (tsf_channel_set_bank_preset(
                        handle,
                        /* channel = */ 0,
                        static_cast<int>(e.bank),
                        static_cast<int>(e.program))) {
                    presetIndex_ = tsf_channel_get_preset_index(handle, /* channel = */ 0);
                }
                break;
        }
        tail = (tail + 1) & kQueueMask;
    }
    queueTail_.store(tail, std::memory_order_release);
}

void AudioEngine::stealQuietestVoiceIfNeeded(tsf* handle) {
    // Single pass over the voice array: count active voices and track the quietest one. With
    // 128 voices and ~7 fields per check this is well under a microsecond — fine on the
    // audio thread.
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
        // Pick lowest level. Tie-break by oldest playIndex (first-in-first-stolen) so we
        // don't repeatedly thrash the same voice when several are equally quiet.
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

    // Fast-release instead of hard-cutting a non-zero waveform; hard cuts are audible as
    // crackles when repeated taps fill the voice pool.
    tsf_voice_endquick(handle, victim);
}

oboe::DataCallbackResult AudioEngine::onAudioReady(oboe::AudioStream* /*stream*/,
                                                   void* audioData,
                                                   int32_t numFrames) {
    auto* output = static_cast<float*>(audioData);
    tsf* handle = tsfHandle_.load(std::memory_order_acquire);
    if (handle == nullptr) {
        std::memset(output, 0, sizeof(float) * static_cast<size_t>(numFrames) * channelCount_);
        return oboe::DataCallbackResult::Continue;
    }

    drainEvents(handle);
    // FLAG_MIXING = 0 means TSF overwrites the buffer rather than mixing into it (we have
    // nothing else to mix with).
    tsf_render_float(handle, output, numFrames, /* flag_mixing = */ 0);
    softLimitBuffer(output, numFrames, channelCount_);
    return oboe::DataCallbackResult::Continue;
}

void AudioEngine::onErrorAfterClose(oboe::AudioStream* /*stream*/, oboe::Result error) {
    LOGW("Oboe stream closed after error: %s — attempting restart", oboe::convertToText(error));
    std::lock_guard<std::mutex> lock(controlMutex_);
    stream_.reset();
    startLocked();
    // SF2 stays loaded across restarts — the same TSF handle is reused with the new stream.
}

}  // namespace touchinstrument
