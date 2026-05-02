import AVFAudio
import Combine
import Foundation

struct InstrumentSurfaceState: Equatable {
    let pads: [NotePad]
    let keys: [MusicKey]
    let instruments: [InstrumentPreset]
    let selectedKey: MusicKey
    let selectedInstrument: InstrumentPreset
    let activePadIds: Set<Int>
    let isReady: Bool
    let sustainOn: Bool
    let statusText: String
}

enum InstrumentSurfaceEvent {
    case keySelected(MusicKey)
    case instrumentSelected(InstrumentPreset)
    case sustainTapped
    case padStarted(touchID: ObjectIdentifier, pad: NotePad, velocity: Float)
    case padMoved(touchID: ObjectIdentifier, pad: NotePad?, velocity: Float)
    case touchEnded(touchID: ObjectIdentifier)
}

@MainActor
final class InstrumentViewModel: ObservableObject {
    @Published private(set) var surfaceState: InstrumentSurfaceState

    private let audioEngine: AudioEngine
    private let soundFontName = "piano"
    private let soundFontExtension = "sf2"

    private var selectedKey = NoteMapper.supportedKeys[0]
    private var selectedInstrument = NoteMapper.supportedInstruments[0]
    private var isReady = false
    private var sustainOn = false
    private var statusText = "Loading voices"
    private var voices: [ObjectIdentifier: ActiveVoice] = [:]
    private var sustainedVoices: [SustainedVoice] = []
    private var hasStarted = false
    private var hasLoadedSoundFont = false
    private var loadGeneration = 0

    init(audioEngine: AudioEngine) {
        self.audioEngine = audioEngine
        surfaceState = InstrumentSurfaceState(
            pads: NoteMapper.defaultPads(),
            keys: NoteMapper.supportedKeys,
            instruments: NoteMapper.supportedInstruments,
            selectedKey: selectedKey,
            selectedInstrument: selectedInstrument,
            activePadIds: [],
            isReady: false,
            sustainOn: false,
            statusText: "Loading voices"
        )
    }

