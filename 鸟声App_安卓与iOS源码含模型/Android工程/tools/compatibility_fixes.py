from pathlib import Path
root=Path(r'C:\Users\youandyourself\Documents\APP\BirdSoundAndroid')
src=root/'app/src/main/java/icu/webird/soundscape'
p=src/'NotebookStore.java';s=p.read_text(encoding='utf-8-sig')
s=s.replace('final class NotebookStore {','''final class NotebookStore {
    private static NotebookStore shared;
    static synchronized NotebookStore shared(Context context){if(shared==null)shared=new NotebookStore(context.getApplicationContext());return shared;}
    private static byte[] readIndex(InputStream in)throws IOException{
        ByteArrayOutputStream out=new ByteArrayOutputStream();byte[] b=new byte[8192];int n;
        while((n=in.read(b))>=0){if(out.size()+n>32*1024*1024)throw new IOException("录音索引超过安全读取大小");out.write(b,0,n);}
        return out.toByteArray();
    }
''')
s=s.replace('in.readAllBytes()','readIndex(in)')
p.write_text(s,encoding='utf-8')
p=src/'MainActivity.java';s=p.read_text(encoding='utf-8-sig').replace('notebook=new NotebookStore(this);','notebook=NotebookStore.shared(this);')
p.write_text(s,encoding='utf-8')
p=src/'LocalInferenceEngine.java';s=p.read_text(encoding='utf-8-sig')
s=s.replace('Map.of(session.getInputNames().iterator().next(),tensor)','java.util.Collections.singletonMap(session.getInputNames().iterator().next(),tensor)')
start=s.index('    private static float[] readWav(');end=s.index('    private static String[] readLabels',start)
s=s[:start]+'    private static float[] readWav(File f)throws Exception{return AudioFiles.read(f,0,5);}\n'+s[end:]
s=s.replace('if (!model.isFile() || model.length() < 1_000_000) copyAsset(context, "webird_jiangsu.onnx", model);','''long expectedLength;try(android.content.res.AssetFileDescriptor fd=context.getAssets().openFd("webird_jiangsu.onnx")){expectedLength=fd.getLength();}
        if (!model.isFile() || model.length()!=expectedLength) {
            File temporary=new File(model.getParentFile(),"webird_jiangsu.partial");
            copyAsset(context,"webird_jiangsu.onnx",temporary);
            if(temporary.length()!=expectedLength)throw new java.io.IOException("模型文件复制不完整");
            java.nio.file.Files.move(temporary.toPath(),model.toPath(),java.nio.file.StandardCopyOption.REPLACE_EXISTING);
        }''')
p.write_text(s,encoding='utf-8')
test=root/'app/src/androidTest/AndroidManifest.xml'
test.write_text('<manifest xmlns:android="http://schemas.android.com/apk/res/android"><application android:label="鸟声回归测试（临时）" /></manifest>',encoding='utf-8')
print('Android 8–12 file API compatibility fixed; singleton index and atomic model installation added')

