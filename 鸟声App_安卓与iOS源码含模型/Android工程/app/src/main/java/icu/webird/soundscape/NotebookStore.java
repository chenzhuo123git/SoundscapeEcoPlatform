package icu.webird.soundscape;
import android.content.Context;
import android.util.AtomicFile;
import org.json.JSONArray;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.*;

final class NotebookStore {
    private static NotebookStore shared;
    static synchronized NotebookStore shared(Context context){if(shared==null)shared=new NotebookStore(context.getApplicationContext());return shared;}
    private static byte[] readIndex(InputStream in)throws IOException{
        ByteArrayOutputStream out=new ByteArrayOutputStream();byte[] b=new byte[8192];int n;
        while((n=in.read(b))>=0){if(out.size()+n>32*1024*1024)throw new IOException("录音索引超过安全读取大小");out.write(b,0,n);}
        return out.toByteArray();
    }

    private final File root;private final AtomicFile index;
    private List<RecordingRecord> records=new ArrayList<>();String loadError;
    NotebookStore(Context context){
        root=new File(context.getFilesDir(),"recordings");root.mkdirs();index=new AtomicFile(new File(root,"index.json"));
        if(index.getBaseFile().exists())try(FileInputStream in=index.openRead()){
            JSONArray a=new JSONArray(new String(readIndex(in),StandardCharsets.UTF_8));List<RecordingRecord> loaded=new ArrayList<>();
            for(int i=0;i<a.length();i++)loaded.add(RecordingRecord.fromJson(a.getJSONObject(i)));records=loaded;
        }catch(Exception e){loadError="录音索引无法读取，已保留原文件并暂停写入："+e.getMessage();}
    }
    synchronized List<RecordingRecord> all(){List<RecordingRecord> copy=new ArrayList<>();for(RecordingRecord r:records)copy.add(RecordingRecord.fromJson(r.toJson()));return copy;}
    synchronized Set<String> confirmedCodes(){Set<String>s=new HashSet<>();for(RecordingRecord r:records)s.addAll(r.confirmedCodes);return s;}
    synchronized RecordingRecord archive(File source,double duration,List<Prediction> birds)throws Exception{
        if(loadError!=null)throw new IOException(loadError);
        for(RecordingRecord existing:records)if(existing.sourceName.equals(source.getName()))return RecordingRecord.fromJson(existing.toJson());
        String name=UUID.randomUUID()+".wav";File dst=new File(root,name);copy(source,dst);
        RecordingRecord r=new RecordingRecord();r.id=UUID.randomUUID().toString();r.sourceName=source.getName();r.audioFile=name;r.duration=duration;
        r.created=new SimpleDateFormat("yyyy-MM-dd HH:mm",Locale.CHINA).format(new Date());r.title="听鸟 "+r.created;r.birds.addAll(birds);
        List<RecordingRecord> next=new ArrayList<>(records);next.add(0,r);save(next);records=next;return RecordingRecord.fromJson(r.toJson());
    }
    synchronized void recoverPending(Context context)throws Exception {
        if(loadError!=null)return;
        File[] pending=context.getFilesDir().listFiles((dir,name)->name.startsWith("pending-")&&name.endsWith(".wav"));
        if(pending==null)return;
        for(File f:pending){
            if(f.length()<=44)continue;
            WavRecorder.writeHeader(f,(f.length()-44)/2);
            archive(f,AudioFiles.duration(f),new ArrayList<>());
            f.delete();
        }
    }
    synchronized void update(RecordingRecord r){
        List<RecordingRecord> next=new ArrayList<>(records);for(int i=0;i<next.size();i++)if(next.get(i).id.equals(r.id)){next.set(i,RecordingRecord.fromJson(r.toJson()));break;}
        try{save(next);records=next;}catch(Exception e){throw new IllegalStateException("保存失败："+e.getMessage(),e);}
    }
    synchronized void delete(RecordingRecord r)throws Exception{
        List<RecordingRecord> next=new ArrayList<>(records);next.removeIf(x->x.id.equals(r.id));save(next);records=next;
        File f=audio(r);if(f.exists()&&!f.delete())throw new IOException("记录已移除，但音频清理未完成");
    }
    File audio(RecordingRecord r){return new File(root,r.audioFile);}
    private void save(List<RecordingRecord> next)throws Exception{
        if(loadError!=null)throw new IOException(loadError);JSONArray a=new JSONArray();for(RecordingRecord r:next)a.put(r.toJson());
        FileOutputStream out=null;try{out=index.startWrite();out.write(a.toString().getBytes(StandardCharsets.UTF_8));index.finishWrite(out);}catch(Exception e){if(out!=null)index.failWrite(out);throw e;}
    }
    static void copy(File src,File dst)throws Exception{
        try(FileInputStream in=new FileInputStream(src);FileOutputStream out=new FileOutputStream(dst)){byte[] b=new byte[32768];int n;while((n=in.read(b))>=0)out.write(b,0,n);out.getFD().sync();}
    }
}
