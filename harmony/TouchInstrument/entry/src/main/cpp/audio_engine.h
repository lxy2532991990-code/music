#pragma once

#include <ohaudio/native_audiorenderer.h>
#include <ohaudio/native_audiostream_base.h>
#include <ohaudio/native_audiostreambuilder.h>

#include <array>
#include <atomic>
#include <cstddef>
#include <cstdint>
#include <mutex>
#include <thread>

struct tsf;

namespace touchinstrument {

class AudioEngine {
public:
    AudioEngine();
    ~AudioEngine();

    AudioEngine(const AudioEngine&) = delete;
    AudioEngine& operator=(const AudioEngine&) = delete;

    bool start();
    bool loadSoundFont(const uint8_t* data, size_t length);

    void noteOn(int midiNote, float velocity);
    void setInstrument(int bank, int program);
    void noteOff(int midiNote);
    void stopAll();
    void release();

    static OH_AudioData_Callback_Result onWriteData(OH_AudioRenderer* renderer,
                                                    void* userData,
                                                    void* audioData,
                                                    int32_t audioDataSize);

private:
    static constexpr size_t kQueueSize = 256;
    static constexpr size_t kQueueMask = kQueueSize - 1;
    static constexpr int kMaxVoices = 64;
    static constexpr int kStealHeadroom = 16;
    static constexpr int kDefaultSampleRate = 48000;
    static constexpr int kDefaultChannelCount = 2;
    // Power-of-two sample ring between render thread (producer) and audio callback
    // (consumer). 2048 floats ≈ 21ms at 48kHz stereo — sized to absorb the full range
    // of render-thread preemption windows seen on this device without introducing the
    // tail-end zip clicks that appear when the ring drains to empty.
    static constexpr size_t kRingCapacity = 2048;
    static constexpr size_t kRingMask = kRingCapacity - 1;
    static constexpr int kRenderChunkFrames = 48;

    enum class EventKind : uint8_t { NoteOn, NoteOff, NoteOffAll, SetInstrument };

    struct Event {
        EventKind kind;
        int16_t midi;
        int16_t bank;
        int16_t program;
        float velocity;
    };

    bool startLocked();
    void enqueue(const Event& event);
    void drainEvents(tsf* handle);
    void stealQuietestVoiceIfNeeded(tsf* handle);
    void render(float* output, int32_t byteCount);
    void renderThreadFunc();

    std::mutex controlMutex_;
    OH_AudioStreamBuilder* builder_ = nullptr;
    OH_AudioRenderer* renderer_ = nullptr;
    int sampleRate_ = kDefaultSampleRate;
    int channelCount_ = kDefaultChannelCount;
    int presetIndex_ = 0;

    std::atomic<tsf*> tsfHandle_{nullptr};

    std::array<Event, kQueueSize> queue_{};
    std::atomic<size_t> queueHead_{0};
    std::atomic<size_t> queueTail_{0};

    std::array<float, kRingCapacity> ringBuffer_{};
    std::atomic<size_t> ringHead_{0};
    std::atomic<size_t> ringTail_{0};

    std::thread renderThread_;
    std::atomic<bool> renderThreadRunning_{false};
};

}  // namespace touchinstrument
