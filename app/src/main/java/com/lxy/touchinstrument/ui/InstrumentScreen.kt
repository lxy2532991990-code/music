package com.lxy.touchinstrument.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshots.SnapshotStateMap
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerId
import androidx.compose.ui.input.pointer.PointerInputChange
import androidx.compose.ui.input.pointer.changedToDownIgnoreConsumed
import androidx.compose.ui.input.pointer.changedToUpIgnoreConsumed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import com.lxy.touchinstrument.audio.AudioEngine
import com.lxy.touchinstrument.music.InstrumentPreset
import com.lxy.touchinstrument.music.MusicKey
import com.lxy.touchinstrument.music.NoteMapper
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
fun InstrumentScreen(audioEngine: AudioEngine, isReady: Boolean) {
    val keys = remember { NoteMapper.supportedKeys }
    val instruments = remember { NoteMapper.supportedInstruments }
    var selectedKey by remember { mutableStateOf(keys.first()) }
    var selectedInstrument by remember { mutableStateOf(instruments.first()) }
    val pads = remember(selectedKey) { NoteMapper.defaultPads(selectedKey) }

    var boardSize by remember { mutableStateOf(Size.Zero) }
    var sustainOn by remember { mutableStateOf(false) }

    val padLayout = remember(boardSize, pads) {
        if (boardSize == Size.Zero) emptyList() else buildPadLayout(boardSize, pads)
    }
    val keyLayout = remember(boardSize, keys) {
        if (boardSize == Size.Zero) emptyList() else buildKeySelectorLayout(boardSize, keys)
    }
    val instrumentLayout = remember(boardSize, instruments) {
        if (boardSize == Size.Zero) {
            emptyList()
        } else {
            buildInstrumentSelectorLayout(boardSize, instruments)
        }
    }
    val sustainLayout = remember(boardSize) {
        if (boardSize == Size.Zero) null else buildSustainLayout(boardSize)
    }

    val voices = remember { mutableStateMapOf<PointerId, ActiveVoice>() }
    val sustainedVoices = remember { mutableListOf<SustainedVoice>() }
    val sustainScope = rememberCoroutineScope()

    val activePadIds by remember {
        derivedStateOf { voices.values.mapTo(mutableSetOf()) { it.padId } }
    }

    fun clearSustainedVoices(sendNoteOff: Boolean) {
        sustainedVoices.forEach { sustained ->
            sustained.releaseJob?.cancel()
            if (sendNoteOff) audioEngine.noteOff(sustained.midiNote)
        }
        sustainedVoices.clear()
    }

    fun sustainReleasedVoice(midiNote: Int, autoReleaseMillis: Long?) {
        val sustained = SustainedVoice(midiNote = midiNote)
        sustainedVoices.add(sustained)
        if (autoReleaseMillis != null) {
            sustained.releaseJob = sustainScope.launch {
                delay(autoReleaseMillis)
                if (sustainedVoices.remove(sustained)) {
                    audioEngine.noteOff(sustained.midiNote)
                }
            }
        }
    }

    LaunchedEffect(selectedKey) {
        // Pad/midi mapping changes underfoot on key change — kill everything (held + sustained)
        // before swapping mappings, otherwise old streams ring as ghost notes in the new key.
        audioEngine.stopAll()
        voices.clear()
        clearSustainedVoices(sendNoteOff = false)
    }

    LaunchedEffect(selectedInstrument, isReady) {
        if (!isReady) return@LaunchedEffect
        audioEngine.stopAll()
        voices.clear()
        clearSustainedVoices(sendNoteOff = false)
        audioEngine.setInstrument(selectedInstrument.bank, selectedInstrument.program)
    }

    LaunchedEffect(sustainOn) {
        // Pedal lift: drain everything that was hanging on under the pedal. Each entry maps
        // to one voice; one noteOff per entry damps exactly that voice.
        if (!sustainOn) {
            clearSustainedVoices(sendNoteOff = true)
        }
    }

    val padLayoutState = rememberUpdatedState(padLayout)
    val keyLayoutState = rememberUpdatedState(keyLayout)
    val instrumentLayoutState = rememberUpdatedState(instrumentLayout)
    val sustainLayoutState = rememberUpdatedState(sustainLayout)
    val isReadyState = rememberUpdatedState(isReady)
    val sustainOnState = rememberUpdatedState(sustainOn)
    val onKeySelected = rememberUpdatedState<(MusicKey) -> Unit> { selectedKey = it }
    val onInstrumentSelected = rememberUpdatedState<(InstrumentPreset) -> Unit> { selectedInstrument = it }
    val onSustainedRelease = rememberUpdatedState<(Int) -> Unit> { midiNote ->
        sustainReleasedVoice(midiNote, selectedInstrument.holdReleaseMillis)
    }
    val onToggleSustain = rememberUpdatedState { sustainOn = !sustainOn }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xFF0B1118))
            .onSizeChanged { boardSize = Size(it.width.toFloat(), it.height.toFloat()) }
            .pointerInput(Unit) {
                awaitPointerEventScope {
                    while (true) {
                        val event = awaitPointerEvent(PointerEventPass.Main)
                        event.changes.forEach { change ->
                            handlePointerChange(
                                change = change,
                                padLayout = padLayoutState.value,
                                keyLayout = keyLayoutState.value,
                                instrumentLayout = instrumentLayoutState.value,
                                sustainArea = sustainLayoutState.value,
                                voices = voices,
                                isReady = isReadyState.value,
                                sustainOn = sustainOnState.value,
                                audioEngine = audioEngine,
                                onKeySelected = onKeySelected.value,
                                onInstrumentSelected = onInstrumentSelected.value,
                                onSustainedRelease = onSustainedRelease.value,
                                onToggleSustain = onToggleSustain.value,
                            )
                        }
                    }
                }
            },
    ) {
        InstrumentBoard(
            padLayout = padLayout,
            keyLayout = keyLayout,
            instrumentLayout = instrumentLayout,
            sustainArea = sustainLayout,
            selectedKey = selectedKey,
            selectedInstrument = selectedInstrument,
            activePadIds = activePadIds,
            isReady = isReady,
            sustainOn = sustainOn,
        )
    }

    DisposableEffect(Unit) {
        onDispose { audioEngine.stopAll() }
    }
}

