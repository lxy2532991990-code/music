# Touch Instrument

一个横屏触摸乐器原型，包含 Android 版和原生 iPadOS 迁移版。

- Android 版：Kotlin + Jetpack Compose Canvas + Oboe + TinySoundFont。
- iPadOS 版：SwiftUI 外壳 + UIKit 多点触控绘制面板 + AVAudioEngine / AVAudioUnitSampler。
- 交互：3 行 x 7 列音垫、12 个大调、8 个 GM 音色、Hold/Sustain、多点触控、压力/力度 fallback。

## SoundFont 准备

仓库不提交 `piano.sf2`，因为它是较大的二进制采样文件。clone 到新机器后，需要手动下载一个 `.sf2` SoundFont，并保存为：

```text
app/src/main/assets/piano.sf2
```

推荐下载：

- GeneralUser GS 官方页面：https://www.schristiancollins.com/generaluser.php

下载后解压，找到 `.sf2` 文件，将它重命名为 `piano.sf2` 并放到上面的路径。Android 和 iPadOS 工程都会读取这个同一个文件。

## Android 构建

Windows 本机已经配套了项目内工具脚本：

```powershell
.\scripts\build-debug.ps1
```

构建产物：

```text
app/build/outputs/apk/debug/app-debug.apk
```

连接 Android 设备并开启 USB 调试后安装：

```powershell
.\scripts\install-debug.ps1
```

在 Mac/Linux 上构建 Android 版时，需要自行安装 JDK 17、Android SDK 和 NDK，然后使用：

```bash
./gradlew assembleDebug
```

## iPadOS 工程

在 Mac 上 clone 后，先补齐 `app/src/main/assets/piano.sf2`，再打开：

```text
ios/TouchInstrument/TouchInstrument.xcodeproj
```

用 USB 连接 iPad 后，可在 Xcode 里选择真机运行。首次真机运行需要在 Xcode 里设置 Apple Team，并在 iPad 上开启 Developer Mode。

更多 iPadOS 说明见：

```text
ios/TouchInstrument/README.md
```

## 代码结构

```text
app/                    Android app
app/src/main/cpp/       Oboe + TinySoundFont native audio engine
app/src/main/java/      Android Kotlin UI/audio bridge/music model
ios/TouchInstrument/    Native iPadOS app
scripts/                Windows Android build/install scripts
```

## 注意

- `.tools/`、`.android-sdk/`、`.gradle/`、`app/build/` 等都是本机构建工具或缓存，不需要提交。
- `app/src/main/assets/piano.sf2` 被 `.gitignore` 忽略；换机器后需要重新下载或手动拷贝。
