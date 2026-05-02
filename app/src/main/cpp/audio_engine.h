#pragma once

#include <oboe/Oboe.h>

#include <array>
#include <atomic>
#include <cstddef>
#include <cstdint>
#include <memory>
#include <mutex>

// Forward declaration so the header doesn't pull in tsf.h transitively.
struct tsf;

namespace touchinstrument {

class AudioEngine : public oboe::AudioStreamDataCallback,
                    public oboe::AudioStreamErrorCallback {
public:
    AudioEngine();
    ~AudioEngine() override;

    AudioEngine(const AudioEngine&) = delete;
    AudioEngine& operator=(const AudioEngine&) = delete;

    bool start();

    // Loads a SoundFont from an in-memory byte buffer. The data is copied into TSF-owned
    // memory so the caller can free its buffer immediately after this returns.
    bool loadSoundFont(const uint8_t* data, size_t length);

    // The control-thread API. Events are pushed onto a lock-free queue and applied on the
    // audio thread before the next render — keeps the audio callback off any mutex.
    void noteOn(int midiNote, float velocity);
    void setInstrument(int bank, int program);
    void noteOff(int midiNote);
    void stopAll();

    void release();

    oboe::DataCallbackResult onAudioReady(oboe::AudioStream* stream,
                                          void* audioData,
                                          int32_t numFrames) override;
    void onErrorAfterClose(oboe::AudioStream* stream, oboe::Result error) override;

private:
    // Power-of-two queue size lets us swap modulo for a cheap mask. 256 entries can absorb
    // ~25ms of frenetic 10-finger play even on tiny audio buffers.
    static constexpr size_t kQueueSize = 256;
    static constexpr size_t kQueueMask = kQueueSize - 1;
    // TSF treats max voices as a hard cap — once full, new noteOn calls fail silently with no
    // voice stealing. Piano release envelopes are ~2-3s, plus sustain pedal can hold dozens of
    // notes ringing at once. 128 covers a 10-finger jam under sustain with comfortable headroom
    // and only costs ~50 KB of voice state.
    static constexpr int kMaxVoices = 128;
    // Start stealing once we're this close to the cap. Six is enough margin to absorb the
    // burst of polyphony from a chord on top of an already-saturated sustain pool without
    // being so generous that we steal during normal-density play.
    static constexpr int kStealHeadroom = 6;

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
    // Frees a voice slot if active voice count is within [kStealHeadroom] of the cap. Picks
    // the quietest currently-sounding voice as the victim — voices in late RELEASE typically
    // have near-zero amplitude, so the cut is inaudible. Called only on NoteOn events; runs
    // on the audio thread so no locking needed against TSF state.
    void stealQuietestVoiceIfNeeded(tsf* handle);

    std::mutex controlMutex_;
    std::shared_ptr<oboe::AudioStream> stream_;
    int sampleRate_ = 48000;
    int channelCount_ = 2;
    int presetIndex_ = 0;

    // Published from the loader thread via release-store; the audio thread reads via
    // acquire-load. Once non-null, the pointer lives until release() swaps it back to null.
    std::atomic<tsf*> tsfHandle_{nullptr};

    std::array<Event, kQueueSize> queue_{};
    std::atomic<size_t> queueHead_{0};  // producer (control thread)
    std::atomic<size_t> queueTail_{0};  // consumer (audio thread)
};

}  // namespace touchinstrument
