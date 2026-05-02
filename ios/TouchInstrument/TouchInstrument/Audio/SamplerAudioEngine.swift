import AVFAudio
import Foundation

final class SamplerAudioEngine: AudioEngine {
    private let engine = AVAudioEngine()
    private let sampler = AVAudioUnitSampler()
    private let configQueue = DispatchQueue(label: "com.lxy.touchinstrument.audio-config", qos: .userInitiated)

    private var soundFontURL: URL?
    private var isSamplerAttached = false
    private var isReleased = false

    func loadSoundFont(from url: URL, bank: Int, program: Int) async throws {
        try await configure {
            try self.ensureUsable()
            self.soundFontURL = url
            try self.configureSession()
            try self.ensureEngineStarted()
            try self.loadInstrument(url: url, bank: bank, program: program)
        }
    }

    func setInstrument(bank: Int, program: Int) async throws {
        try await configure {
            try self.ensureUsable()
            guard let url = self.soundFontURL else {
                throw AudioEngineError.noSoundFontLoaded
            }
            try self.configureSession()
            try self.ensureEngineStarted()
            try self.loadInstrument(url: url, bank: bank, program: program)
        }
    }

    func noteOn(midiNote: Int, velocity: Float) {
        guard !isReleased else { return }
        let note = UInt8(clamping: midiNote)
        let clampedVelocity = min(max(velocity, 0), 1)
        let midiVelocity = UInt8(clamping: Int((clampedVelocity * 127).rounded()))
        sampler.startNote(note, withVelocity: midiVelocity, onChannel: 0)
    }

    func noteOff(midiNote: Int) {
        guard !isReleased else { return }
        sampler.stopNote(UInt8(clamping: midiNote), onChannel: 0)
    }

    func stopAll() {
        guard !isReleased else { return }
        for note in UInt8.min...UInt8(127) {
            sampler.stopNote(note, onChannel: 0)
        }
    }

    func release() {
        guard !isReleased else { return }
        stopAll()
        isReleased = true
        engine.stop()
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        } catch {
            print("TouchInstrument audio session deactivate failed: \(error)")
        }
    }

    private func configure(_ work: @escaping () throws -> Void) async throws {
        try await withCheckedThrowingContinuation { continuation in
            configQueue.async {
                do {
                    try work()
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func ensureUsable() throws {
        if isReleased {
            throw AudioEngineError.released
        }
    }

    private func configureSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default)
        try session.setPreferredSampleRate(48_000)
        try session.setPreferredIOBufferDuration(0.005)
        try session.setActive(true)
        print(
            "TouchInstrument audio session active: sampleRate=\(session.sampleRate), ioBufferDuration=\(session.ioBufferDuration)"
        )
    }

    private func ensureEngineStarted() throws {
        if !isSamplerAttached {
            engine.attach(sampler)
            engine.connect(sampler, to: engine.mainMixerNode, format: nil)
            engine.mainMixerNode.outputVolume = 0.95
            isSamplerAttached = true
        }

        if !engine.isRunning {
            engine.prepare()
            try engine.start()
        }
    }

    private func loadInstrument(url: URL, bank: Int, program: Int) throws {
        let started = Date()
        let melodicBankMSB = UInt8(0x79)
        try sampler.loadSoundBankInstrument(
            at: url,
            program: UInt8(clamping: program),
            bankMSB: melodicBankMSB,
            bankLSB: UInt8(clamping: bank)
        )
        let elapsedMs = Date().timeIntervalSince(started) * 1_000
        print(
            "TouchInstrument loaded SoundFont program=\(program), bank=\(bank), elapsedMs=\(String(format: "%.1f", elapsedMs))"
        )
    }
}
