import { common } from '@kit.AbilityKit';
import { NativeAudioEngine } from '../audio/NativeAudioEngine';
import {
  InstrumentPreset,
  MusicKey,
  NoteMapper,
  NotePad
} from '../music/NoteMapper';

interface Point {
  x: number;
  y: number;
}

interface Rect {
  left: number;
  top: number;
  right: number;
  bottom: number;
}

interface PadArea {
  pad: NotePad;
  center: Point;
  radius: number;
}

interface KeyArea {
  key: MusicKey;
  index: number;
  rect: Rect;
}

interface InstrumentArea {
  instrument: InstrumentPreset;
  index: number;
  rect: Rect;
}

interface SustainArea {
  rect: Rect;
}

interface ActiveVoice {
  padId: number;
  midiNote: number;
}

interface SustainedVoice {
  midiNote: number;
  timerId?: number;
}

const PAD_HIT_RADIUS_MULTIPLIER: number = 1.35;
const PAD_HIT_MIN_EXTRA: number = 24;
const SOUND_FONT_FILE: string = 'piano.sf2';

function coerceIn(value: number, min: number, max: number): number {
  return Math.min(Math.max(value, min), max);
}

function contains(rect: Rect, point: Point): boolean {
  return point.x >= rect.left && point.x <= rect.right && point.y >= rect.top && point.y <= rect.bottom;
}

function rectCenterX(rect: Rect): number {
  return (rect.left + rect.right) / 2;
}

function rectCenterY(rect: Rect): number {
  return (rect.top + rect.bottom) / 2;
}

function rgba(r: number, g: number, b: number, a: number): string {
  return `rgba(${r}, ${g}, ${b}, ${a})`;
}

