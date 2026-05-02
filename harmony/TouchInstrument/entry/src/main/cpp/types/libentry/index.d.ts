declare const nativeAudio: {
  create(): bigint;
  release(handle: bigint): void;
  loadSoundFont(handle: bigint, data: Uint8Array | ArrayBuffer): boolean;
  noteOn(handle: bigint, midiNote: number, velocity: number): void;
  noteOff(handle: bigint, midiNote: number): void;
  setInstrument(handle: bigint, bank: number, program: number): void;
  stopAll(handle: bigint): void;
};

export default nativeAudio;
