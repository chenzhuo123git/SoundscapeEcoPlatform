package icu.webird.soundscape;
import android.app.*;
import android.content.*;
import android.graphics.*;
import android.net.Uri;
import android.os.*;
import android.view.*;
import android.view.accessibility.AccessibilityNodeInfo;
import java.io.*;
import java.nio.*;
import java.util.*;
import org.json.*;

public final class ParityInstrumentation extends Instrumentation {
    final List<String> passed=new ArrayList<>();MainActivity activity;
    void check(boolean ok,String name){if(!ok)throw new AssertionError(name);passed.add(name);Bundle b=new Bundle();b.putString("stream","PASS "+name+"\n");sendStatus(0,b);}
    @Override public void onCreate(Bundle arguments){super.onCreate(arguments);start();}
    @Override public void onStart(){
        Bundle report=new Bundle();
        try{
            Context target=getTargetContext();File dir=new File(target.getCacheDir(),"parity");dir.mkdirs();
            File source=new File(dir,"stereo44100.wav");writeStereo(source);
            File mono=AudioFiles.decode(target,Uri.fromFile(source),new File(dir,"decoded.wav"));
            check(Math.abs(AudioFiles.duration(mono)-12.2)<.001,"stereo WAV decode: full duration 12.2s");
            float[] actual=AudioFiles.read(mono,0,5);double peak=0;
            for(int i=0;i<actual.length;i++){double pos=i*44100.0/32000;int lo=(int)pos;double f=pos-lo;double wanted=sample(lo)*(1-f)+sample(lo+1)*f;peak=Math.max(peak,Math.abs(actual[i]-wanted));}
            check(peak<.00007,"44.1k stereo to 32k mono linear resampling max error "+peak);
            check(ListeningSession.windowStarts(12.2).equals(Arrays.asList(0.0,1.5,3.0,4.5,6.0,7.5)),"tail window matches iOS");
            check(ListeningSession.windowStarts(.2).equals(Arrays.asList(0.0)),"short recording padded as one window");
            check(SpectrogramView.heatColor(0)==0xff000006&&SpectrogramView.heatColor(1)==0xffffd86a,"spectrogram heat palette uses black-to-yellow reference endpoints");
            File slice=AudioFiles.slice(mono,new File(dir,"slice.wav"),2,3.25,0,16000);
            check(Math.abs(AudioFiles.duration(slice)-1.25)<.0001,"selection WAV duration and boundaries");
            float[] cropped=AudioFiles.read(slice,0,1.25),expected=AudioFiles.read(mono,2,1.25);check(Arrays.equals(cropped,expected),"time-only export preserves original PCM");
            File band=AudioFiles.slice(mono,new File(dir,"band.wav"),0,5,2400,3600);float[] filtered=AudioFiles.read(band,0,5);
            double low=tone(filtered,3000)/tone(actual,3000),high=tone(filtered,5000)/tone(actual,5000);
            check(low>.90&&high<.001,"frequency preview keeps selected tone and rejects out-of-band tone: "+low+", "+high);
            float[] quiet=AudioMath.bandpass(actual,8000,10000);
            check(rms(quiet)<rms(actual)*.001,"empty visual frequency band is effectively silent");
            File m4a=AudioFiles.m4a(slice,new File(dir,"slice.m4a"));File decoded=AudioFiles.decode(target,Uri.fromFile(m4a),new File(dir,"aac-decoded.wav"));
            check(Math.abs(AudioFiles.duration(decoded)-1.25)<.15,"M4A encode/decode produces playable selection");
            Context testContext=new ContextWrapper(target){public File getFilesDir(){File f=new File(dir,"store");f.mkdirs();return f;}};
            NotebookStore store=new NotebookStore(testContext);Prediction bird=new Prediction();bird.code="test";bird.name="测试鸟种";bird.probability=.8;
            RecordingRecord record=store.archive(mono,12.2,Arrays.asList(bird));check(store.confirmedCodes().isEmpty(),"model candidates are not automatically collected");
            record.confirmedCodes.add("test");record.localSite="测试地点";record.note="测试备注";record.favorite=true;store.update(record);
            NotebookStore reloaded=new NotebookStore(testContext);check(reloaded.confirmedCodes().contains("test")&&reloaded.all().get(0).favorite,"atomic archive reload and manual confirmation");
            record.confirmedCodes.clear();store.update(record);check(store.confirmedCodes().isEmpty(),"confirmation withdrawal");
            File corrupt=new File(testContext.getFilesDir(),"recordings/index.json");try(FileOutputStream out=new FileOutputStream(corrupt)){out.write("broken-index".getBytes());}
            NotebookStore broken=new NotebookStore(testContext);boolean rejected=false;try{broken.update(record);}catch(IllegalStateException e){rejected=true;}check(rejected&&corrupt.length()==12,"damaged index protected from overwrite");
            // Restore only test-owned index for repeatability.
            corrupt.delete();new File(testContext.getFilesDir(),"recordings/index.json.bak").delete();
            Intent intent=new Intent(target,MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);activity=(MainActivity)startActivitySync(intent);waitForIdleSync();snapshot(new File(dir,"listening-home.png"));
            runOnMainSync(()->activity.chooseRegion());SystemClock.sleep(250);
            AccessibilityNodeInfo root=getUiAutomation().getRootInActiveWindow();List<AccessibilityNodeInfo> options=root.findAccessibilityNodeInfosByText("海南 · 337 种");
            check(!options.isEmpty(),"region selection dialog opens");
            options.get(0).performAction(AccessibilityNodeInfo.ACTION_CLICK);waitForIdleSync();check(activity.session.province==1,"region choice changes without crash");
            for(double t=0;t<12.2;t+=.064)activity.session.frames.add(SpectralFrame.from(AudioFiles.read(mono,t,.064),t));
            runOnMainSync(()->{activity.session.province=0;activity.session.audio=mono;activity.session.duration=12.2;activity.showListen();});waitForIdleSync();
            AudioSelection silentBand=new AudioSelection(0,2,8000,10000);File preview=new File(target.getCacheDir(),"preview-"+silentBand.id+".wav");
            runOnMainSync(()->activity.previewSelection(silentBand));long previewDeadline=SystemClock.elapsedRealtime()+15000;
            while((!preview.exists()||activity.playerPath==null)&&SystemClock.elapsedRealtime()<previewDeadline)SystemClock.sleep(50);
            check(preview.exists()&&preview.getAbsolutePath().equals(activity.playerPath),"preview player opens frequency-filtered file");
            check(rms(AudioFiles.read(preview,0,2))<rms(actual)*.001,"preview playback of empty frequency box is effectively silent");
            runOnMainSync(()->activity.stopPlayback());
            // Two draws while the first inference is still queued, including a reversed time-frequency box.
            draw(.08f,.2f,.3f,.8f);draw(.7f,.8f,.4f,.3f);
            check(activity.session.selections.size()==2,"consecutive selections accumulate without disabling drawing");
            long deadline=SystemClock.elapsedRealtime()+180000;
            while(activity.session.selections.stream().anyMatch(s->s.analyzing)&&SystemClock.elapsedRealtime()<deadline)SystemClock.sleep(250);
            check(activity.session.selections.stream().noneMatch(s->s.analyzing||s.error!=null),"both selections finish independent local inference");
            check(activity.session.selections.stream().allMatch(s->s.predictions.size()==5),"selection Top5 retained separately");snapshot(new File(dir,"multiple-selections.png"));
            runOnMainSync(()->{activity.activate(0);activity.seek(9);});check(Math.abs(activity.playTime-9)<.01,"free seek can leave active selection");
            runOnMainSync(()->{activity.theme=2;activity.showListen();activity.navigate(2);activity.navigate(0);});check(activity.session.selections.size()==2,"theme and tab changes preserve recording and selections");
            LocalInferenceEngine engine=activity.session.engine;
            float[] features=engine.features(actual);
            try(FileOutputStream out=new FileOutputStream(new File(dir,"features.f32"))){ByteBuffer b=ByteBuffer.allocate(features.length*4).order(ByteOrder.LITTLE_ENDIAN);b.asFloatBuffer().put(features);out.write(b.array());}
            List<Prediction> probabilities=engine.predict(actual,481);JSONArray scores=new JSONArray();for(Prediction p:probabilities)scores.put(new JSONObject().put("code",p.code).put("probability",p.probability));
            try(FileOutputStream out=new FileOutputStream(new File(dir,"probabilities.json"))){out.write(scores.toString().getBytes(java.nio.charset.StandardCharsets.UTF_8));}
            check(features.length==626*256&&probabilities.size()==481,"same audio feature/probability artifacts exported");
            runOnMainSync(()->{activity.session.windows.add(new EvidenceWindow(0,5,Arrays.asList(bird)));Prediction stale=new Prediction();stale.code="old";stale.probability=.99;activity.session.legacy.add(stale);activity.threshold=.95;activity.session.active=-1;activity.renderResults();});
            check(activity.session.aggregate(.95,false).isEmpty(),"empty threshold result never falls back to previous candidates");
            String[] tabs={"总览","听鸟","站点","数据","图鉴"};int[] ids={3,0,1,4,2};
            for(int i=0;i<tabs.length;i++){String label=tabs[i];final int id=ids[i];runOnMainSync(()->{
                ArrayList<View> found=new ArrayList<>();activity.nav.findViewsWithText(found,label,View.FIND_VIEWS_WITH_TEXT);
                if(found.isEmpty())throw new AssertionError("Missing tab "+label);
                View v=found.get(0);while(!v.isClickable()&&v.getParent() instanceof View)v=(View)v.getParent();v.performClick();
            });waitForIdleSync();check(activity.page==id,"five-tab navigation: "+label);SystemClock.sleep(400);snapshot(new File(dir,"tab-"+id+".png"));}
            runOnMainSync(()->{activity.theme=0;activity.threshold=.48;activity.confidenceOpen=true;activity.drawerRaised=true;activity.navigate(0);activity.session.start();});
            long readyDeadline=SystemClock.elapsedRealtime()+60000;while(activity.session.preparing&&SystemClock.elapsedRealtime()<readyDeadline)SystemClock.sleep(100);
            check(activity.session.recording,"real microphone starts after model preparation");
            long captureDeadline=SystemClock.elapsedRealtime()+25000;while(activity.session.duration<15&&activity.session.recording&&SystemClock.elapsedRealtime()<captureDeadline)SystemClock.sleep(100);
            check(activity.session.duration>=14.5,"continuous microphone captures a full 15 seconds");snapshot(new File(dir,"live-listening.png"));
            runOnMainSync(()->activity.session.stop());long stopDeadline=SystemClock.elapsedRealtime()+120000;
            while(activity.session.busy()&&SystemClock.elapsedRealtime()<stopDeadline)SystemClock.sleep(100);
            check(activity.session.review()&&activity.session.archive!=null,"microphone stop archives complete recording");
            check(activity.session.completed>0,"continuous microphone produced local inference windows");
            File recorded=activity.session.audio;check(Math.abs(AudioFiles.duration(recorded)-activity.session.duration)<.002,"saved microphone WAV retains full duration");
            runOnMainSync(()->{activity.seek(0);activity.togglePlayback();});SystemClock.sleep(1200);
            check(activity.player!=null&&activity.playTime>.4,"saved microphone recording plays on device");
            runOnMainSync(()->activity.stopPlayback());
            RecordingRecord onlyTestRecording=activity.session.archive;
            runOnMainSync(()->{
                View returnButton=null;
                for(String label:new String[]{"返回初始界面","开始新识别","导入音频"}){
                    ArrayList<View> found=new ArrayList<>();activity.body.findViewsWithText(found,label,View.FIND_VIEWS_WITH_TEXT);
                    if(found.isEmpty())throw new AssertionError("Missing review action "+label);
                    if(label.equals("返回初始界面"))returnButton=found.get(0);
                }
                returnButton.performClick();
            });waitForIdleSync();
            check(!activity.session.review()&&activity.session.audio==null&&activity.startButton!=null,"return to initial listening controls after recording stop");
            check(activity.notebook.all().stream().anyMatch(r->r.id.equals(onlyTestRecording.id)),"return to initial view keeps saved recording in history");
            runOnMainSync(()->{activity.session.open(onlyTestRecording);activity.onBackPressed();});waitForIdleSync();
            check(!activity.session.review()&&activity.startButton!=null,"Android back returns from recording review to initial listening view");
            activity.notebook.delete(onlyTestRecording);
            report.putString("stream","PASS "+passed.size()+" checks\n");report.putString("checks",new JSONArray(passed).toString());finish(Activity.RESULT_OK,report);
        }catch(Throwable e){android.util.Log.e("ParityInstrumentation","FAILED",e);report.putString("stream","FAIL "+e+"\n");report.putString("checks",new JSONArray(passed).toString());finish(Activity.RESULT_CANCELED,report);}
    }
    void snapshot(File file)throws Exception{Bitmap b=getUiAutomation().takeScreenshot();if(b!=null)try(FileOutputStream out=new FileOutputStream(file)){b.compress(Bitmap.CompressFormat.PNG,100,out);b.recycle();}}
    void draw(float x1,float y1,float x2,float y2){runOnMainSync(()->{SpectrogramView p=activity.plot;p.timeMode=activity.session.selections.isEmpty();long t=SystemClock.uptimeMillis();MotionEvent down=MotionEvent.obtain(t,t,MotionEvent.ACTION_DOWN,x1*p.getWidth(),y1*p.getHeight(),0);MotionEvent move=MotionEvent.obtain(t,t+50,MotionEvent.ACTION_MOVE,x2*p.getWidth(),y2*p.getHeight(),0);MotionEvent up=MotionEvent.obtain(t,t+100,MotionEvent.ACTION_UP,x2*p.getWidth(),y2*p.getHeight(),0);p.onTouchEvent(down);p.onTouchEvent(move);p.onTouchEvent(up);down.recycle();move.recycle();up.recycle();});waitForIdleSync();}
    double sample(int i){short l=(short)Math.round(Math.sin(2*Math.PI*3000*i/44100)*9000),r=(short)Math.round(Math.sin(2*Math.PI*5000*i/44100)*9000);return(l+r)/65536.0;}
    void writeStereo(File f)throws Exception{int frames=(int)(12.2*44100),bytes=frames*4;try(DataOutputStream out=new DataOutputStream(new BufferedOutputStream(new FileOutputStream(f),65536))){out.writeBytes("RIFF");le32(out,bytes+36);out.writeBytes("WAVEfmt ");le32(out,16);le16(out,1);le16(out,2);le32(out,44100);le32(out,176400);le16(out,4);le16(out,16);out.writeBytes("data");le32(out,bytes);for(int i=0;i<frames;i++){le16(out,(short)Math.round(Math.sin(2*Math.PI*3000*i/44100)*9000));le16(out,(short)Math.round(Math.sin(2*Math.PI*5000*i/44100)*9000));}}}
    void le16(DataOutputStream out,int n)throws Exception{out.write(n&255);out.write((n>>8)&255);}void le32(DataOutputStream out,int n)throws Exception{le16(out,n);le16(out,n>>16);}
    double tone(float[] x,int hz){double r=0,i=0;for(int k=3200;k<x.length;k++){r+=x[k]*Math.cos(2*Math.PI*hz*k/32000);i+=x[k]*Math.sin(2*Math.PI*hz*k/32000);}return Math.hypot(r,i);}
    double rms(float[] x){double sum=0;for(float v:x)sum+=v*v;return Math.sqrt(sum/Math.max(1,x.length));}
}

