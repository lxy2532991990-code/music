# HarmonyOS Porting Checklist

当前仓库已经完成第一版鸿蒙原生迁移骨架：

- DevEco Stage 工程：`harmony/TouchInstrument`
- ArkTS 页面与多点触控状态机：`entry/src/main/ets/pages/Index.ets`
- 音阶和 GM 音色映射：`entry/src/main/ets/music/NoteMapper.ets`
- Native 音频封装：`entry/src/main/ets/audio/NativeAudioEngine.ets`
- NAPI 桥：`entry/src/main/cpp/napi_bridge.cpp`
- OHAudio + TinySoundFont 引擎：`entry/src/main/cpp/audio_engine.cpp`
- SoundFont rawfile 本地副本：`entry/src/main/resources/rawfile/piano.sf2`

## 首次打开

1. 用 DevEco Studio 打开：

   ```text
   harmony/TouchInstrument
   ```

2. 在 SDK Manager 里确认 HarmonyOS SDK/NDK 已安装。

3. 如果 Sync 提示 SDK 版本不存在，修改根目录 `build-profile.json5`：

   ```json5
   "compileSdkVersion": "6.1.0(23)",
   "compatibleSdkVersion": "6.1.0(23)",
   "targetSdkVersion": "6.1.0(23)"
   ```

   如果你本机 SDK 不是 6.1.0 API 23，就改成 SDK Manager 里已安装的完整版本串。
   这些字段要保留引号。

4. 如果 DevEco 生成了签名配置，接受它对 `build-profile.json5` 的签名字段改动。

5. 连接 HarmonyOS 6.1 设备，运行 `entry`。

## 验收顺序

1. 页面横屏显示 `Touch Instrument`。
2. 21 个 pad、Key、Voice、Hold 都能点击/高亮。
3. `piano.sf2` 成功加载，状态从 `Loading voices` 变成当前音色和调号。
4. 单指按下 pad 出声。
5. 多指同时按下出声。
6. 滑动到相邻 pad 时旧音释放、新音触发。
7. Hold 开启后抬手延音，关闭后释放。
8. 切换 Key/Voice 时所有旧音停止。

## 已知需要真机收尾的点

- OHAudio 低延迟参数需要在目标设备上听感调优，尤其是 `SetFrameSizeInCallback`。
- 蓝牙耳机延迟不可避免，建议用外放或有线设备验收触感。
- DevEco/HarmonyOS SDK 的 NDK 头文件若和当前 API 有命名差异，需要按编译报错微调
  `audio_engine.cpp` 中的 OHAudio builder 调用。
- 如 ArkTS 对 `bigint` 的 native handle 类型有工程配置限制，可把 NAPI handle 包成 native
  external object；当前实现先保持简单直接。

## 更新 SoundFont

Android 和鸿蒙当前各有一份本地 `piano.sf2`。更新 Android assets 后，可运行：

```powershell
.\scripts\copy-harmony-soundfont.ps1
```
