package icu.webird.soundscape;

import android.content.Context;
import ai.onnxruntime.OnnxTensor;
import ai.onnxruntime.OrtEnvironment;
import ai.onnxruntime.OrtSession;
import org.json.JSONArray;
import java.io.BufferedInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.FloatBuffer;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

final class LocalInferenceEngine implements AutoCloseable {
    static final int RATE=32000, WINDOW=160000, FFT=2048, HOP=256, MEL=256, FRAMES=626;
    private final OrtEnvironment env;
    private final OrtSession session;
    private final float[] mel;
    private final String[] labels;

    LocalInferenceEngine(Context context) throws Exception {
        if (!assetExists(context, "webird_jiangsu.onnx")) throw new IllegalStateException("安卓本地模型未安装");
        File model = new File(context.getNoBackupFilesDir(), "webird_jiangsu.onnx");
        long expectedLength;try(android.content.res.AssetFileDescriptor fd=context.getAssets().openFd("webird_jiangsu.onnx")){expectedLength=fd.getLength();}
        if (!model.isFile() || model.length()!=expectedLength) {
            File temporary=new File(model.getParentFile(),"webird_jiangsu.partial");
            copyAsset(context,"webird_jiangsu.onnx",temporary);
            if(temporary.length()!=expectedLength)throw new java.io.IOException("模型文件复制不完整");
            java.nio.file.Files.move(temporary.toPath(),model.toPath(),java.nio.file.StandardCopyOption.REPLACE_EXISTING);
        }
        labels = readLabels(context);
        byte[] mb = readAll(context.getAssets().open("webird_mel_filter_f32.bin"));
        if (mb.length != 1025*MEL*4) throw new IllegalStateException("Mel 滤波矩阵尺寸异常");
        FloatBuffer fb=ByteBuffer.wrap(mb).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer(); mel=new float[1025*MEL]; fb.get(mel);
        env=OrtEnvironment.getEnvironment(); OrtSession.SessionOptions options=new OrtSession.SessionOptions();
        options.setOptimizationLevel(OrtSession.SessionOptions.OptLevel.BASIC_OPT); options.setInterOpNumThreads(1); options.setMemoryPatternOptimization(false); options.setIntraOpNumThreads(2);
        session=env.createSession(model.getAbsolutePath(), options); options.close();
    }
    void warmUp() throws Exception { predict(new float[WINDOW],1); }
    List<Prediction> predictWav(File wav, int topK) throws Exception { return predict(readWav(wav),topK); }
    List<Prediction> predict(float[] samples, int topK) throws Exception {
        float[] feature=features(samples);
        try(OnnxTensor tensor=OnnxTensor.createTensor(env,FloatBuffer.wrap(feature),new long[]{1,FRAMES,MEL});
            OrtSession.Result result=session.run(java.util.Collections.singletonMap(session.getInputNames().iterator().next(),tensor))) {
            Object value=result.get(0).getValue(); float[] logits;
            if(value instanceof float[][]) logits=((float[][])value)[0]; else logits=(float[])value;
            List<Prediction> list=new ArrayList<>();
            for(int i=0;i<Math.min(labels.length,logits.length);i++){Prediction p=new Prediction();p.code=labels[i];p.name=labels[i];p.probability=1.0/(1.0+Math.exp(-logits[i]));list.add(p);}
            list.sort(Comparator.comparingDouble((Prediction p)->p.probability).reversed());
            return new ArrayList<>(list.subList(0,Math.min(Math.max(1,topK),list.size())));
        }
    }
    float[] features(float[] input){return AudioMath.features(input,mel);}
    static void fft(float[] re,float[] im){AudioMath.fft(re,im);}
    private static float[] readWav(File f)throws Exception{return AudioFiles.read(f,0,5);}
    private static String[] readLabels(Context c)throws Exception{JSONArray a=new JSONArray(new String(readAll(c.getAssets().open("webird_labels.json")),StandardCharsets.UTF_8));String[] x=new String[a.length()];for(int i=0;i<x.length;i++)x[i]=a.getString(i);return x;}
    private static boolean assetExists(Context c,String n){try(InputStream ignored=c.getAssets().open(n)){return true;}catch(Exception e){return false;}}
    private static byte[] readAll(InputStream in)throws Exception{try(in;ByteArrayOutputStream out=new ByteArrayOutputStream()){byte[] b=new byte[32768];int n;while((n=in.read(b))>=0)out.write(b,0,n);return out.toByteArray();}}
    private static void copyAsset(Context c,String n,File f)throws Exception{try(InputStream in=c.getAssets().open(n);FileOutputStream out=new FileOutputStream(f)){byte[] b=new byte[1024*1024];int k;while((k=in.read(b))>=0)out.write(b,0,k);}}
    public void close() throws Exception { session.close(); }
}
