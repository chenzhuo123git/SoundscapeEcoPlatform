from pathlib import Path
import json,hashlib,zipfile,datetime,shutil
r=Path(r'C:\Users\youandyourself\Documents\APP\BirdSoundAndroid')
apk=r/'app/build/manual/main/WeBird-ios-parity.apk'
test=r/'app/build/manual/androidTest/WeBird-regression.apk'
def sha(p):
    h=hashlib.sha256()
    with p.open('rb') as f:
        for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
    return h.hexdigest()
with zipfile.ZipFile(apk) as z:
    dex=b''.join(z.read(n) for n in z.namelist() if n.endswith('.dex'))
    assert b'refreshActivity' in dex and b'overview' in dex and b'dataHub' in dex
sources={p.relative_to(r).as_posix():sha(p) for p in (r/'app/src').rglob('*') if p.is_file() and p.suffix in {'.java','.xml'}}
record={'date':'2026-09-08','status':'build-and-signature-verified; device-install-rejected; device-regression-pending','apk':str(apk),'bytes':apk.stat().st_size,'sha256':sha(apk),'test_sha256':sha(test),'source_hashes':sources,'build':'tools/build_bounded.py; sequential javac and D8 max heap 256MB, apksigner 128MB; no emulator','resources':'unchanged Gradle-compiled APK resource/asset/native-library template','visual_authority':'User iOS screenshot: 总览/听鸟/站点/数据/图鉴 + continuous listening','phone':'vivo V2156A Android 11'}
(r/'validation/build-manifest.json').write_text(json.dumps(record,ensure_ascii=False,indent=2),encoding='utf-8')
(r/'README_安卓移植.md').write_text('''# 鸟声 Android 移植（五入口修订版，待真机验收）

以用户 2026-09-08 提供的 iOS 截图为导航与听鸟布局依据：总览、听鸟、站点、数据、图鉴，默认听鸟。
交接 Swift 的 ContentView 只有三入口，但仍保留 OverviewView、DataHubView；用户已明确要求截图中的五入口，此处遵循用户要求。
连续识别、图鉴资源、音频处理和站点数据以交接 iOS Swift 源码为依据，不以旧 Android 界面代替规格。

## 当前状态
五入口及页面、圆形顶部工具按钮、胶囊导航、连续声谱、可展开置信度和上移发现面板已实现。
选区独立识别、完整音频导入与回放、WAV/M4A/PNG 导出、历史与人工确认、站点和图鉴功能已修订。
本轮 APK 已编译并通过签名校验；手机拒绝覆盖安装，尚未获得本轮设备回归或视觉验收结果。不要把此构建当作已验收的一比一复刻。

## 模型与数值证据
江苏：481 类 WeBird ConvNeXt，32 kHz 单声道，5 秒窗口，1.5 秒步长，[1,626,256] 特征，逐类别 sigmoid。
服务器原始权重与交接 Core ML 的 344 个 FP16 权重块全部匹配（按原始权重转 FP16 后比较），报告见 validation/coreml-weight-audit.json。
Java 特征与独立 NumPy 参考实现最大绝对误差 0.00020957，报告见 validation/desktop/feature-comparison.json。
这些是权重和特征验证，不是 Apple Core ML 与 Android 同音频执行结果验证。AVAudioUnitEQ 与安卓滤波器也尚未完成双端数值对照。
海南、广东导入使用原 https://webird.icu/predict 云端接口；江苏使用本地 ONNX。未修改服务器模型。

## 构建与低内存约束
应用 ID icu.webird.soundscape，版本 1.1-ios-port（2），minSdk 26，compile/targetSdk 36。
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
当前结果：尚未运行修订后的测试包（手机拒绝安装）。此前慢测试因未缓冲的测试文件写入而被主动停止；不计为通过，也不据此认定产品闪退。
''',encoding='utf-8')
(r/'PORTING_STATUS.md').write_text('''# iOS 对齐进度 — 2026-09-08

产品依据：用户最新 iOS 截图的五入口 + 交接 Swift 源码中的听鸟/站点/数据/图鉴实现。三入口说明已被用户最新要求覆盖。

已完成代码与构建：
- 五入口，总览/数据源码内容，听鸟连续声谱、三主题、置信度控件、浮动发现面板、胶囊导航。
- 模型预热后开始录音，有限推理队列，过期结果隔离，实时证据和淡出。
- 完整音频解码/回放、自由进度、多时间/时频选区、各自推理与过滤试听。
- WAV/M4A 与三种 PNG 导出；原子索引归档、录音恢复、人工确认/撤回与图册。
- 图鉴离线缩略图和分布回退、硬件站点地图/会话/录音分页与详情。
- Android 11 不支持的 InputStream.readAllBytes/readNBytes 调用已移除。
- 顺序 256 MB 堆构建完成，APK v2/v3 签名验证通过。详细源文件与 APK 哈希：validation/build-manifest.json。
- 桌面纯 Java 9 项检查通过；特征对照最大误差 0.00020957；Core ML 344/344 权重块匹配。

尚未完成验收：
- 手机拒绝更新 APK 和临时测试包，需要解锁后确认安装，再运行设备回归。
- 本轮五入口截图、真实麦克风与模型、连续框选、Android 11 codec、回放及导出仍待真机结果。
- 原用户报告的闪退尚未取得具体崩溃堆栈；兼容性和状态缺陷已修正，但不能据此声称原问题已被真机验证解决。
- 不具备 Apple 执行环境，Core ML 与 ONNX 的同音频最终输出、AVAudioUnitEQ 双端数值仍未验证。
- 原生 Android 字体/系统控件及 OpenStreetMap 与 iOS MapKit 底图存在平台差异；未完成全页面逐像素验收。
- iOS 启动动画等细节仍需继续核对，不将“能编译”视为完整一比一复刻。

禁止再次开启高内存模拟器。后续只用 USB 手机验证。
''',encoding='utf-8')
# Remove only our accidental launch-transition screenshot; no user attachment is touched.
bad=r/'validation/phone-home-initial.png'
if bad.exists():bad.unlink()
print(json.dumps({k:record[k] for k in ('bytes','sha256','status')},ensure_ascii=False))

