import nativeAudio from 'libentry.so';

export interface AudioEngine {
  loadSoundFont(soundFontBytes: Uint8Array): Promise<boolean>;
  noteOn(midiNote: number, velocity: number): void;
  noteOff(midiNote: number): void;
  setInstrument(bank: number, program: number): void;
  stopAll(): void;
  release(): void;
}

export class NativeAudioEngine implements AudioEngine {
  private handle: bigint = 0n;

  constructor() {
    this.handle = nativeAudio.create();
  }

  async loadSoundFont(soundFontBytes: Uint8Array): Promise<boolean> {
    if (this.handle === 0n) {
      return false;
    }
    return nativeAudio.loadSoundFont(this.handle, soundFontBytes);
  }

  noteOn(midiNote: number, velocity: number): void {
    if (this.handle === 0n) {
      return;
    }
    nativeAudio.noteOn(this.handle, midiNote, velocity);
  }

  noteOff(midiNote: number): void {
    if (this.handle === 0n) {
      return;
    }
    nativeAudio.noteOff(this.handle, midiNote);
  }

  setInstrument(bank: number, program: number): void {
    if (this.handle === 0n) {
      return;
    }
    nativeAudio.setInstrument(this.handle, bank, program);
  }

  stopAll(): void {
    if (this.handle === 0n) {
      return;
    }
    nativeAudio.stopAll(this.handle);
  }

  release(): void {
    if (this.handle === 0n) {
      return;
    }
    nativeAudio.release(this.handle);
    this.handle = 0n;
  }
}
