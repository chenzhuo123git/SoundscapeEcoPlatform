package icu.webird.soundscape;
import android.content.Context;
import android.net.Uri;
import android.os.*;
import java.io.*;
import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.*;

final class EvidenceWindow {
    final double start,end;final List<Prediction> predictions;
    EvidenceWindow(double s,double e,List<Prediction> p){start=s;end=e;predictions=p;}
}
final class ListeningSession {
    interface Listener{void changed(boolean layout);void failure(String message);}
    final Context context;final NotebookStore notebook;final AtlasRepository atlas;
    final Handler main=new Handler(Looper.getMainLooper());
    final ExecutorService modelQueue=Executors.newSingleThreadExecutor(),files=Executors.newSingleThreadExecutor();
    final WavRecorder recorder=new WavRecorder();
    final List<SpectralFrame> frames=Collections.synchronizedList(new ArrayList<>());
    final List<EvidenceWindow> windows=new ArrayList<>();
    final List<AudioSelection> selections=new ArrayList<>();
    final List<Prediction> legacy=new ArrayList<>();
    final AtomicInteger pending=new AtomicInteger();final AtomicLong generation=new AtomicLong();
    final float[] ring=new float[160000];int position;long samples,nextWindow;
    LocalInferenceEngine engine;Listener listener;File audio;RecordingRecord archive;
    volatile double duration;volatile boolean recording,preparing,analyzing,closed;
    int active=-1,province;String status="";int completed,dropped;
    ListeningSession(Context c,NotebookStore n,AtlasRepository a){context=c.getApplicationContext();notebook=n;atlas=a;}
    boolean busy(){return recording||preparing||analyzing;}
    boolean review(){return audio!=null&&duration>0&&!busy();}
    private void notifyChange(boolean layout){if(!closed&&listener!=null)listener.changed(layout);}
    private void error(Exception e){if(!closed&&listener!=null)listener.failure(e.getMessage()==null?e.toString():e.getMessage());}
    private void prepare()throws Exception{if(engine==null){engine=new LocalInferenceEngine(context);engine.warmUp();}}
    void cancel(){generation.incrementAndGet();preparing=false;analyzing=false;status="已取消";notifyChange(true);}
    private void reset(){generation.incrementAndGet();frames.clear();windows.clear();legacy.clear();selections.clear();active=-1;duration=0;audio=null;archive=null;completed=dropped=0;}
    boolean returnToReady(){
        if(busy()||(audio!=null&&archive==null))return false;
        reset();status="";notifyChange(true);return true;
    }
    void start(){
        if(recording){stop();return;}if(preparing){cancel();return;}
        if(province!=0){if(listener!=null)listener.failure("当前地区使用云端模型，仅支持导入音频。");return;}
        reset();long token=generation.get();preparing=true;status="模型加载与预热中";notifyChange(true);
        modelQueue.execute(()->{try{prepare();main.post(()->{if(closed||generation.get()!=token)return;preparing=false;begin(token);});}catch(Exception e){main.post(()->{if(generation.get()!=token)return;preparing=false;status="模型准备失败";error(e);notifyChange(true);});}});
    }
    private void begin(long token){
        audio=new File(context.getFilesDir(),"pending-"+UUID.randomUUID()+".wav");
        position=0;samples=0;nextWindow=160000;recording=true;status="正在持续捕捉 0–16 kHz 声景";
        try{recorder.start(audio,new WavRecorder.Listener(){
            public void onLevel(float[] x,double seconds){
                if(generation.get()!=token)return;duration=seconds;
                frames.add(SpectralFrame.from(x,seconds));append(x,token);
                main.post(()->{if(generation.get()==token)notifyChange(false);});
            }
            public void onStopped(File f,double seconds,Exception failure){main.post(()->{
                if(generation.get()!=token)return;recording=false;duration=seconds;analyzing=seconds>0;status="正在保存完整录音";notifyChange(true);
                // Enqueued after every accepted window, so archive contains all completed evidence.
                modelQueue.execute(()->{
                    List<Prediction> tail=null;Exception issue=failure;
                    try{if(seconds>0&&seconds<5)tail=engine.predict(AudioFiles.read(f,0,seconds),5);}catch(Exception e){issue=e;}
                    final List<Prediction> result=tail;final Exception err=issue;
                    main.post(()->{if(generation.get()!=token)return;if(result!=null)addWindow(0,seconds,result);finish(token,err);});
                });
            });}
        });notifyChange(true);}catch(Exception e){recording=false;status="无法开始录音";error(e);notifyChange(true);}
    }
    private void append(float[] x,long token){
        for(float v:x){ring[position]=v;position=(position+1)%ring.length;samples++;
            if(samples==nextWindow){nextWindow+=48000;if(pending.get()>=2){dropped++;continue;}
                float[] copy=new float[ring.length];System.arraycopy(ring,position,copy,0,ring.length-position);System.arraycopy(ring,0,copy,ring.length-position,position);
                double end=samples/32000.0;pending.incrementAndGet();
                modelQueue.execute(()->{try{if(generation.get()!=token)return;List<Prediction> p=engine.predict(copy,5);main.post(()->{if(generation.get()==token){addWindow(end-5,end,p);notifyChange(false);}});}catch(Exception e){main.post(()->{if(generation.get()==token)error(e);});}finally{pending.decrementAndGet();}});
            }
        }
    }
    void stop(){if(recording){status="正在结束录音…";recorder.stop();notifyChange(false);}}
    private void addWindow(double start,double end,List<Prediction> p){for(Prediction v:p){Bird b=atlas.find(v.code);if(b!=null){v.name=b.name;v.scientific=b.scientificName;}}windows.add(new EvidenceWindow(start,end,p));completed++;}
    void importAudio(Uri uri){
        if(busy())return;reset();long token=generation.get();analyzing=true;status="正在导入音频";notifyChange(true);int region=province;
        files.execute(()->{try{
            File f=new File(context.getFilesDir(),"pending-"+UUID.randomUUID()+".wav");AudioFiles.decode(context,uri,f);double seconds=AudioFiles.duration(f);
            buildFrames(f,token);
            main.post(()->{if(generation.get()!=token)return;audio=f;duration=seconds;status="正在识别";notifyChange(false);});
            modelQueue.execute(()->{Exception failure=null;
                try{
                    if(region==0){prepare();for(double t:windowStarts(seconds)){if(generation.get()!=token)return;double start=t,end=Math.min(seconds,t+5);List<Prediction> p=engine.predict(AudioFiles.read(f,start,Math.min(5,seconds-start)),5);main.post(()->{if(generation.get()==token){addWindow(start,end,p);status="正在识别 · "+completed+" 个窗口";notifyChange(false);}});if(seconds<=5)break;}}
                    else{File first=AudioFiles.slice(f,new File(context.getCacheDir(),"cloud-"+token+".wav"),0,Math.min(5,seconds),0,16000);List<Prediction> p=ApiClient.predict(first,region==1?"hainan":"guangdong");main.post(()->{if(generation.get()==token){legacy.addAll(p);}});}
                }catch(Exception e){failure=e;}
                Exception err=failure;main.post(()->{if(generation.get()==token)finish(token,err);});
            });
        }catch(Exception e){main.post(()->{if(generation.get()==token){analyzing=false;status="导入失败";error(e);notifyChange(true);}});}});
    }
    void open(RecordingRecord record){
        if(busy())return;reset();audio=notebook.audio(record);archive=record;duration=record.duration;legacy.addAll(record.birds);status="已打开完整录音";notifyChange(true);long token=generation.get();File f=audio;
        files.execute(()->{try{buildFrames(f,token);main.post(()->{if(generation.get()==token)notifyChange(false);});}catch(Exception e){main.post(()->error(e));}});
    }
    private void buildFrames(File f,long token)throws Exception{
        double seconds=AudioFiles.duration(f);
        for(double t=0;t<seconds;t+=.064){if(generation.get()!=token)return;frames.add(SpectralFrame.from(AudioFiles.read(f,t,.064),t));}
    }
    private void finish(long token,Exception issue){
        List<Prediction> evidence=aggregate(0,false);File f=audio;double seconds=duration;
        files.execute(()->{try{RecordingRecord saved=seconds>0?notebook.archive(f,seconds,evidence):null;main.post(()->{if(generation.get()!=token)return;archive=saved;if(saved!=null){audio=notebook.audio(saved);if(!audio.equals(f))f.delete();}analyzing=false;if(closed)dispose();status=issue==null?"完整录音已保存":"识别未完成，完整录音已保存";if(issue!=null)error(issue);notifyChange(true);});}
            catch(Exception e){main.post(()->{if(generation.get()!=token)return;analyzing=false;if(closed)dispose();status="归档失败，音频保留在本机";error(e);notifyChange(true);});}});
    }
    List<Prediction> aggregate(double threshold,boolean live){
        Map<String,Prediction> result=new LinkedHashMap<>();double cutoff=live?Math.max(0,duration-7):0;
        for(EvidenceWindow w:windows){for(Prediction p:w.predictions)if(p.probability>=threshold){Prediction old=result.get(p.code);if(old==null||p.probability>old.probability)result.put(p.code,p);}}
        if(windows.isEmpty()&&!recording)for(Prediction p:legacy)if(p.probability>=threshold)result.put(p.code,p);
        List<Prediction> list=new ArrayList<>(result.values());if(live)list.removeIf(p->latest(p.code,threshold)<cutoff);list.sort((a,b)->live?Double.compare(latest(b.code,threshold),latest(a.code,threshold)):Double.compare(b.probability,a.probability));return list;
    }
    double latest(String code,double threshold){double end=0;for(EvidenceWindow w:windows)for(Prediction p:w.predictions)if(p.code.equals(code)&&p.probability>=threshold)end=Math.max(end,w.end);return end;}
    List<EvidenceWindow> supporting(String code,double threshold){List<EvidenceWindow> list=new ArrayList<>();for(EvidenceWindow w:windows)for(Prediction p:w.predictions)if(p.code.equals(code)&&p.probability>=threshold){list.add(w);break;}return list;}
    void select(AudioSelection s){if(!review())return;double end=Math.min(duration,s.end);if(end<=s.start)return;AudioSelection clamped=new AudioSelection(s.start,end,s.low,s.high);selections.add(clamped);active=selections.size()-1;analyzeSelection(clamped);notifyChange(false);}
    void analyzeSelection(AudioSelection s){
        if(s.analyzing||audio==null)return;s.analyzing=true;s.error=null;s.predictions=new ArrayList<>();long token=generation.get();File f=audio;notifyChange(false);
        modelQueue.execute(()->{try{prepare();File out=new File(context.getCacheDir(),"selection-"+s.id+".wav");AudioFiles.slice(f,out,s.start,Math.min(s.end,s.start+5),s.low,s.high);List<Prediction> result=engine.predict(AudioFiles.read(out,0,5),5);
            main.post(()->{if(generation.get()!=token||!selections.contains(s))return;s.predictions=result;s.analyzing=false;notifyChange(false);});
        }catch(Exception e){main.post(()->{if(generation.get()!=token||!selections.contains(s))return;s.analyzing=false;s.error=e.getMessage();error(e);notifyChange(false);});}});
    }
    static List<Double> windowStarts(double seconds){return AudioMath.windowStarts(seconds);}
    private void dispose(){modelQueue.execute(()->{try{if(engine!=null){engine.close();engine=null;}}catch(Exception ignored){}finally{modelQueue.shutdown();files.shutdown();}});}
    void close(){closed=true;listener=null;if(recording)recorder.stop();else if(!analyzing)dispose();}
}

