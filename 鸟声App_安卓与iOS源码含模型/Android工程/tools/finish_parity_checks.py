from pathlib import Path
root=Path(r'C:\Users\youandyourself\Documents\APP\BirdSoundAndroid')
src=root/'app/src/main/java/icu/webird/soundscape'
p=src/'WavRecorder.java';s=p.read_text(encoding='utf-8-sig')
s=s.replace('if (record.getState() != AudioRecord.STATE_INITIALIZED) throw new IllegalStateException("没有可用的麦克风输入");\n        file = output; samples = 0; running.set(true); record.startRecording();', '''if (record.getState() != AudioRecord.STATE_INITIALIZED) { record.release();record=null;throw new IllegalStateException("没有可用的麦克风输入"); }
        file = output; samples = 0;
        try { record.startRecording(); if(record.getRecordingState()!=AudioRecord.RECORDSTATE_RECORDING)throw new IllegalStateException("麦克风未能开始录音");running.set(true); }
        catch(RuntimeException e){running.set(false);record.release();record=null;throw e;}''')
p.write_text(s,encoding='utf-8')
p=src/'Models.java';s=p.read_text(encoding='utf-8-sig').replace('    boolean supported;','    boolean supported;JSONObject distribution=new JSONObject();')
s=s.replace('b.image = o.optString("image");','''b.image = o.optString("image");
        try{for(String key:new String[]{"distribution_points","distribution_source","gbif_distribution"})if(o.has(key))b.distribution.put(key,o.get(key));}catch(Exception ignored){}''')
p.write_text(s,encoding='utf-8')
p=src/'Pages.java';s=p.read_text(encoding='utf-8-sig')
s=s.replace('a.clearPage();a.inset(a.content,a.segments','a.clearPage();useAppBackground();a.inset(a.content,a.segments')
s=s.replace('status.setText("记录地区："+(b.provinces.isEmpty()?"暂无省级记录":String.join("、",b.provinces)));','dist.removeView(status);distribution(dist,b.distribution,b);')
s=s.replace('GeoMap map=new GeoMap(a,points,true);','''double chosenLat=station.optDouble("gps_lat",station.optDouble("lat",Double.NaN)),chosenLon=station.optDouble("gps_lon",station.optDouble("lon",Double.NaN));
        if(Double.isFinite(chosenLat)&&Double.isFinite(chosenLon)){points.removeIf(x->x.lat==chosenLat&&x.lon==chosenLon);points.add(0,new GeoMap.Point(chosenLat,chosenLon,station.optString("name")));}
        GeoMap map=new GeoMap(a,points,true);''')
s=s.replace('chart.addView(new ActivityBars(a),new LinearLayout.LayoutParams(-1,a.dp(160)));','''ActivityBars bars=new ActivityBars(a);chart.addView(bars,new LinearLayout.LayoutParams(-1,a.dp(150)));refreshActivity(bars);''')
pos=s.index('    static final class ActivityBars')
s=s[:pos]+'''    void refreshActivity(ActivityBars bars){
        a.io.execute(()->{try{
            JSONArray list=stationList;if(list.length()==0)list=ApiClient.getJson("/api/mobile/stations").getJSONArray("stations");
            JSONObject selected=null;for(int i=0;i<list.length();i++){JSONObject item=list.optJSONObject(i);if(item!=null&&(selected==null||item.optString("id").equals(selectedStation)))selected=item;}
            if(selected==null)return;JSONObject response=ApiClient.getJson("/api/mobile/stations/"+encode(selected.optString("id"))+"/recordings?mode=single&limit=20");
            JSONArray records=response.optJSONArray("recordings");int count=records==null?0:Math.min(12,records.length());if(count==0)return;
            a.main.post(()->{if(!bars.isAttachedToWindow())return;for(int i=0;i<12;i++)bars.values[11-i]=i<count?(float)(.35+Math.min(.65,(count-i)/(double)count)):.18f;bars.invalidate();});
        }catch(Exception ignored){}});
    }
''' + s[pos:]
p.write_text(s,encoding='utf-8')
p=root/'app/src/androidTest/java/icu/webird/soundscape/ParityInstrumentation.java';s=p.read_text(encoding='utf-8-sig')
needle='            report.putString("stream","PASS "+passed.size()+" checks\\n");'
addition='''            String[] tabs={"总览","听鸟","站点","数据","图鉴"};int[] ids={3,0,1,4,2};
            for(int i=0;i<tabs.length;i++){String label=tabs[i];final int id=ids[i];runOnMainSync(()->{
                ArrayList<View> found=new ArrayList<>();activity.nav.findViewsWithText(found,label,View.FIND_VIEWS_WITH_TEXT);
                if(found.isEmpty())throw new AssertionError("Missing tab "+label);
                View v=found.get(0);while(!v.isClickable()&&v.getParent() instanceof View)v=(View)v.getParent();v.performClick();
            });waitForIdleSync();check(activity.page==id,"five-tab navigation: "+label);SystemClock.sleep(400);snapshot(new File(dir,"tab-"+id+".png"));}
            runOnMainSync(()->{activity.theme=0;activity.confidenceOpen=true;activity.drawerRaised=true;activity.navigate(0);activity.session.start();});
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
            activity.notebook.delete(onlyTestRecording);
            runOnMainSync(()->{activity.session.audio=null;activity.session.archive=null;activity.session.duration=0;activity.session.frames.clear();activity.session.windows.clear();activity.session.selections.clear();activity.session.active=-1;activity.session.completed=0;activity.session.status="";activity.drawerRaised=false;activity.confidenceOpen=false;activity.showListen();});
''' 
if needle not in s:raise Exception('test insertion target missing')
s=s.replace(needle,addition+needle)
p.write_text(s,encoding='utf-8')
print('Updated microphone cleanup, source-backed page behavior and real-device regression.')

