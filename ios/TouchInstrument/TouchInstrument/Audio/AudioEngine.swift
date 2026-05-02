import Foundation

protocol AudioEngine: AnyObject {
    func loadSoundFont(from url: URL, bank: Int, program: Int) async throws
    func setInstrument(bank: Int, program: Int) async throws
    func noteOn(midiNote: Int, velocity: Float)
    func noteOff(midiNote: Int)
    func stopAll()
    func release()
}

enum AudioEngineError: LocalizedError {
    case missingSoundFont
    case released
    case noSoundFontLoaded

    var errorDescription: String? {
        switch self {
        case .missingSoundFont:
            return "piano.sf2 was not found in the app bundle."
        case .released:
            return "The audio engine has already been released."
        case .noSoundFontLoaded:
            return "No SoundFont has been loaded yet."
        }
    }
}
