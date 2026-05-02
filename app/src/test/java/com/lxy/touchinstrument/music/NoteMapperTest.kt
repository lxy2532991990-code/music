package com.lxy.touchinstrument.music

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class NoteMapperTest {

    @Test
    fun `defaultPads in C major produces 21 pads with unique ids`() {
        val pads = NoteMapper.defaultPads(NoteMapper.supportedKeys.first())
        assertEquals(21, pads.size)
        assertEquals(21, pads.map { it.id }.toSet().size)
    }

    @Test
    fun `pad ids encode rowIndex times COLUMNS plus columnIndex`() {
        val pads = NoteMapper.defaultPads()
        pads.forEach { pad ->
            assertEquals(pad.rowIndex * NoteMapper.COLUMNS + pad.columnIndex, pad.id)
        }
    }

    @Test
    fun `C major root row plays C3 C4 C5 on the first pad of each row`() {
        val pads = NoteMapper.defaultPads(MusicKey(label = "C", rootOffset = 0))
        val firstColumnByRow = pads.filter { it.columnIndex == 0 }.associateBy { it.rowIndex }
        // rowIndex 0 = HIGH (C5 = midi 72), 1 = MID (C4 = midi 60), 2 = LOW (C3 = midi 48)
        assertEquals(72, firstColumnByRow.getValue(0).midiNote)
        assertEquals(60, firstColumnByRow.getValue(1).midiNote)
        assertEquals(48, firstColumnByRow.getValue(2).midiNote)
    }

    @Test
    fun `major scale offsets are W-W-H-W-W-W-H within an octave`() {
        val pads = NoteMapper.defaultPads()
        val midRow = pads.filter { it.rowIndex == 1 }.sortedBy { it.columnIndex }
        val intervals = midRow.zipWithNext { a, b -> b.midiNote - a.midiNote }
        assertEquals(listOf(2, 2, 1, 2, 2, 2), intervals)
    }

    @Test
    fun `transposing to G major shifts every midi note up by 7 semitones`() {
        val cMajor = NoteMapper.defaultPads(MusicKey(label = "C", rootOffset = 0))
        val gMajor = NoteMapper.defaultPads(MusicKey(label = "G", rootOffset = 7))
        cMajor.zip(gMajor).forEach { (c, g) ->
            assertEquals(c.midiNote + 7, g.midiNote)
            assertEquals(c.id, g.id)
            assertEquals(c.solfege, g.solfege)
        }
    }

    @Test
    fun `solfege labels follow Do Re Mi pattern across rows`() {
        val pads = NoteMapper.defaultPads()
        pads.filter { it.columnIndex == 0 }.forEach { assertEquals("Do", it.solfege) }
        pads.filter { it.columnIndex == 4 }.forEach { assertEquals("Sol", it.solfege) }
    }

    @Test
    fun `note name format includes octave digit and handles sharps`() {
        val cMajor = NoteMapper.defaultPads(MusicKey(label = "C", rootOffset = 0))
        assertEquals("C4", cMajor.single { it.midiNote == 60 }.noteName)
        assertEquals("B5", cMajor.single { it.midiNote == 83 }.noteName)

        // G major's 7th degree is F#; verifies the chromatic table indexes sharps correctly.
        val gMajor = NoteMapper.defaultPads(MusicKey(label = "G", rootOffset = 7))
        assertEquals("F#6", gMajor.single { it.midiNote == 90 }.noteName)
    }

    @Test
    fun `supportedKeys covers all twelve chromatic roots`() {
        val labels = NoteMapper.supportedKeys.map { it.label }
        assertEquals(listOf("C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"), labels)
        assertEquals((0..11).toList(), NoteMapper.supportedKeys.map { it.rootOffset })
        assertEquals(12, labels.toSet().size)
    }

    @Test
    fun `every key produces strictly ascending midi notes within each row`() {
        NoteMapper.supportedKeys.forEach { key ->
            val pads = NoteMapper.defaultPads(key)
            (0..2).forEach { rowIndex ->
                val row = pads.filter { it.rowIndex == rowIndex }.sortedBy { it.columnIndex }
                row.zipWithNext().forEach { (a, b) ->
                    assertTrue("Row $rowIndex of key ${key.label} not ascending", b.midiNote > a.midiNote)
                }
            }
        }
    }

    @Test
    fun `keys other than C are not equal to C major in midi`() {
        val cMidis = NoteMapper.defaultPads(NoteMapper.supportedKeys.first()).map { it.midiNote }
        NoteMapper.supportedKeys.drop(1).forEach { key ->
            val midis = NoteMapper.defaultPads(key).map { it.midiNote }
            assertNotEquals("Key ${key.label} should differ from C", cMidis, midis)
        }
    }

    @Test
    fun `supportedInstruments exposes compact GeneralUser GM presets`() {
        val instruments = NoteMapper.supportedInstruments
        assertEquals(listOf("Piano", "E.Piano", "Organ", "Guitar", "Bass", "Strings", "Sax", "Flute"), instruments.map { it.label })
        assertEquals(8, instruments.size)
        assertTrue(instruments.all { it.bank == 0 })
        assertEquals(listOf(0, 4, 16, 24, 32, 48, 65, 73), instruments.map { it.program })
        assertEquals(listOf(null, null, 1_600L, 1_800L, 1_500L, 2_200L, 1_800L, 1_800L), instruments.map { it.holdReleaseMillis })
    }
}
