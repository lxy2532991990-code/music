# Touch Instrument

一个安卓横屏触摸钢琴原型，基于 Oboe 低延迟音频 + TinySoundFont SF2 采样回放。

- 横屏全屏，21 个圆形音垫（3 行 × 7 列），覆盖低/中/高三个八度
- 多点触控，支持力度（依赖设备压力感应）
- 七个调（C/D/E/F/G/A/B 大调）一键切换
- Sustain 切换按钮，模拟钢琴右踏板：抬手指后音继续延长
- Oboe LowLatency + Exclusive sharing 模式 → 触发延迟 ≈10–20 ms
- 真实钢琴采样来自用户提供的 SF2 SoundFont 文件

## 构建前准备

构建之前需要手动放两个**未入库**的文件：

1. **TinySoundFont 头文件**
   从 https://github.com/schellingb/TinySoundFont 下载 `tsf.h`，保存到：
   ```
   app/src/main/cpp/third_party/tsf.h
   ```

2. **钢琴 SoundFont**
   找一个 `.sf2` 文件保存到：
   ```
   app/src/main/assets/piano.sf2
   ```
   常见选择见 [`app/src/main/assets/README.md`](app/src/main/assets/README.md)。

少了任何一个，构建会在编译 native 层时直接失败（`#error` 或 `tsf.h: No such file`）。

## 构建

JDK / Gradle / Android SDK / NDK 都在项目目录内，不依赖系统 PATH。

```powershell
.\scripts\build-debug.ps1
```

构建产物：

```text
app/build/outputs/apk/debug/app-debug.apk
```

连接安卓设备并开启 USB 调试后：

```powershell
.\scripts\install-debug.ps1
```

## 架构

```
┌──────────────────────────────────────────────────────────────┐
│  Compose UI                                                  │
│  ├─ InstrumentScreen ─ touch dispatch / sustain bookkeeping  │
│  └─ InstrumentBoard  ─ Canvas: pads, key selector, Hold btn  │
└────────────┬─────────────────────────────────────────────────┘
             │ AudioEngine.noteOn(midi, velocity) / noteOff(midi)
┌────────────▼─────────────────────────────────────────────────┐
│  OboeAudioEngine.kt  ─ JNI proxy                             │
└────────────┬─────────────────────────────────────────────────┘
             │ JNI (jni_bridge.cpp)
┌────────────▼─────────────────────────────────────────────────┐
│  AudioEngine (C++)                                           │
│  ├─ Lock-free SPSC ring buffer (control → audio thread)      │
│  ├─ Oboe AudioStreamCallback                                 │
│  └─ TinySoundFont — SF2 parsing + polyphony + ADSR + mixing  │
└──────────────────────────────────────────────────────────────┘
```

Sustain（延音踏板）在 Kotlin 侧实现：踏板按下时，抬手不立即调 `noteOff`，而是把 midi 加入
`sustainedMidis`；踏板抬起时一次性 drain 该列表。这样既保留了 TSF 单实例的简洁，又不依赖
SF2 内置的 CC 64 行为。
