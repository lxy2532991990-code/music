export interface NotePad {
  id: number;
  rowIndex: number;
  columnIndex: number;
  degree: number;
  rowLabel: string;
  solfege: string;
  noteName: string;
  midiNote: number;
}

export interface MusicKey {
  label: string;
  rootOffset: number;
}

export interface InstrumentPreset {
  label: string;
  bank: number;
  program: number;
  holdReleaseMillis?: number;
}

interface RowSpec {
  label: string;
  baseMidi: number;
}

export class NoteMapper {
  static readonly COLUMNS: number = 7;

  private static readonly majorScaleOffsets: number[] = [0, 2, 4, 5, 7, 9, 11];
  private static readonly solfege: string[] = ['Do', 'Re', 'Mi', 'Fa', 'Sol', 'La', 'Si'];
  private static readonly chromaticNoteNames: string[] = [
    'C',
    'C#',
    'D',
    'D#',
    'E',
    'F',
    'F#',
    'G',
    'G#',
    'A',
    'A#',
    'B'
  ];

  static readonly supportedKeys: MusicKey[] = [
    { label: 'C', rootOffset: 0 },
    { label: 'C#', rootOffset: 1 },
    { label: 'D', rootOffset: 2 },
    { label: 'D#', rootOffset: 3 },
    { label: 'E', rootOffset: 4 },
    { label: 'F', rootOffset: 5 },
    { label: 'F#', rootOffset: 6 },
    { label: 'G', rootOffset: 7 },
    { label: 'G#', rootOffset: 8 },
    { label: 'A', rootOffset: 9 },
    { label: 'A#', rootOffset: 10 },
    { label: 'B', rootOffset: 11 }
  ];

  static readonly supportedInstruments: InstrumentPreset[] = [
    { label: 'Piano', bank: 0, program: 0 },
    { label: 'E.Piano', bank: 0, program: 4 },
    { label: 'Organ', bank: 0, program: 16, holdReleaseMillis: 1600 },
    { label: 'Guitar', bank: 0, program: 24, holdReleaseMillis: 1800 },
    { label: 'Bass', bank: 0, program: 32, holdReleaseMillis: 1500 },
    { label: 'Strings', bank: 0, program: 48, holdReleaseMillis: 2200 },
    { label: 'Sax', bank: 0, program: 65, holdReleaseMillis: 1800 },
    { label: 'Flute', bank: 0, program: 73, holdReleaseMillis: 1800 }
  ];

  static defaultPads(key: MusicKey = NoteMapper.supportedKeys[0]): NotePad[] {
    const rows: RowSpec[] = [
      { label: 'HIGH', baseMidi: 72 },
      { label: 'MID', baseMidi: 60 },
      { label: 'LOW', baseMidi: 48 }
    ];

    const pads: NotePad[] = [];
    rows.forEach((row: RowSpec, rowIndex: number) => {
      NoteMapper.majorScaleOffsets.forEach((offset: number, columnIndex: number) => {
        const midiNote = row.baseMidi + key.rootOffset + offset;
        pads.push({
          id: rowIndex * NoteMapper.COLUMNS + columnIndex,
          rowIndex,
          columnIndex,
          degree: columnIndex + 1,
          rowLabel: row.label,
          solfege: NoteMapper.solfege[columnIndex],
          noteName: `${NoteMapper.midiToName(midiNote)}${NoteMapper.midiToOctave(midiNote)}`,
          midiNote
        });
      });
    });
    return pads;
  }

  private static midiToName(midiNote: number): string {
    return NoteMapper.chromaticNoteNames[NoteMapper.floorMod(midiNote, 12)];
  }

  private static midiToOctave(midiNote: number): number {
    return Math.floor(midiNote / 12) - 1;
  }

  private static floorMod(value: number, other: number): number {
    return ((value % other) + other) % other;
  }
}
