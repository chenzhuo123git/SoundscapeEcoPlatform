from pathlib import Path
root=Path(r'C:\Users\youandyourself\Documents\APP\BirdSoundAndroid')
src=root/'app/src/main/java/icu/webird/soundscape'
p=root/'app/src/androidTest/java/icu/webird/soundscape/ParityInstrumentation.java'
s=p.read_text(encoding='utf-8-sig')
s=s.replace('activity=(MainActivity)startActivitySync(intent);waitForIdleSync();','activity=(MainActivity)startActivitySync(intent);waitForIdleSync();snapshot(new File(dir,"listening-home.png"));')
s=s.replace('runOnMainSync(()->{activity.session.province=0;', '''for(double t=0;t<12.2;t+=.064)activity.session.frames.add(SpectralFrame.from(AudioFiles.read(mono,t,.064),t));
            runOnMainSync(()->{activity.session.province=0;''')
s=s.replace('check(activity.session.selections.stream().allMatch(s->s.predictions.size()==5),"selection Top5 retained separately");','check(activity.session.selections.stream().allMatch(s->s.predictions.size()==5),"selection Top5 retained separately");snapshot(new File(dir,"multiple-selections.png"));')
s=s.replace('runOnMainSync(()->{activity.threshold=.95;', 'runOnMainSync(()->{activity.session.windows.add(new EvidenceWindow(0,5,Arrays.asList(bird)));Prediction stale=new Prediction();stale.code="old";stale.probability=.99;activity.session.legacy.add(stale);activity.threshold=.95;')
s=s.replace('    void draw(float ', '    void snapshot(File file)throws Exception{Bitmap b=getUiAutomation().takeScreenshot();if(b!=null)try(FileOutputStream out=new FileOutputStream(file)){b.compress(Bitmap.CompressFormat.PNG,100,out);b.recycle();}}\n    void draw(float ')
p.write_text(s,encoding='utf-8')
# Saving originals never depends on successful inference; recover interrupted pending WAVs.
p=src/'Models.java';s=p.read_text(encoding='utf-8-sig')
s=s.replace('String id, title, audioFile, note = "", localSite = "", created;', 'String id, title, audioFile, note = "", localSite = "", created, sourceName = "";')
s=s.replace('.put("localSite", localSite).put("created", created)', '.put("sourceName",sourceName).put("localSite", localSite).put("created", created)')
s=s.replace('r.note = o.optString("note");', 'r.sourceName=o.optString("sourceName"); r.note = o.optString("note");')
p.write_text(s,encoding='utf-8')
p=src/'NotebookStore.java';s=p.read_text(encoding='utf-8-sig')
s=s.replace('String name=UUID.randomUUID()+".wav";', 'for(RecordingRecord existing:records)if(existing.sourceName.equals(source.getName()))return RecordingRecord.fromJson(existing.toJson());\n        String name=UUID.randomUUID()+".wav";')
s=s.replace('r.id=UUID.randomUUID().toString();r.audioFile=name;', 'r.id=UUID.randomUUID().toString();r.sourceName=source.getName();r.audioFile=name;')
s=s.replace('    synchronized void update(', '''    synchronized void recoverPending(Context context)throws Exception {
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
    synchronized void update(''')
p.write_text(s,encoding='utf-8')
p=src/'MainActivity.java';s=p.read_text(encoding='utf-8-sig')
s=s.replace('try{atlas.load();main.post', 'try{notebook.recoverPending(getApplicationContext());atlas.load();main.post')
p.write_text(s,encoding='utf-8')
p=src/'ListeningSession.java';s=p.read_text(encoding='utf-8-sig')
s=s.replace('archive=saved;analyzing=false;', 'archive=saved;if(saved!=null){audio=notebook.audio(saved);if(!audio.equals(f))f.delete();}analyzing=false;')
p.write_text(s,encoding='utf-8')
print('Device screenshots and interrupted-recording recovery added')

