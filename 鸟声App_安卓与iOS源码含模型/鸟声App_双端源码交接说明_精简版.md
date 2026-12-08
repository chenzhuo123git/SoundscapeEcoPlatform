# 鸟声 App：Android 与 iOS 源码交接

这份 ZIP 给接手维护的开发者使用。请先将压缩包完整解压，再用对应的 IDE 打开工程。两端是独立工程，可以分别构建。

| 目录 | 用什么打开 | 包内版本 |
| --- | --- | --- |
| `Android工程/` | Android Studio，打开含 `settings.gradle.kts` 的目录 | Java；听鸟、站点、图鉴、总览、数据五个入口；含录音回看流程修复 |
| `iOS工程/` | macOS 上的 Xcode，打开 `SoundscapeEcoPlatform.xcodeproj` | Swift / SwiftUI；当前快照实际显示听鸟、站点、图鉴三个入口 |

包内包含两个工程、Android 的运行用 ONNX 和 iOS 的 Core ML 模型。为减小体积，未包含重复的 ONNX、原始训练权重、转换副本、APK、构建缓存和签名文件；这些文件仍在交付方的原始工程中。请完整解压后打开工程。工程内旧说明与辅助脚本属于历史资料，部分引用了本机路径或未打包的原始模型，请以本文和工程源码为准。

## Android：打开和构建

1. 用支持 Android Gradle Plugin 9.2.1 的 Android Studio 打开 `Android工程/`。配置 Gradle JDK 17 或以上，在 SDK Manager 安装 Android SDK 36、Build Tools 36.0.0。项目已附 Gradle 9.6.1 Wrapper；首次同步需联网下载 Gradle 和依赖。[AGP 9.2 官方兼容性说明](https://developer.android.com/build/releases/agp-9-2-0-release-notes)。
2. 同步成功后选择 `app` 运行。也可以在工程根目录执行 `gradlew.bat :app:assembleDebug`（Windows PowerShell 用 `./gradlew.bat`）或 `./gradlew :app:assembleDebug`（macOS/Linux；若解压后脚本不可执行，先运行 `chmod +x gradlew`）。调试包在 `app/build/outputs/apk/debug/`。
3. 应用 ID 为 `icu.webird.soundscape`，最低支持 Android 8.0（API 26）。连接真机后允许麦克风权限；正式发布时使用项目所有者授权的签名方式。不要用新的签名直接覆盖现有用户安装。

`app/src/main/java/icu/webird/soundscape/` 下的主要入口：

| 文件 | 职责 |
| --- | --- |
| `MainActivity.java` | 页面导航、录音回看操作、播放器 |
| `ListeningSession.java` | 录音会话、音频导入、识别调度、归档与回到初始状态 |
| `SpectrogramView.java` / `AudioFiles.java` | 声谱显示与选区、音频处理及导出 |
| `LocalInferenceEngine.java` / `ApiClient.java` | 江苏本地推理、云端识别请求 |
| `NotebookStore.java` / `Pages.java` | 本地录音记录和其他页面 |

录音流程修复对应 Android 源码提交 `8c54c90`。停止录音后，回看页可以播放、返回初始界面、开始新识别或导入音频；系统返回键也会回到初始听鸟页，已归档的录音仍在历史中。相应设备回归用例在 `app/src/androidTest/`。

## iOS：打开和构建

1. 在 macOS 用 Xcode 16 或兼容的更新版本打开 `iOS工程/SoundscapeEcoPlatform.xcodeproj`，选择 `SoundscapeEcoPlatform` target。工程的最低部署目标为 iOS 16.0，使用 Swift 5 语言模式。
2. 真机测试时，在 **Signing & Capabilities** 选择有权限的开发团队；若只是内部测试且无原 Bundle ID 权限，可使用独立的测试 Bundle ID。要延续既有发行版本，沿用原应用的标识和授权签名。当前工程 Bundle ID 为 `com.soundscape.ecoplatform`。
3. 用真机验收麦克风录音和识别。首次录音需授权麦克风；只通过模拟器构建不足以确认真机的录音和推理行为。

`iOS工程/SoundscapeEcoPlatform/` 下的入口：`SoundscapeEcoPlatformApp.swift` 是应用入口和界面；`ContinuousBirdRecorder.swift` 处理录音与音频；`LocalBirdInference.swift` 负责 Core ML 与音频特征；`BirdNotebook.swift` 管理归档和图册；`StationRepositories.swift` 与 `AtlasRepository.swift` 分别负责站点和图鉴数据。

## 模型和网络依赖

| 平台 | 包内模型 | 用途 |
| --- | --- | --- |
| Android | `Android工程/app/src/main/assets/webird_jiangsu.onnx` | 江苏本地识别使用的 ONNX 模型。模型转换或再训练需要的原始权重不包含在精简包内。 |
| iOS | `iOS工程/SoundscapeEcoPlatform/ModelResources/JiangsuWeBirdConvNeXt.mlmodelc/` | 江苏本地识别使用的已编译 Core ML 模型，整个目录需一起保留。 |

两端的 `webird_labels.json` 和 `webird_mel_filter_f32.bin` 已随包提供，分别是标签顺序和音频预处理矩阵。不要用不匹配的标签或模型做验收。

海南、广东的识别请求、远程监测站点及部分在线图像或地图依赖外部服务。此 ZIP 只包含客户端，不含后端源码或账号。服务不可用时，先核对网络和源码中的服务配置。若要公开分发，需核实随包图鉴图片和其他第三方素材的授权。

## 接手后先验收这几项

1. 在真机首次启动并授予麦克风权限；江苏连续录音、停止和识别结果能正常完成。
2. Android 停止录音后，验证回看页三个入口和系统返回键；回到初始页后，从历史记录重新打开刚才的录音。
3. 导入一段已授权的真实鸟声，验证声谱和回放。框选同一时段的不同频段试听，确认没有把未选频段的声音一起播出。
4. 联网时单独验证海南、广东导入识别及站点；按发布需要另测签名、升级安装和历史数据保留。

本次交付检查的是源码、工程入口、模型文件和压缩包内容。未使用这份交接包重新执行双端构建或真机验收。