@Entry
@Component
struct Index {
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);
  private audioEngine?: NativeAudioEngine;
  private keys: MusicKey[] = NoteMapper.supportedKeys;
  private instruments: InstrumentPreset[] = NoteMapper.supportedInstruments;
  private voices: Map<number, ActiveVoice> = new Map();
  private sustainedVoices: SustainedVoice[] = [];
  private pads: NotePad[] = NoteMapper.defaultPads(NoteMapper.supportedKeys[0]);
  private padLayout: PadArea[] = [];
  private keyLayout: KeyArea[] = [];
  private instrumentLayout: InstrumentArea[] = [];
  private sustainArea?: SustainArea;
  private boardWidth: number = 0;
  private boardHeight: number = 0;

  @State private selectedKeyIndex: number = 0;
  @State private selectedInstrumentIndex: number = 0;
  @State private activePadIds: number[] = [];
  @State private sustainOn: boolean = false;
  @State private isReady: boolean = false;
  @State private loadError: string = '';

  aboutToAppear(): void {
    this.audioEngine = new NativeAudioEngine();
    this.loadSoundFont();
  }

  aboutToDisappear(): void {
    this.clearSustainedVoices(false);
    this.audioEngine?.stopAll();
    this.audioEngine?.release();
    this.audioEngine = undefined;
  }

  build() {
    Stack() {
      Canvas(this.ctx)
        .width('100%')
        .height('100%')
        .onReady(() => {
          this.rebuildLayout();
          this.draw();
        })
        .onAreaChange((_oldArea: Area, newArea: Area) => {
          this.boardWidth = Number(newArea.width);
          this.boardHeight = Number(newArea.height);
          this.rebuildLayout();
          this.redrawLater();
        })
        .onTouch((event: TouchEvent) => {
          this.handleTouchEvent(event);
        })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#0B1118')
  }

  private async loadSoundFont(): Promise<void> {
    try {
      const context = getContext(this) as common.UIAbilityContext;
      const bytes = await context.resourceManager.getRawFileContent(SOUND_FONT_FILE);
      const ok = await this.audioEngine?.loadSoundFont(bytes);
      this.isReady = ok === true;
      if (!this.isReady) {
        this.loadError = 'Audio renderer failed';
      }
      const selected = this.instruments[this.selectedInstrumentIndex];
      this.audioEngine?.setInstrument(selected.bank, selected.program);
    } catch (error) {
      this.isReady = false;
      this.loadError = `${error}`;
    }
    this.redrawLater();
  }

  private handleTouchEvent(event: TouchEvent): void {
    if (!event.changedTouches) {
      return;
    }

    for (const touch of event.changedTouches) {
      const point: Point = { x: touch.x, y: touch.y };
      const id = touch.id;
      const velocity = this.velocityFromPressure(Number(touch.pressure));
      if (event.type === TouchType.Down) {
        this.handleDown(id, point, velocity);
      } else if (event.type === TouchType.Move) {
        this.handleMove(id, point, velocity);
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.handleUp(id);
      }
    }

    this.publishActivePads();
    this.draw();
  }

  private handleDown(id: number, point: Point, velocity: number): void {
    if (this.sustainArea && contains(this.sustainArea.rect, point)) {
      this.sustainOn = !this.sustainOn;
      if (!this.sustainOn) {
        this.clearSustainedVoices(true);
      }
      return;
    }

    const key = this.hitKey(point);
    if (key) {
      this.selectKey(key.index);
      return;
    }

    const instrument = this.hitInstrument(point);
    if (instrument) {
      this.selectInstrument(instrument.index);
      return;
    }

    const pad = this.hitPad(point);
    if (pad && this.isReady) {
      this.voices.set(id, { padId: pad.pad.id, midiNote: pad.pad.midiNote });
      this.audioEngine?.noteOn(pad.pad.midiNote, velocity);
    }
  }

  private handleMove(id: number, point: Point, velocity: number): void {
    const existing = this.voices.get(id);
    if (!existing) {
      return;
    }

    const hitPad = this.hitPad(point);
    if (existing.padId === hitPad?.pad.id) {
      return;
    }

    this.releaseVoice(existing);
    if (hitPad && this.isReady) {
      this.voices.set(id, { padId: hitPad.pad.id, midiNote: hitPad.pad.midiNote });
      this.audioEngine?.noteOn(hitPad.pad.midiNote, velocity);
    } else {
      this.voices.delete(id);
    }
  }

  private handleUp(id: number): void {
    const existing = this.voices.get(id);
    if (!existing) {
      return;
    }

    this.releaseVoice(existing);
    this.voices.delete(id);
  }

  private releaseVoice(voice: ActiveVoice): void {
    if (this.sustainOn) {
      this.sustainReleasedVoice(voice.midiNote);
    } else {
      this.audioEngine?.noteOff(voice.midiNote);
    }
  }

  private sustainReleasedVoice(midiNote: number): void {
    const selected = this.instruments[this.selectedInstrumentIndex];
    const sustained: SustainedVoice = { midiNote };
    this.sustainedVoices.push(sustained);
    if (selected.holdReleaseMillis !== undefined) {
      sustained.timerId = setTimeout(() => {
        const index = this.sustainedVoices.indexOf(sustained);
        if (index >= 0) {
          this.sustainedVoices.splice(index, 1);
          this.audioEngine?.noteOff(midiNote);
        }
      }, selected.holdReleaseMillis);
    }
  }

  private clearSustainedVoices(sendNoteOff: boolean): void {
    this.sustainedVoices.forEach((voice: SustainedVoice) => {
      if (voice.timerId !== undefined) {
        clearTimeout(voice.timerId);
      }
      if (sendNoteOff) {
        this.audioEngine?.noteOff(voice.midiNote);
      }
    });
    this.sustainedVoices = [];
  }

  private selectKey(index: number): void {
    if (index === this.selectedKeyIndex) {
      return;
    }
    this.audioEngine?.stopAll();
    this.voices.clear();
    this.clearSustainedVoices(false);
    this.selectedKeyIndex = index;
    this.pads = NoteMapper.defaultPads(this.keys[this.selectedKeyIndex]);
    this.rebuildLayout();
  }

  private selectInstrument(index: number): void {
    if (index === this.selectedInstrumentIndex) {
      return;
    }
    this.audioEngine?.stopAll();
    this.voices.clear();
    this.clearSustainedVoices(false);
    this.selectedInstrumentIndex = index;
    const selected = this.instruments[this.selectedInstrumentIndex];
    this.audioEngine?.setInstrument(selected.bank, selected.program);
  }

  private publishActivePads(): void {
    const ids: number[] = [];
    this.voices.forEach((voice: ActiveVoice) => ids.push(voice.padId));
    this.activePadIds = ids;
  }

  private velocityFromPressure(pressure: number): number {
    const safe = Number.isFinite(pressure) && pressure > 0 ? pressure : 0.6;
    return coerceIn(safe, 0.35, 1.0);
  }

  private rebuildLayout(): void {
    if (this.boardWidth <= 0 || this.boardHeight <= 0) {
      return;
    }
    this.padLayout = this.buildPadLayout();
    this.keyLayout = this.buildKeySelectorLayout();
    this.instrumentLayout = this.buildInstrumentSelectorLayout();
    this.sustainArea = this.buildSustainLayout();
  }

  private buildPadLayout(): PadArea[] {
    const radius = coerceIn(Math.min(this.boardHeight * 0.105, this.boardWidth / 18), 48, 110);
    const leftGutter = Math.max(this.boardWidth * 0.067 + radius * 1.68 + 18, radius + 18);
    const rightPadding = radius + 18;
    const gridWidth = this.boardWidth - leftGutter - rightPadding;
    const columnStep = gridWidth / 6;
    const rowYs = [this.boardHeight * 0.40, this.boardHeight * 0.63, this.boardHeight * 0.84];

    return this.pads.map((pad: NotePad): PadArea => {
      return {
        pad,
        center: {
          x: leftGutter + columnStep * pad.columnIndex,
          y: rowYs[pad.rowIndex]
        },
        radius
      };
    });
  }

  private buildKeySelectorLayout(): KeyArea[] {
    const totalWidth = coerceIn(this.boardWidth * 0.52, 420, 820);
    const height = coerceIn(this.boardHeight * 0.047, 34, 46);
    const gap = coerceIn(this.boardWidth * 0.006, 6, 12);
    const buttonWidth = (totalWidth - gap * (this.keys.length - 1)) / this.keys.length;
    const left = this.boardWidth - this.boardWidth * 0.055 - totalWidth;
    const top = this.boardHeight * 0.064;

    return this.keys.map((key: MusicKey, index: number): KeyArea => {
      const x = left + index * (buttonWidth + gap);
      return {
        key,
        index,
        rect: { left: x, top, right: x + buttonWidth, bottom: top + height }
      };
    });
  }

  private buildInstrumentSelectorLayout(): InstrumentArea[] {
    const columns = 4;
    const totalWidth = coerceIn(this.boardWidth * 0.52, 420, 820);
    const height = coerceIn(this.boardHeight * 0.045, 32, 44);
    const gapX = coerceIn(this.boardWidth * 0.008, 8, 14);
    const gapY = coerceIn(this.boardHeight * 0.010, 6, 10);
    const buttonWidth = (totalWidth - gapX * (columns - 1)) / columns;
    const left = this.boardWidth - this.boardWidth * 0.055 - totalWidth;
    const top = this.boardHeight * 0.135;

    return this.instruments.map((instrument: InstrumentPreset, index: number): InstrumentArea => {
      const row = Math.floor(index / columns);
      const column = index % columns;
      const x = left + column * (buttonWidth + gapX);
      const y = top + row * (height + gapY);
      return {
        instrument,
        index,
        rect: { left: x, top: y, right: x + buttonWidth, bottom: y + height }
      };
    });
  }

  private buildSustainLayout(): SustainArea {
    const width = coerceIn(this.boardWidth * 0.115, 120, 190);
    const height = coerceIn(this.boardHeight * 0.058, 40, 56);
    const left = this.boardWidth * 0.055;
    const top = this.boardHeight * 0.195;
    return {
      rect: { left, top, right: left + width, bottom: top + height }
    };
  }

  private hitPad(point: Point): PadArea | undefined {
    let closest: PadArea | undefined = undefined;
    let closestDistanceSquared = Number.POSITIVE_INFINITY;
    for (const area of this.padLayout) {
      const dx = point.x - area.center.x;
      const dy = point.y - area.center.y;
      const distanceSquared = dx * dx + dy * dy;
      const hitRadius = Math.max(area.radius * PAD_HIT_RADIUS_MULTIPLIER, area.radius + PAD_HIT_MIN_EXTRA);
      if (distanceSquared <= hitRadius * hitRadius && distanceSquared < closestDistanceSquared) {
        closest = area;
        closestDistanceSquared = distanceSquared;
      }
    }
    return closest;
  }

  private hitKey(point: Point): KeyArea | undefined {
    return this.keyLayout.find((area: KeyArea) => contains(area.rect, point));
  }

  private hitInstrument(point: Point): InstrumentArea | undefined {
    return this.instrumentLayout.find((area: InstrumentArea) => contains(area.rect, point));
  }

  private redrawLater(): void {
    setTimeout(() => this.draw(), 0);
  }

  private draw(): void {
    if (this.boardWidth <= 0 || this.boardHeight <= 0) {
      return;
    }

    const ctx = this.ctx;
    ctx.clearRect(0, 0, this.boardWidth, this.boardHeight);
    this.drawBackground(ctx);
    this.drawHeader(ctx);
    this.drawKeySelector(ctx);
    this.drawInstrumentSelector(ctx);
    if (this.sustainArea) {
      this.drawSustainButton(ctx, this.sustainArea);
    }
    this.drawRowLabels(ctx);
    this.padLayout.forEach((area: PadArea) => {
      this.drawPad(ctx, area, this.activePadIds.includes(area.pad.id));
    });
  }

  private drawBackground(ctx: CanvasRenderingContext2D): void {
    const gradient = ctx.createLinearGradient(0, 0, 0, this.boardHeight);
    gradient.addColorStop(0, '#121926');
    gradient.addColorStop(0.54, '#1C2530');
    gradient.addColorStop(1, '#0B1118');
    ctx.fillStyle = gradient;
    ctx.fillRect(0, 0, this.boardWidth, this.boardHeight);

    ctx.strokeStyle = rgba(255, 255, 255, 0.055);
    ctx.lineWidth = 1;
    for (let i = 0; i < 7; i += 1) {
      const y = this.boardHeight * (0.29 + i * 0.085);
      ctx.beginPath();
      ctx.moveTo(this.boardWidth * 0.05, y);
      ctx.lineTo(this.boardWidth * 0.96, y);
      ctx.stroke();
    }
  }

  private drawHeader(ctx: CanvasRenderingContext2D): void {
    const selectedKey = this.keys[this.selectedKeyIndex];
    const selectedInstrument = this.instruments[this.selectedInstrumentIndex];
    ctx.textBaseline = 'middle';
    ctx.textAlign = 'left';
    ctx.fillStyle = '#FFFFFF';
    ctx.font = `700 ${coerceIn(this.boardHeight * 0.045, 22, 36)}px sans-serif`;
    ctx.fillText('Touch Instrument', this.boardWidth * 0.055, this.boardHeight * 0.105);

    ctx.fillStyle = rgba(255, 255, 255, 0.72);
    ctx.font = `${coerceIn(this.boardHeight * 0.024, 13, 20)}px sans-serif`;
    const status = this.isReady
      ? `${selectedInstrument.label} - ${selectedKey.label} major`
      : this.loadError.length > 0 ? this.loadError : 'Loading voices';
    ctx.fillText(status, this.boardWidth * 0.058, this.boardHeight * 0.15);
  }

  private drawKeySelector(ctx: CanvasRenderingContext2D): void {
    const first = this.keyLayout[0];
    if (!first) {
      return;
    }

    ctx.textBaseline = 'middle';
    ctx.textAlign = 'right';
    ctx.fillStyle = rgba(255, 255, 255, 0.72);
    ctx.font = `${coerceIn(this.boardHeight * 0.018, 10, 14)}px sans-serif`;
    ctx.fillText('Key', first.rect.left - this.boardWidth * 0.012, rectCenterY(first.rect));

    ctx.textAlign = 'center';
    ctx.font = `700 ${coerceIn(this.boardHeight * 0.024, 14, 20)}px sans-serif`;
    this.keyLayout.forEach((area: KeyArea) => {
      const selected = area.index === this.selectedKeyIndex;
      const fill = selected ? '#40D6C8' : this.isReady ? rgba(255, 255, 255, 0.12) : rgba(255, 255, 255, 0.06);
      const stroke = selected ? rgba(255, 255, 255, 0.45) : rgba(255, 255, 255, 0.18);
      this.fillRoundRect(ctx, area.rect, (area.rect.bottom - area.rect.top) * 0.42, fill, stroke, 1.5);
      ctx.fillStyle = '#FFFFFF';
      ctx.fillText(area.key.label, rectCenterX(area.rect), rectCenterY(area.rect));
    });
  }

  private drawInstrumentSelector(ctx: CanvasRenderingContext2D): void {
    const first = this.instrumentLayout[0];
    if (!first) {
      return;
    }

    ctx.textBaseline = 'middle';
    ctx.textAlign = 'right';
    ctx.fillStyle = rgba(255, 255, 255, 0.72);
    ctx.font = `${coerceIn(this.boardHeight * 0.018, 10, 14)}px sans-serif`;
    ctx.fillText('Voice', first.rect.left - this.boardWidth * 0.012, rectCenterY(first.rect));

    ctx.textAlign = 'center';
    ctx.font = `700 ${coerceIn(this.boardHeight * 0.021, 12, 17)}px sans-serif`;
    this.instrumentLayout.forEach((area: InstrumentArea) => {
      const selected = area.index === this.selectedInstrumentIndex;
      const fill = selected ? '#E0B048' : this.isReady ? rgba(255, 255, 255, 0.11) : rgba(255, 255, 255, 0.055);
      const stroke = selected ? rgba(255, 255, 255, 0.42) : rgba(255, 255, 255, 0.17);
      this.fillRoundRect(ctx, area.rect, (area.rect.bottom - area.rect.top) * 0.38, fill, stroke, 1.5);
      ctx.fillStyle = '#FFFFFF';
      ctx.fillText(area.instrument.label, rectCenterX(area.rect), rectCenterY(area.rect));
    });
  }

  private drawSustainButton(ctx: CanvasRenderingContext2D, area: SustainArea): void {
    const rect = area.rect;
    const height = rect.bottom - rect.top;
    this.fillRoundRect(
      ctx,
      rect,
      height * 0.42,
      this.sustainOn ? '#E0B048' : rgba(255, 255, 255, 0.10),
      this.sustainOn ? rgba(255, 255, 255, 0.55) : rgba(255, 255, 255, 0.22),
      1.5
    );

    const dotRadius = height * 0.18;
    const dotCenter: Point = { x: rect.left + height * 0.58, y: rectCenterY(rect) };
    ctx.beginPath();
    ctx.fillStyle = this.sustainOn ? '#3A2400' : rgba(255, 255, 255, 0.45);
    ctx.arc(dotCenter.x, dotCenter.y, dotRadius, 0, Math.PI * 2);
    ctx.fill();

    ctx.textBaseline = 'middle';
    ctx.textAlign = 'center';
    ctx.fillStyle = this.sustainOn ? '#2A1A00' : rgba(255, 255, 255, 0.80);
    ctx.font = `700 ${coerceIn(height * 0.42, 14, 20)}px sans-serif`;
    const textCenterX = (dotCenter.x + rect.right) / 2 + dotRadius * 0.4;
    ctx.fillText(this.sustainOn ? 'Hold ON' : 'Hold', textCenterX, rectCenterY(rect));
  }

  private drawRowLabels(ctx: CanvasRenderingContext2D): void {
    const rows: Map<number, PadArea[]> = new Map();
    this.padLayout.forEach((area: PadArea) => {
      const row = rows.get(area.pad.rowIndex) ?? [];
      row.push(area);
      rows.set(area.pad.rowIndex, row);
    });

    ctx.textBaseline = 'middle';
    rows.forEach((areas: PadArea[]) => {
      const first = areas[0];
      const x = this.boardWidth * 0.067;
      const y = first.center.y;
      ctx.beginPath();
      ctx.strokeStyle = rgba(255, 255, 255, 0.07);
      ctx.lineWidth = 2;
      ctx.arc(x, y, first.radius * 0.68, 0, Math.PI * 2);
      ctx.stroke();

      ctx.textAlign = 'center';
      ctx.fillStyle = rgba(255, 255, 255, 0.87);
      ctx.font = `700 ${coerceIn(this.boardHeight * 0.034, 18, 28)}px sans-serif`;
      ctx.fillText(first.pad.rowLabel, x, y - first.radius * 0.06);
      ctx.fillStyle = rgba(255, 255, 255, 0.57);
      ctx.font = `${coerceIn(this.boardHeight * 0.022, 12, 18)}px sans-serif`;
      ctx.fillText(first.pad.noteName, x, y + first.radius * 0.40);
    });
  }

  private drawPad(ctx: CanvasRenderingContext2D, area: PadArea, isActive: boolean): void {
    const radius = isActive ? area.radius * 1.08 : area.radius;
    const center = area.center;

    if (isActive) {
      ctx.beginPath();
      ctx.fillStyle = rgba(64, 214, 200, 0.40);
      ctx.arc(center.x, center.y, radius * 1.35, 0, Math.PI * 2);
      ctx.fill();
    }

    ctx.beginPath();
    ctx.fillStyle = isActive ? '#E9FFFA' : rgba(245, 246, 238, 0.87);
    ctx.arc(center.x, center.y, radius, 0, Math.PI * 2);
    ctx.fill();

    ctx.strokeStyle = isActive ? '#40D6C8' : rgba(61, 214, 199, 0.40);
    ctx.lineWidth = radius * 0.08;
    ctx.stroke();

    ctx.beginPath();
    ctx.strokeStyle = rgba(255, 255, 255, 0.38);
    ctx.lineWidth = 1.5;
    ctx.arc(center.x, center.y, radius * 0.72, 0, Math.PI * 2);
    ctx.stroke();

    this.drawPadText(ctx, area, isActive);
  }

  private drawPadText(ctx: CanvasRenderingContext2D, area: PadArea, isActive: boolean): void {
    const center = area.center;
    const color = isActive ? '#176B66' : '#227C79';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillStyle = color;
    ctx.font = `700 ${area.radius * 0.78}px sans-serif`;
    ctx.fillText(`${area.pad.degree}`, center.x, center.y - area.radius * 0.03);

    ctx.font = `700 ${area.radius * 0.21}px sans-serif`;
    ctx.fillText(area.pad.solfege, center.x, center.y + area.radius * 0.34);

    ctx.fillStyle = rgba(22, 37, 36, 0.69);
    ctx.font = `${area.radius * 0.19}px sans-serif`;
    ctx.fillText(area.pad.noteName, center.x, center.y + area.radius * 0.58);
  }

  private fillRoundRect(
    ctx: CanvasRenderingContext2D,
    rect: Rect,
    radius: number,
    fill: string | CanvasGradient,
    stroke?: string,
    lineWidth: number = 1
  ): void {
    const r = Math.min(radius, (rect.right - rect.left) / 2, (rect.bottom - rect.top) / 2);
    ctx.beginPath();
    ctx.moveTo(rect.left + r, rect.top);
    ctx.lineTo(rect.right - r, rect.top);
    ctx.quadraticCurveTo(rect.right, rect.top, rect.right, rect.top + r);
    ctx.lineTo(rect.right, rect.bottom - r);
    ctx.quadraticCurveTo(rect.right, rect.bottom, rect.right - r, rect.bottom);
    ctx.lineTo(rect.left + r, rect.bottom);
    ctx.quadraticCurveTo(rect.left, rect.bottom, rect.left, rect.bottom - r);
    ctx.lineTo(rect.left, rect.top + r);
    ctx.quadraticCurveTo(rect.left, rect.top, rect.left + r, rect.top);
    ctx.closePath();
    ctx.fillStyle = fill;
    ctx.fill();
    if (stroke) {
      ctx.strokeStyle = stroke;
      ctx.lineWidth = lineWidth;
      ctx.stroke();
    }
  }
}
