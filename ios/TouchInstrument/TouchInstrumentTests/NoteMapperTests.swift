import XCTest
@testable import TouchInstrument

final class NoteMapperTests: XCTestCase {
    func testDefaultPadsInCMajorProduces21PadsWithUniqueIds() {
        let pads = NoteMapper.defaultPads(key: NoteMapper.supportedKeys[0])
        XCTAssertEqual(21, pads.count)
        XCTAssertEqual(21, Set(pads.map(\.id)).count)
    }

    func testPadIdsEncodeRowIndexTimesColumnsPlusColumnIndex() {
        let pads = NoteMapper.defaultPads()
        pads.forEach { pad in
            XCTAssertEqual(pad.rowIndex * NoteMapper.columns + pad.columnIndex, pad.id)
        }
    }

    func testCMajorRootRowPlaysC3C4C5OnTheFirstPadOfEachRow() {
        let pads = NoteMapper.defaultPads(key: MusicKey(label: "C", rootOffset: 0))
        let firstColumnByRow = Dictionary(uniqueKeysWithValues: pads
            .filter { $0.columnIndex == 0 }
            .map { ($0.rowIndex, $0) })

        XCTAssertEqual(72, firstColumnByRow[0]?.midiNote)
        XCTAssertEqual(60, firstColumnByRow[1]?.midiNote)
        XCTAssertEqual(48, firstColumnByRow[2]?.midiNote)
    }

    func testMajorScaleOffsetsAreWholeWholeHalfWholeWholeWholeWithinAnOctave() {
        let pads = NoteMapper.defaultPads()
        let midRow = pads
            .filter { $0.rowIndex == 1 }
            .sorted { $0.columnIndex < $1.columnIndex }
        let intervals = zip(midRow, midRow.dropFirst()).map { $1.midiNote - $0.midiNote }
        XCTAssertEqual([2, 2, 1, 2, 2, 2], intervals)
    }

    func testTransposingToGMajorShiftsEveryMidiNoteUpBySevenSemitones() {
        let cMajor = NoteMapper.defaultPads(key: MusicKey(label: "C", rootOffset: 0))
        let gMajor = NoteMapper.defaultPads(key: MusicKey(label: "G", rootOffset: 7))

        zip(cMajor, gMajor).forEach { c, g in
            XCTAssertEqual(c.midiNote + 7, g.midiNote)
            XCTAssertEqual(c.id, g.id)
            XCTAssertEqual(c.solfege, g.solfege)
        }
    }

    func testSolfegeLabelsFollowDoReMiPatternAcrossRows() {
        let pads = NoteMapper.defaultPads()
        pads.filter { $0.columnIndex == 0 }.forEach { XCTAssertEqual("Do", $0.solfege) }
        pads.filter { $0.columnIndex == 4 }.forEach { XCTAssertEqual("Sol", $0.solfege) }
    }

    func testNoteNameFormatIncludesOctaveDigitAndHandlesSharps() {
        let cMajor = NoteMapper.defaultPads(key: MusicKey(label: "C", rootOffset: 0))
        XCTAssertEqual("C4", cMajor.single { $0.midiNote == 60 }?.noteName)
        XCTAssertEqual("B5", cMajor.single { $0.midiNote == 83 }?.noteName)

        let gMajor = NoteMapper.defaultPads(key: MusicKey(label: "G", rootOffset: 7))
        XCTAssertEqual("F#6", gMajor.single { $0.midiNote == 90 }?.noteName)
    }

    func testSupportedKeysCoversAllTwelveChromaticRoots() {
        let labels = NoteMapper.supportedKeys.map(\.label)
        XCTAssertEqual(["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"], labels)
        XCTAssertEqual(Array(0...11), NoteMapper.supportedKeys.map(\.rootOffset))
        XCTAssertEqual(12, Set(labels).count)
    }

    func testEveryKeyProducesStrictlyAscendingMidiNotesWithinEachRow() {
        NoteMapper.supportedKeys.forEach { key in
            let pads = NoteMapper.defaultPads(key: key)
            (0...2).forEach { rowIndex in
                let row = pads
                    .filter { $0.rowIndex == rowIndex }
                    .sorted { $0.columnIndex < $1.columnIndex }

                zip(row, row.dropFirst()).forEach { a, b in
                    XCTAssertGreaterThan(b.midiNote, a.midiNote, "Row \(rowIndex) of key \(key.label) not ascending")
                }
            }
        }
    }

    func testKeysOtherThanCAreNotEqualToCMajorInMidi() {
        let cMidis = NoteMapper.defaultPads(key: NoteMapper.supportedKeys[0]).map(\.midiNote)
        NoteMapper.supportedKeys.dropFirst().forEach { key in
            let midis = NoteMapper.defaultPads(key: key).map(\.midiNote)
            XCTAssertNotEqual(cMidis, midis, "Key \(key.label) should differ from C")
        }
    }

    func testSupportedInstrumentsExposesCompactGeneralUserGmPresets() {
        let instruments = NoteMapper.supportedInstruments
        XCTAssertEqual(["Piano", "E.Piano", "Organ", "Guitar", "Bass", "Strings", "Sax", "Flute"], instruments.map(\.label))
        XCTAssertEqual(8, instruments.count)
        XCTAssertTrue(instruments.allSatisfy { $0.bank == 0 })
        XCTAssertEqual([0, 4, 16, 24, 32, 48, 65, 73], instruments.map(\.program))
        XCTAssertEqual([nil, nil, 1_600, 1_800, 1_500, 2_200, 1_800, 1_800], instruments.map(\.holdReleaseMillis))
    }
}

private extension Array {
    func single(where predicate: (Element) throws -> Bool) rethrows -> Element? {
        let matches = try filter(predicate)
        XCTAssertEqual(1, matches.count)
        return matches.first
    }
}
