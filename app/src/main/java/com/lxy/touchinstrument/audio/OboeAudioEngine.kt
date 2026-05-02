package com.lxy.touchinstrument.audio

import android.util.Log
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/**
 * Oboe-backed [AudioEngine] driving TinySoundFont — the C++ side parses an SF2 SoundFont and
 * renders polyphonic audio in Oboe's real-time callback. See app/src/main/cpp.
 */
class OboeAudioEngine : AudioEngine {

    @Volatile
    private var nativeHandle: Long = 0L

    init {
        System.loadLibrary("touchinstrument_audio")
        nativeHandle = nativeCreate()
        if (nativeHandle == 0L) {
            // Stream open failure — typically means no audio output route was available at
            // launch. Caller can still construct the engine; noteOn becomes a no-op.
            Log.w(TAG, "Failed to open Oboe stream; engine will be silent")
        }
    }

    override suspend fun loadSoundFont(soundFontBytes: ByteArray): Boolean {
        val handle = nativeHandle
        if (handle == 0L) return false
        // SF2 parsing + sample copying happens on the calling thread inside TSF; bounce off
        // the IO dispatcher so a multi-megabyte font doesn't stall whichever coroutine
        // happens to call this.
        return withContext(Dispatchers.IO) { nativeLoadSoundFont(handle, soundFontBytes) }
    }

    override fun noteOn(midiNote: Int, velocity: Float) {
        val handle = nativeHandle
        if (handle == 0L) return
        nativeNoteOn(handle, midiNote, velocity)
    }

    override fun setInstrument(bank: Int, program: Int) {
        val handle = nativeHandle
        if (handle == 0L) return
        nativeSetInstrument(handle, bank, program)
    }

    override fun noteOff(midiNote: Int) {
        val handle = nativeHandle
        if (handle == 0L) return
        nativeNoteOff(handle, midiNote)
    }

    override fun stopAll() {
        val handle = nativeHandle
        if (handle == 0L) return
        nativeStopAll(handle)
    }

    override fun release() {
        val handle = nativeHandle
        if (handle == 0L) return
        nativeHandle = 0L
        nativeRelease(handle)
    }

    private external fun nativeCreate(): Long
    private external fun nativeRelease(handle: Long)
    private external fun nativeLoadSoundFont(handle: Long, bytes: ByteArray): Boolean
    private external fun nativeNoteOn(handle: Long, midiNote: Int, velocity: Float)
    private external fun nativeSetInstrument(handle: Long, bank: Int, program: Int)
    private external fun nativeNoteOff(handle: Long, midiNote: Int)
    private external fun nativeStopAll(handle: Long)

    private companion object {
        const val TAG = "OboeAudioEngine"
    }
}
