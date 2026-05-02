import Foundation

struct NotePad: Equatable, Identifiable {
    let id: Int
    let rowIndex: Int
    let columnIndex: Int
    let degree: Int
    let rowLabel: String
    let solfege: String
    let noteName: String
    let midiNote: Int
}

struct MusicKey: Equatable, Identifiable {
    let label: String
    let rootOffset: Int

    var id: String { label }
}

struct InstrumentPreset: Equatable, Identifiable {
    let label: String
    let bank: Int
    let program: Int
    let holdReleaseMillis: Int?

    var id: String { "\(bank):\(program):\(label)" }
}

enum NoteMapper {
    static let columns = 7

    private static let majorScaleOffsets = [0, 2, 4, 5, 7, 9, 11]
    private static let solfege = ["Do", "Re", "Mi", "Fa", "Sol", "La", "Si"]
    private static let chromaticNoteNames = [
        "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B",
    ]

    static let supportedKeys = [
        MusicKey(label: "C", rootOffset: 0),
        MusicKey(label: "C#", rootOffset: 1),
        MusicKey(label: "D", rootOffset: 2),
        MusicKey(label: "D#", rootOffset: 3),
        MusicKey(label: "E", rootOffset: 4),
        MusicKey(label: "F", rootOffset: 5),
        MusicKey(label: "F#", rootOffset: 6),
        MusicKey(label: "G", rootOffset: 7),
        MusicKey(label: "G#", rootOffset: 8),
        MusicKey(label: "A", rootOffset: 9),
        MusicKey(label: "A#", rootOffset: 10),
        MusicKey(label: "B", rootOffset: 11),
    ]

    static let supportedInstruments = [
        InstrumentPreset(label: "Piano", bank: 0, program: 0, holdReleaseMillis: nil),
        InstrumentPreset(label: "E.Piano", bank: 0, program: 4, holdReleaseMillis: nil),
        InstrumentPreset(label: "Organ", bank: 0, program: 16, holdReleaseMillis: 1_600),
        InstrumentPreset(label: "Guitar", bank: 0, program: 24, holdReleaseMillis: 1_800),
        InstrumentPreset(label: "Bass", bank: 0, program: 32, holdReleaseMillis: 1_500),
        InstrumentPreset(label: "Strings", bank: 0, program: 48, holdReleaseMillis: 2_200),
        InstrumentPreset(label: "Sax", bank: 0, program: 65, holdReleaseMillis: 1_800),
        InstrumentPreset(label: "Flute", bank: 0, program: 73, holdReleaseMillis: 1_800),
    ]

    static func defaultPads(key: MusicKey = supportedKeys[0]) -> [NotePad] {
        let rows = [
            RowSpec(label: "HIGH", baseMidi: 72),
            RowSpec(label: "MID", baseMidi: 60),
            RowSpec(label: "LOW", baseMidi: 48),
        ]

        return rows.enumerated().flatMap { rowIndex, row in
            majorScaleOffsets.enumerated().map { columnIndex, offset in
                let midiNote = row.baseMidi + key.rootOffset + offset
                return NotePad(
                    id: rowIndex * columns + columnIndex,
                    rowIndex: rowIndex,
                    columnIndex: columnIndex,
                    degree: columnIndex + 1,
                    rowLabel: row.label,
                    solfege: solfege[columnIndex],
                    noteName: "\(midiToName(midiNote))\(midiToOctave(midiNote))",
                    midiNote: midiNote
                )
            }
        }
    }

    private static func midiToName(_ midiNote: Int) -> String {
        chromaticNoteNames[floorMod(midiNote, 12)]
    }

    private static func midiToOctave(_ midiNote: Int) -> Int {
        midiNote / 12 - 1
    }

    private static func floorMod(_ value: Int, _ divisor: Int) -> Int {
        ((value % divisor) + divisor) % divisor
    }

    private struct RowSpec {
        let label: String
        let baseMidi: Int
    }
}
