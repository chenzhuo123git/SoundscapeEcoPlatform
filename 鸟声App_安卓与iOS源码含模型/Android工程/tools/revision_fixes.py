from pathlib import Path
root=Path(__file__).resolve().parents[1]
src=root/'app/src/main/java/icu/webird/soundscape'
def change(name, old, new):
    p=src/name;s=p.read_text(encoding='utf-8-sig')
    if old not in s: raise RuntimeError(f'{name}: target missing: {old[:90]}')
    p.write_text(s.replace(old,new),encoding='utf-8')
change('ListeningSession.java','for(double t=0;t<Math.max(.001,seconds-5+.001);t+=1.5)', 'for(double t:windowStarts(seconds))')
change('ListeningSession.java','    void close(){closed=true;listener=null;if(recording)recorder.stop();modelQueue.execute(()->{try{if(engine!=null)engine.close();}catch(Exception ignored){}});}', '''    static List<Double> windowStarts(double seconds){
        List<Double> starts=new ArrayList<>();double t=0;
        while(t+5<=seconds+.000001){starts.add(t);t+=1.5;}
        if(starts.isEmpty())starts.add(0.0);else if(starts.get(starts.size()-1)+5<seconds-.000001)starts.add(starts.get(starts.size()-1)+1.5);
        return starts;
    }
    private void dispose(){modelQueue.execute(()->{try{if(engine!=null){engine.close();engine=null;}}catch(Exception ignored){}finally{modelQueue.shutdown();files.shutdown();}});}
    void close(){closed=true;listener=null;if(recording)recorder.stop();else if(!analyzing)dispose();}''')
change('ListeningSession.java','archive=saved;analyzing=false;status=', 'archive=saved;analyzing=false;if(closed)dispose();status=')
change('ListeningSession.java','analyzing=false;status="归档失败，音频保留在本机";', 'analyzing=false;if(closed)dispose();status="归档失败，音频保留在本机";')
change('MainActivity.java','android.graphics.Insets i=insets.getInsets(WindowInsets.Type.systemBars());root.setPadding(i.left,i.top,i.right,i.bottom);', 'if(Build.VERSION.SDK_INT>=30){android.graphics.Insets i=insets.getInsets(WindowInsets.Type.systemBars());root.setPadding(i.left,i.top,i.right,i.bottom);}else root.setPadding(insets.getSystemWindowInsetLeft(),insets.getSystemWindowInsetTop(),insets.getSystemWindowInsetRight(),insets.getSystemWindowInsetBottom());')
change('MainActivity.java','plot=null;results=null;', 'plot=null;results=null;scopeRow=null;statusLabel=null;startButton=null;playButton=null;')
change('MainActivity.java','new String[]{"自然主题","论文白底","深色声谱"}', 'new String[]{"带时间与频率坐标","带选框","干净的选区裁剪"}')
change('MainActivity.java','void exportPng(AudioSelection s,int style){', 'void oldExportPng(AudioSelection s,int style){')
change('MainActivity.java','    void shareFile(File f,String type)', '''    void exportPng(AudioSelection s,int style){
        try{
            Bitmap bitmap=Bitmap.createBitmap(2400,1440,Bitmap.Config.ARGB_8888);Canvas c=new Canvas(bitmap);c.drawColor(colors[theme][0]);
            boolean clean=style==2;Paint pen=new Paint(3);pen.setColor(accent());pen.setTypeface(Typeface.DEFAULT_BOLD);pen.setTextSize(46);
            if(!clean){c.drawText("听鸟选区声谱",44,90,pen);pen.setTextSize(27);pen.setTypeface(Typeface.MONOSPACE);c.drawText(s.label(),1280,90,pen);}
            c.save();c.translate(clean?0:44,clean?0:130);
            SpectrogramView export=new SpectrogramView(this);export.frames=session.frames;export.setPalette(colors[theme][1],accent());
            export.showLabels=!clean;
            export.drawPlot(c,clean?2400:2312,clean?1440:style==0?1180:1266,s.start,s.end-s.start,0,16000,true);
            if(style==1)export.drawExportBox(c,s,2312,1266);
            c.restore();
            if(style==0){pen.setTextSize(26);c.drawText(String.format(Locale.ROOT,"%.1fs",s.start),44,1390,pen);c.drawText(String.format(Locale.ROOT,"%.1fs",s.end),2220,1390,pen);}
            File file=new File(exportDir(),"听鸟声谱_"+System.currentTimeMillis()+".png");try(FileOutputStream out=new FileOutputStream(file)){bitmap.compress(Bitmap.CompressFormat.PNG,100,out);}bitmap.recycle();shareFile(file,"image/png");
        }catch(Exception e){message("声谱导出失败："+e.getMessage());}
    }
    void shareFile(File f,String type)''')