internal data class ActiveVoice(val padId: Int, val midiNote: Int)

private class SustainedVoice(
    val midiNote: Int,
    var releaseJob: Job? = null,
)

private fun handlePointerChange(
    change: PointerInputChange,
    padLayout: List<PadArea>,
    keyLayout: List<KeyArea>,
    instrumentLayout: List<InstrumentArea>,
    sustainArea: SustainArea?,
    voices: SnapshotStateMap<PointerId, ActiveVoice>,
    isReady: Boolean,
    sustainOn: Boolean,
    audioEngine: AudioEngine,
    onKeySelected: (MusicKey) -> Unit,
    onInstrumentSelected: (InstrumentPreset) -> Unit,
    onSustainedRelease: (Int) -> Unit,
    onToggleSustain: () -> Unit,
) {
    val existing = voices[change.id]
    val hitKey = keyLayout.hitTest(change.position)
    val hitInstrument = instrumentLayout.hitTestInstrument(change.position)
    val hitPad = padLayout.hitTest(change.position)
    val hitSustain = sustainArea != null && sustainArea.contains(change.position)

    // Releases the existing voice — into the sustained pool if the pedal is held, otherwise
    // straight to the audio engine.
    fun releaseExisting() {
        if (existing == null) return
        if (sustainOn) onSustainedRelease(existing.midiNote)
        else audioEngine.noteOff(existing.midiNote)
    }

    when {
        change.changedToDownIgnoreConsumed() && hitSustain -> {
            onToggleSustain()
            change.consume()
        }

        change.changedToDownIgnoreConsumed() && hitKey != null -> {
            onKeySelected(hitKey.key)
            change.consume()
        }

        change.changedToDownIgnoreConsumed() && hitInstrument != null -> {
            onInstrumentSelected(hitInstrument.instrument)
            change.consume()
        }

        change.changedToDownIgnoreConsumed() -> {
            if (hitPad != null && isReady) {
                voices[change.id] = ActiveVoice(hitPad.pad.id, hitPad.pad.midiNote)
                audioEngine.noteOn(hitPad.pad.midiNote, change.velocity())
                change.consume()
            }
        }

        change.pressed && existing?.padId != hitPad?.pad?.id -> {
            releaseExisting()
            if (hitPad != null && isReady) {
                voices[change.id] = ActiveVoice(hitPad.pad.id, hitPad.pad.midiNote)
                audioEngine.noteOn(hitPad.pad.midiNote, change.velocity())
            } else {
                voices.remove(change.id)
            }
            change.consume()
        }

        change.changedToUpIgnoreConsumed() || !change.pressed -> {
            releaseExisting()
            voices.remove(change.id)
            change.consume()
        }
    }
}

private fun PointerInputChange.velocity(): Float {
    // Devices without true pressure sensing report 0f or NaN — fall back to a comfortable mid
    // velocity so taps still produce a clearly audible note.
    val raw = pressure
    val safe = if (raw.isNaN() || raw <= 0f) 0.6f else raw
    return safe.coerceIn(0.35f, 1f)
}
