from pathlib import Path
import subprocess, zipfile, shutil, re, sys, json, time, ctypes
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'app/build/manual'
JAVA=Path(r'E:\Android Studio\jbr\bin')
SDK=Path(r'E:\Android\Sdk')
BT=SDK/'build-tools/36.0.0'
CACHE=Path.home()/'.gradle/caches/9.6.1/transforms'
JARS=list(CACHE.glob('*/transformed/*/jars/classes.jar'))
ANDROID=SDK/'platforms/android-36/android.jar'
R=ROOT/'app/build/intermediates/compile_and_runtime_r_class_jar/debug/processDebugResources/R.jar'
class Memory(ctypes.Structure):
    _fields_=[('length',ctypes.c_ulong),('load',ctypes.c_ulong),('total',ctypes.c_ulonglong),('avail',ctypes.c_ulonglong),('pageTotal',ctypes.c_ulonglong),('pageAvail',ctypes.c_ulonglong),('virtTotal',ctypes.c_ulonglong),('virtAvail',ctypes.c_ulonglong),('ext',ctypes.c_ulonglong)]
def run(args):
    m=Memory();m.length=ctypes.sizeof(m);ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(m))
    if m.avail < 1800*1024*1024: raise RuntimeError('Available memory below 1800 MB; stopped before launching compiler.')
    print('STEP:', Path(str(args[0])).name, 'freeMB=',m.avail//1024//1024, flush=True)
    subprocess.run([str(x) for x in args],check=True,cwd=ROOT)
def compile_kind(kind):
    out=BUILD/kind;out.mkdir(parents=True,exist_ok=True)
    classes=out/'classes'; classes.mkdir(exist_ok=True)
    # Only remove our generated class files, never user sources.
    for f in classes.rglob('*.class'):f.unlink()
    src=list((ROOT/f'app/src/{kind}/java').rglob('*.java'))
    if kind=='main':src += list((ROOT/'app/build/generated/source/buildConfig/debug').rglob('*.java'))
    cp=[ANDROID,*JARS,R]
    if kind=='androidTest':cp.append(BUILD/'main/classes')
    normalized=out/'sources';normalized.mkdir(exist_ok=True)
    staged=[]
    for i,s in enumerate(src):
        target=normalized/str(i)/s.name;target.parent.mkdir(exist_ok=True)
        target.write_text(s.read_text(encoding='utf-8-sig'),encoding='utf-8')
        staged.append(target)
    args=['-encoding','UTF-8','-source','17','-target','17','-nowarn','-cp',';'.join(map(str,cp)),'-d',str(classes),*map(str,staged)]
    argfile=out/'javac.args'
    argfile.write_text('\n'.join('"'+x.replace('\\','/')+'"' for x in args),encoding='utf-8')
    run([JAVA/'javac.exe','-J-Xmx256m','-J-XX:ActiveProcessorCount=1','@'+str(argfile)])
    jar=out/'project.jar'
    with zipfile.ZipFile(jar,'w',zipfile.ZIP_DEFLATED) as z:
        for f in classes.rglob('*.class'):z.write(f,f.relative_to(classes).as_posix())
    dex=out/'dex';dex.mkdir(exist_ok=True)
    for f in dex.glob('*.dex'):f.unlink()
    inputs=[jar]
    if kind=='main':inputs.extend([R,ROOT/'app/build/intermediates/dex/debug/mergeExtDexDebug/classes.dex'])
    d8=[JAVA/'java.exe','-Xmx256m','-XX:ActiveProcessorCount=1','-cp',BT/'lib/d8.jar','com.android.tools.r8.D8','--debug','--min-api','26','--lib',ANDROID,'--output',dex]
    if kind=='androidTest':d8.extend(['--classpath',BUILD/'main/project.jar'])
    run([*d8,*inputs])
    template=ROOT/('app/build/outputs/apk/debug/app-debug.apk' if kind=='main' else 'app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk')
    unsigned=out/'unsigned.apk'; aligned=out/'aligned.apk'
    print('STEP: streaming APK packaging',kind,flush=True)
    with zipfile.ZipFile(template) as zi,zipfile.ZipFile(unsigned,'w',allowZip64=True) as zo:
        for item in zi.infolist():
            n=item.filename
            if re.fullmatch(r'classes\d*\.dex',n) or (n.startswith('META-INF/') and (n.endswith(('.SF','.RSA','.DSA')) or n=='META-INF/MANIFEST.MF')):continue
            with zi.open(item) as fi,zo.open(item,'w',force_zip64=item.file_size>2**31) as fo:shutil.copyfileobj(fi,fo,1024*1024)
        for f in sorted(dex.glob('*.dex')):zo.write(f,f.name,compress_type=zipfile.ZIP_DEFLATED)
    run([BT/'zipalign.exe','-P','16','-f','4',unsigned,aligned])
    final=out/('WeBird-ios-parity.apk' if kind=='main' else 'WeBird-regression.apk')
    signer=[JAVA/'java.exe','-Xmx128m','-XX:ActiveProcessorCount=1','-jar',BT/'lib/apksigner.jar']
    run([*signer,'sign','--ks',Path.home()/'.android/debug.keystore','--ks-key-alias','androiddebugkey','--ks-pass','pass:android','--key-pass','pass:android','--out',final,aligned])
    run([*signer,'verify','--verbose',final])
    print('APK:',final,'bytes=',final.stat().st_size,flush=True)
BUILD.mkdir(parents=True,exist_ok=True)
for kind in (sys.argv[1:] or ['main','androidTest']):compile_kind(kind)