change('SpectrogramView.java','boolean canSelect,timeMode=true,showPlayhead;', 'boolean canSelect,timeMode=true,showPlayhead,showLabels=true;')
change('SpectrogramView.java','for(int i=0;i<=4;i++){double hz=high-', 'if(showLabels)for(int i=0;i<=4;i++){double hz=high-')
change('SpectrogramView.java','    private RectF rect(', '    void drawExportBox(Canvas c,AudioSelection s,float w,float h){box(c,s,-1,true,w,h,s.start,s.end-s.start);}\n    private RectF rect(')
change('MainActivity.java','    @Override public void changed(boolean layout)', '    long lastRefresh;String scopesSignature="",resultsSignature="";\n    @Override public void changed(boolean layout)')
change('MainActivity.java','else{bindPlot();renderScopes();renderResults();if(timeLabel', 'else{if(System.currentTimeMillis()-lastRefresh<150)return;lastRefresh=System.currentTimeMillis();bindPlot();renderScopes();renderResults();if(timeLabel')
change('MainActivity.java','void renderScopes(){if(scopeRow==null||!session.review())return;scopeRow.removeAllViews();','void renderScopes(){if(scopeRow==null||!session.review())return;String signature=System.identityHashCode(scopeRow)+":"+session.selections.size()+":"+session.active;if(signature.equals(scopesSignature))return;scopesSignature=signature;scopeRow.removeAllViews();')
change('MainActivity.java','if(results==null||page!=0)return;results.removeAllViews();List<Prediction> list;', '''if(results==null||page!=0)return;
        String signature=System.identityHashCode(results)+":"+session.completed+":"+session.active+":"+threshold+":"+session.preparing+":"+session.recording+":"+(session.recording?(int)(session.duration*2):0)+":"+session.legacy.size();
        for(AudioSelection selection:session.selections)signature+=selection.id+selection.analyzing+selection.predictions.size();
        if(signature.equals(resultsSignature))return;resultsSignature=signature;
        results.removeAllViews();List<Prediction> list;''')
change('MainActivity.java','case 1:seek(0);togglePlayback();break;', 'case 1:stopPlayback();seek(0);togglePlayback();break;')
change('Pages.java','JSONArray points=data.optJSONArray("distribution_points");', 'JSONArray points=data.optJSONArray("distribution_points");if(points==null)points=data.optJSONArray("points");')
change('Pages.java','a.inset(row,a.text(b.name+"  ›",17,true),12,0,0,0);', 'TextView name=a.text(b.name+"  ›",17,true);name.setPadding(a.dp(12),0,0,0);row.addView(name,new LinearLayout.LayoutParams(0,-2,1));')
change('LocalInferenceEngine.java','private float[] features(float[] input)', 'float[] features(float[] input)')
p=root/'app/build.gradle.kts'
s=p.read_text().replace('versionCode = 1','versionCode = 2').replace('versionName = "1.0-android"','versionName = "1.1-ios-port"')
s=s.replace('versionCode = 2','testInstrumentationRunner = "icu.webird.soundscape.ParityInstrumentation"\n        versionCode = 2')
p.write_text(s)
print('Revision corrections applied')

