from pathlib import Path
import hashlib,json,shutil,subprocess
r=Path(r'C:\Users\youandyourself\Documents\APP\BirdSoundAndroid')
base=Path(r'E:\鸟声App安卓开发交接_20260907')
dst=base/'Android工程'
apk=r/'app/build/manual/main/WeBird-ios-parity.apk'
log=r/'validation/phone-regression.txt'
report=log.read_text(encoding='utf-8-sig')
assert 'PASS 32 checks' in report and 'INSTRUMENTATION_CODE: -1' in report and 'FAIL ' not in report
assert log.stat().st_mtime>apk.stat().st_mtime
def sha(p):
 h=hashlib.sha256()
 with p.open('rb') as f:
  for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
 return h.hexdigest()
checks=json.loads(report.split('INSTRUMENTATION_RESULT: checks=',1)[1].splitlines()[0])
manifest=json.loads((r/'validation/build-manifest.json').read_text(encoding='utf-8'))
manifest.update(status='installed; 32 device regression checks passed; visual review completed for delivered screenshots',sha256=sha(apk),bytes=apk.stat().st_size,test_sha256=sha(r/'app/build/manual/androidTest/WeBird-regression.apk'))
manifest['source_hashes']={p.relative_to(r).as_posix():sha(p) for p in (r/'app/src').rglob('*') if p.is_file() and p.suffix in {'.java','.xml'}}
manifest['device_checks']=checks
manifest['limitations']=['No full pixel-by-pixel acceptance on all screens','Android system font/controls and OpenStreetMap differ from iOS/MapKit','No same-audio execution comparison with Apple Core ML or AVAudioUnitEQ','iOS startup animation remains to be ported']
(r/'validation/build-manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2),encoding='utf-8')
readme=(r/'README_安卓移植.md').read_text(encoding='utf-8')
readme=readme.replace('（五入口修订版，待真机验收）','（五入口修订版，已通过32项真机回归）')
readme=readme.replace('本轮 APK 已编译并通过签名校验；手机拒绝覆盖安装，尚未获得本轮设备回归或视觉验收结果。不要把此构建当作已验收的一比一复刻。','本轮 APK 已覆盖安装至 vivo V2156A（Android 11），32 项真机回归通过，包含地区切换、连续时间/时频框选分别推理、五入口、15 秒录音归档与回放。听鸟/总览/数据等真机截图见 validation/phone。尚未完成所有页面逐像素验收；系统字体、地图底图和启动动画仍存在差异，不宣称已完全一比一。')
readme=readme.replace('当前结果：尚未运行修订后的测试包（手机拒绝安装）。此前慢测试因未缓冲的测试文件写入而被主动停止；不计为通过，也不据此认定产品闪退。','当前结果：最终 APK 的 32 项真机检查通过，原始日志 validation/phone-regression.txt。vivo 会限制测试从后台启动 Activity；工具等待界面时，可用 adb shell am start -n icu.webird.soundscape/.MainActivity 显式启动。此前测试文件未缓冲和滤波阈值假设问题均已修正，不把这些测试工具问题认定为产品崩溃。')
readme+='\n最终交付 APK：交接目录/鸟声App-Android-debug.apk。SHA-256：'+manifest['sha256']+'\n'
(r/'README_安卓移植.md').write_text(readme,encoding='utf-8')
(r/'PORTING_STATUS.md').write_text('''# iOS 对齐修订 — 2026-09-08

已交付并覆盖安装五入口修订版，应用 ID icu.webird.soundscape，版本 1.1-ios-port（2）。
导航按用户 iOS 截图恢复总览、听鸟、站点、数据、图鉴，保留新版连续听鸟功能。
修正圆形顶部按钮、白色置信度滑块、红色录音标记、浮动发现面板及窄屏声谱高度。

## 已验证
- 最终 APK 顺序低内存构建及 v2/v3 签名校验通过。
- vivo V2156A / Android 11 上 32 项回归通过，原始日志 validation/phone-regression.txt。
- 包括完整 WAV 解码、44.1k 双声道转32k 单声道、时间选区原始 PCM、频段频响、M4A 编解码。
- 包括地区切换、连续两次时间/时频框选、独立 Top5、本地推理、选区外自由定位、主题与导航保留状态。
- 包括五入口点击、真实麦克风15秒连续录音、窗口推理、完整归档和实际回放。
- 包括独立测试索引的人工确认/撤回、收藏重载、损坏索引禁止覆盖。
- 真机截图保存于 validation/phone；测试自己生成的真实录音已清理，原有用户录音未清空。
- 桌面纯 Java 9 项检查通过；Java/NumPy 特征最大误差0.00020957；344/344 Core ML 权重块匹配。

## 尚存的验收边界
原用户闪退尚无原始崩溃堆栈；已修正兼容性与状态问题，最终版本的地区切换和多次框选回归未发生闪退。
同音频 Apple Core ML/ONNX 最终输出，以及 AVAudioUnitEQ 双端数值尚未核验。
Android 原生字体/控件、OpenStreetMap 地图底图与 iOS MapKit 有平台差异；尚未完成全页面逐像素验收，iOS 启动动画尚待移植。
PNG 导出及远程站点所有操作未纳入这32项自动检查，不将已实现代码等同于全部交互验收。

继续开发不得启动模拟器。构建维持内存检查与顺序执行，手机验证。
''',encoding='utf-8')
paths=[]
for tree in ['app/src/main/java','app/src/androidTest','tools']:
 paths.extend(p for p in (r/tree).rglob('*') if p.is_file())
for name in ['README_安卓移植.md','PORTING_STATUS.md','gradle.properties','validation/build-manifest.json','validation/phone-regression.txt','validation/coreml-weight-audit.json','validation/desktop/feature-comparison.json']:
 paths.append(r/name)
paths.extend(p for p in (r/'validation/phone').glob('*') if p.is_file())
for p in paths:
 t=dst/p.relative_to(r);t.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,t)
final=base/'鸟声App-Android-debug.apk'
backup=base/'鸟声App-Android-debug-修订前备份.apk'
if final.exists() and not backup.exists():shutil.copy2(final,backup)
shutil.copy2(apk,final)
assert sha(final)==manifest['sha256']
release=dst/'交付APK';release.mkdir(exist_ok=True)
shutil.copy2(apk,release/'鸟声App-五入口-20260908.apk')
# Replace the task-created pending build with the same tested package; do not touch old iOS or older Android projects.
pending=dst/'待验收构建'
if pending.exists():
 shutil.copy2(apk,pending/'鸟声App-五入口-待真机验收.apk')
 (pending/'状态说明.txt').write_text('此处包已通过32项真机功能回归。请优先使用交付APK目录或交接根目录的APK。全页面逐像素验收仍未完成。',encoding='utf-8')
print(json.dumps({'apk':str(final),'sha256':manifest['sha256'],'checks':len(checks)},ensure_ascii=False))

