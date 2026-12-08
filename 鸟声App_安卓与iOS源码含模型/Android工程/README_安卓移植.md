## 最新声谱配色：1.1.3（versionCode 5）
实时、回看和PNG导出的声谱绘图区已改为参考图的黑色背景与深蓝、紫红、橙黄热力渐变。
完整APK与测试包构建通过。USB手机尚未连接，因此1.1.3的真机截图和频段试听新增回归仍待执行。
详细记录见 validation/dark-spectrogram-palette.md。

## 最新频段试听修复：1.1.2（versionCode 4）
时频选区改为频谱级隔离。框选左上角时，同一时段位于左下角的强低频不会再混入播放；框选无信号频段时输出接近静音。
纯 Java 11 项检查、完整 APK 构建和签名检查已通过。USB 手机当前未连接，因此1.1.2尚待安装并完成新增的播放器端到端真机回归。
详细说明见 validation/frequency-selection-fix.md。
最新 APK SHA-256：ADCEF7C682D1B2DF70D44993241B21E1769A6CB1A1434B502A913823E51B6621

## 最新图标修订：1.1.1（versionCode 3）
直接复用 iOS AppIcon.appiconset/Icon-1024.png，素材字节完全一致；新增安卓自适应桌面图标及启动画面。
本次资源变化已通过完整 Gradle 构建与签名校验。已覆盖安装到 vivo V2156A，确认版本号、正常启动及系统实际图标；下方32项功能回归记录属于前一个功能修订版。
当前构建产物 app/build/outputs/apk/debug/app-debug.apk；交付位置为交接根目录/鸟声App-Android-debug.apk。
图标与版本校验记录见 validation/icon-update.json。
最新 APK SHA-256：f3fcfdf19e4bbc3972766eaf09f7dce2ba7043d4ac7ce02b1159c5ae873d81b9

# 鸟声 Android 移植（五入口修订版，已通过32项真机回归）

以用户 2026-09-08 提供的 iOS 截图为导航与听鸟布局依据：总览、听鸟、站点、数据、图鉴，默认听鸟。
交接 Swift 的 ContentView 只有三入口，但仍保留 OverviewView、DataHubView；用户已明确要求截图中的五入口，此处遵循用户要求。
连续识别、图鉴资源、音频处理和站点数据以交接 iOS Swift 源码为依据，不以旧 Android 界面代替规格。

## 当前状态
五入口及页面、圆形顶部工具按钮、胶囊导航、连续声谱、可展开置信度和上移发现面板已实现。
选区独立识别、完整音频导入与回放、WAV/M4A/PNG 导出、历史与人工确认、站点和图鉴功能已修订。
停止录音后的回看页现已直接显示返回初始界面、开始新识别和导入音频；安卓返回键也可回到初始界面，历史录音不会因此删除。此项改动已通过限内存 APK 编译和签名校验，等待手机重新连接后执行新增的界面回归。
本轮 APK 已覆盖安装至 vivo V2156A（Android 11），32 项真机回归通过，包含地区切换、连续时间/时频框选分别推理、五入口、15 秒录音归档与回放。听鸟/总览/数据等真机截图见 validation/phone。尚未完成所有页面逐像素验收；系统字体、地图底图和启动动画仍存在差异，不宣称已完全一比一。

## 模型与数值证据
江苏：481 类 WeBird ConvNeXt，32 kHz 单声道，5 秒窗口，1.5 秒步长，[1,626,256] 特征，逐类别 sigmoid。
服务器原始权重与交接 Core ML 的 344 个 FP16 权重块全部匹配（按原始权重转 FP16 后比较），报告见 validation/coreml-weight-audit.json。
Java 特征与独立 NumPy 参考实现最大绝对误差 0.00020957，报告见 validation/desktop/feature-comparison.json。
这些是权重和特征验证，不是 Apple Core ML 与 Android 同音频执行结果验证。AVAudioUnitEQ 与安卓滤波器也尚未完成双端数值对照。
海南、广东导入使用原 https://webird.icu/predict 云端接口；江苏使用本地 ONNX。未修改服务器模型。

## 构建与低内存约束
应用 ID icu.webird.soundscape，版本 1.1.3-dark-spectrogram（5），minSdk 26，compile/targetSdk 36。
Android Studio 可打开本目录。JDK 在 E:/Android Studio/jbr，SDK 在 E:/Android/Sdk。
禁止在这台电脑启动模拟器；使用已连接的安卓真机。
tools/build-low-memory.ps1 在可用内存低于 4.2 GB 时停止 Gradle，Gradle 768 MB 堆、单工作进程。
tools/build_bounded.py 供本次仅 Java 改动的增量构建：顺序执行 javac、D8（256 MB 堆）、流式打包与签名（128 MB 堆），可用内存低于 1.8 GB 时停止。
增量脚本依赖已有 Gradle 编译产物（resources/manifest/dependency DEX）及本机缓存。更改 XML、Manifest、依赖或首次从源码构建时应使用 Gradle，不能复用旧资源。
输出 app/build/manual/main/WeBird-ios-parity.apk；临时测试包 app/build/manual/androidTest/WeBird-regression.apk。
APK 约 480 MiB，主要来自本地模型和推理库，不通过替换不同模型缩小体积。

## 真机回归
临时 instrumentation 测试使用独立缓存音频和测试索引，覆盖音频解码/重采样/导出、多选区并行排队、地区切换、五入口、15 秒真实录音及回放。
完成真实录音测试后仅删除测试本身新建的录音记录，不清空应用数据。
命令：adb -s 3501925004001SQ shell am instrument -w -r icu.webird.soundscape.test/icu.webird.soundscape.ParityInstrumentation
当前结果：最终 APK 的 32 项真机检查通过，原始日志 validation/phone-regression.txt。vivo 会限制测试从后台启动 Activity；工具等待界面时，可用 adb shell am start -n icu.webird.soundscape/.MainActivity 显式启动。此前测试文件未缓冲和滤波阈值假设问题均已修正，不把这些测试工具问题认定为产品崩溃。

最终交付 APK：交接目录/鸟声App-Android-debug.apk。SHA-256：0f84ae5133a6784070eff64de20032f118acc03bc4e78d1b3488dfe6544bc224
