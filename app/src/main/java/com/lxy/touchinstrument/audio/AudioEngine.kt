package com.lxy.touchinstrument.audio

interface AudioEngine {
    /**
     * Loads a SoundFont (.sf2) into the engine. Returns true on success. Until this completes
     * successfully, [noteOn] is allowed but produces silence.
     */
    suspend fun loadSoundFont(soundFontBytes: ByteArray): Boolean

    /** Triggers a note. Velocity is 0..1; values <= 0 produce silence. */
    fun noteOn(midiNote: Int, velocity: Float)

    /** Selects a SoundFont preset by GM-style bank and program number. */
    fun setInstrument(bank: Int, program: Int)

    /**
     * Damps one held voice for [midiNote]. If multiple voices are sounding the same note (two
     * fingers on the same pad), each call damps one — matching how a piano's single damper
     * comes down on the strings of a single key once that key is released.
     */
    fun noteOff(midiNote: Int)

    /** Hard-cuts every sounding voice. Used on key change and on dispose. */
    fun stopAll()

    /** Releases native resources. The engine becomes unusable after this. */
    fun release()
}
