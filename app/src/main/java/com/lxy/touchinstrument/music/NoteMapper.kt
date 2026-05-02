package com.lxy.touchinstrument.music

data class NotePad(
    val id: Int,
    val rowIndex: Int,
    val columnIndex: Int,
    val degree: Int,
    val rowLabel: String,
    val solfege: String,
    val noteName: String,
    val midiNote: Int,
)

data class MusicKey(
    val label: String,
    val rootOffset: Int,
)

data class InstrumentPreset(
    val label: String,
    val bank: Int,
    val program: Int,
    val holdReleaseMillis: Long? = null,
)

object NoteMapper {
    const val COLUMNS = 7

    private val majorScaleOffsets = intArrayOf(0, 2, 4, 5, 7, 9, 11)
    private val solfege = listOf("Do", "Re", "Mi", "Fa", "Sol", "La", "Si")
    private val chromaticNoteNames = listOf("C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B")

    val supportedKeys = listOf(
        MusicKey(label = "C", rootOffset = 0),
        MusicKey(label = "C#", rootOffset = 1),
        MusicKey(label = "D", rootOffset = 2),
        MusicKey(label = "D#", rootOffset = 3),
        MusicKey(label = "E", rootOffset = 4),
        MusicKey(label = "F", rootOffset = 5),
        MusicKey(label = "F#", rootOffset = 6),
        MusicKey(label = "G", rootOffset = 7),
        MusicKey(label = "G#", rootOffset = 8),
        MusicKey(label = "A", rootOffset = 9),
        MusicKey(label = "A#", rootOffset = 10),
        MusicKey(label = "B", rootOffset = 11),
    )

    val supportedInstruments = listOf(
        InstrumentPreset(label = "Piano", bank = 0, program = 0),
        InstrumentPreset(label = "E.Piano", bank = 0, program = 4),
        InstrumentPreset(label = "Organ", bank = 0, program = 16, holdReleaseMillis = 1_600L),
        InstrumentPreset(label = "Guitar", bank = 0, program = 24, holdReleaseMillis = 1_800L),
        InstrumentPreset(label = "Bass", bank = 0, program = 32, holdReleaseMillis = 1_500L),
        InstrumentPreset(label = "Strings", bank = 0, program = 48, holdReleaseMillis = 2_200L),
        InstrumentPreset(label = "Sax", bank = 0, program = 65, holdReleaseMillis = 1_800L),
        InstrumentPreset(label = "Flute", bank = 0, program = 73, holdReleaseMillis = 1_800L),
    )

    fun defaultPads(key: MusicKey = supportedKeys.first()): List<NotePad> {
        val rows = listOf(
            RowSpec(label = "HIGH", baseMidi = 72),
            RowSpec(label = "MID", baseMidi = 60),
            RowSpec(label = "LOW", baseMidi = 48),
        )

        return rows.flatMapIndexed { rowIndex, row ->
            majorScaleOffsets.mapIndexed { columnIndex, offset ->
                val midiNote = row.baseMidi + key.rootOffset + offset
                NotePad(
                    id = rowIndex * COLUMNS + columnIndex,
                    rowIndex = rowIndex,
                    columnIndex = columnIndex,
                    degree = columnIndex + 1,
                    rowLabel = row.label,
                    solfege = solfege[columnIndex],
                    noteName = "${midiToName(midiNote)}${midiToOctave(midiNote)}",
                    midiNote = midiNote,
                )
            }
        }
    }

    private fun midiToName(midiNote: Int): String = chromaticNoteNames[midiNote.floorMod(12)]

    private fun midiToOctave(midiNote: Int): Int = midiNote / 12 - 1

    private fun Int.floorMod(other: Int): Int = ((this % other) + other) % other

    private data class RowSpec(
        val label: String,
        val baseMidi: Int,
    )
}