    func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        await reloadSoundFontForSelectedInstrument()
    }

    func handle(_ event: InstrumentSurfaceEvent) {
        switch event {
        case .keySelected(let key):
            guard key != selectedKey else { return }
            stopAllForMappingChange()
            selectedKey = key
            publishState()

        case .instrumentSelected(let instrument):
            guard instrument != selectedInstrument else { return }
            selectedInstrument = instrument
            stopAllForMappingChange()
            Task { await reloadSoundFontForSelectedInstrument() }

        case .sustainTapped:
            sustainOn.toggle()
            if !sustainOn {
                clearSustainedVoices(sendNoteOff: true)
            }
            publishState()

        case .padStarted(let touchID, let pad, let velocity):
            guard isReady else { return }
            voices[touchID] = ActiveVoice(padId: pad.id, midiNote: pad.midiNote)
            audioEngine.noteOn(midiNote: pad.midiNote, velocity: velocity)
            publishState()

        case .padMoved(let touchID, let pad, let velocity):
            let existing = voices[touchID]
            guard existing?.padId != pad?.id else { return }

            releaseExistingVoice(for: touchID)
            if let pad, isReady {
                voices[touchID] = ActiveVoice(padId: pad.id, midiNote: pad.midiNote)
                audioEngine.noteOn(midiNote: pad.midiNote, velocity: velocity)
            } else {
                voices.removeValue(forKey: touchID)
            }
            publishState()

        case .touchEnded(let touchID):
            releaseExistingVoice(for: touchID)
            voices.removeValue(forKey: touchID)
            publishState()
        }
    }

    func stopAllForLifecycle() {
        audioEngine.stopAll()
        voices.removeAll()
        clearSustainedVoices(sendNoteOff: false)
        publishState()
    }

    func handleAudioInterruption(_ notification: Notification) {
        stopAllForLifecycle()

        guard
            let info = notification.userInfo,
            let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
            AVAudioSession.InterruptionType(rawValue: typeValue) == .ended
        else {
            return
        }

        Task { await reloadSoundFontForSelectedInstrument() }
    }

    private func reloadSoundFontForSelectedInstrument() async {
        loadGeneration += 1
        let generation = loadGeneration
        let instrument = selectedInstrument

        isReady = false
        statusText = "Loading voices"
        publishState()

        guard let url = Bundle.main.url(forResource: soundFontName, withExtension: soundFontExtension) else {
            statusText = AudioEngineError.missingSoundFont.localizedDescription
            publishState()
            return
        }

        do {
            let started = Date()
            if !hasLoadedSoundFont {
                try await audioEngine.loadSoundFont(from: url, bank: instrument.bank, program: instrument.program)
                hasLoadedSoundFont = true
            } else {
                try await audioEngine.setInstrument(bank: instrument.bank, program: instrument.program)
            }

            guard generation == loadGeneration else { return }
            isReady = true
            statusText = "\(selectedInstrument.label) - \(selectedKey.label) major"
            let elapsedMs = Date().timeIntervalSince(started) * 1_000
            print("TouchInstrument ready: \(instrument.label), elapsedMs=\(String(format: "%.1f", elapsedMs))")
            publishState()
        } catch {
            guard generation == loadGeneration else { return }
            isReady = false
            statusText = error.localizedDescription
            print("TouchInstrument failed to load instrument: \(error)")
            publishState()
        }
    }

    private func stopAllForMappingChange() {
        audioEngine.stopAll()
        voices.removeAll()
        clearSustainedVoices(sendNoteOff: false)
    }

    private func releaseExistingVoice(for touchID: ObjectIdentifier) {
        guard let existing = voices[touchID] else { return }
        if sustainOn {
            sustainReleasedVoice(midiNote: existing.midiNote)
        } else {
            audioEngine.noteOff(midiNote: existing.midiNote)
        }
    }

    private func sustainReleasedVoice(midiNote: Int) {
        let sustained = SustainedVoice(midiNote: midiNote)
        sustainedVoices.append(sustained)

        guard let releaseMillis = selectedInstrument.holdReleaseMillis else { return }
        sustained.releaseTask = Task { [weak self, weak sustained] in
            try? await Task.sleep(nanoseconds: UInt64(releaseMillis) * 1_000_000)
            await MainActor.run {
                guard let self, let sustained else { return }
                self.releaseSustainedVoice(sustained)
            }
        }
    }

    private func releaseSustainedVoice(_ sustained: SustainedVoice) {
        guard let index = sustainedVoices.firstIndex(where: { $0 === sustained }) else { return }
        sustainedVoices.remove(at: index)
        audioEngine.noteOff(midiNote: sustained.midiNote)
    }

    private func clearSustainedVoices(sendNoteOff: Bool) {
        sustainedVoices.forEach { sustained in
            sustained.releaseTask?.cancel()
            if sendNoteOff {
                audioEngine.noteOff(midiNote: sustained.midiNote)
            }
        }
        sustainedVoices.removeAll()
    }

    private func publishState() {
        let activePadIds = Set(voices.values.map(\.padId))
        surfaceState = InstrumentSurfaceState(
            pads: NoteMapper.defaultPads(key: selectedKey),
            keys: NoteMapper.supportedKeys,
            instruments: NoteMapper.supportedInstruments,
            selectedKey: selectedKey,
            selectedInstrument: selectedInstrument,
            activePadIds: activePadIds,
            isReady: isReady,
            sustainOn: sustainOn,
            statusText: isReady ? "\(selectedInstrument.label) - \(selectedKey.label) major" : statusText
        )
    }
}

private struct ActiveVoice {
    let padId: Int
    let midiNote: Int
}

private final class SustainedVoice {
    let midiNote: Int
    var releaseTask: Task<Void, Never>?

    init(midiNote: Int) {
        self.midiNote = midiNote
    }
}
