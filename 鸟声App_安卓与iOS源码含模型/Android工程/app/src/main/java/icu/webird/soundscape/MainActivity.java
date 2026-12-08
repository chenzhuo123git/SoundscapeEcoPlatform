package icu.webird.soundscape;
import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.content.res.ColorStateList;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.*;
import android.text.*;
import android.view.*;
import android.widget.*;
import androidx.core.content.FileProvider;
import java.io.*;
import java.util.*;
import java.util.concurrent.*;

public final class MainActivity extends Activity implements ListeningSession.Listener {
    final Handler main=new Handler(Looper.getMainLooper());
    final ExecutorService io=Executors.newFixedThreadPool(2);
    AtlasRepository atlas;NotebookStore notebook;ListeningSession session;Pages pages;
    LinearLayout root,content,nav,body,results,scopeRow;
    TextView runMetrics,timeLabel,totalLabel,startButton,playButton,discoveryTitle,discoverySubtitle,statusLabel,confidenceButton;
    SeekBar progress,viewport;SpectrogramView plot;ScrollView listenScroll;
    int theme,page;double threshold=.45,playTime,playEnd=Double.MAX_VALUE,playerOffset;
    boolean confidenceOpen,timeMode=true,seeking,drawerRaised,alive=true;
    MediaPlayer player;String playerPath;int playbackVersion;
    final int[][] colors={{0xfff0f7fa,0xffe0f0f7,0xff296e9e},{0xfff7f2e6,0xffede8d6,0xff5c6e63},{0xffe8f7f5,0xffd2efef,0xff0d7d80}};
    final String[] themes={"雾蓝自然","暖灰纸感","海盐蓝"},provinces={"江苏","海南","广东"};
    @Override public void onCreate(Bundle state){
        setTheme(R.style.AppTheme);super.onCreate(state);theme=getPreferences(0).getInt("theme",0);threshold=getPreferences(0).getFloat("confidence",.45f);
        atlas=new AtlasRepository(this);notebook=NotebookStore.shared(this);session=new ListeningSession(this,notebook,atlas);session.listener=this;pages=new Pages(this);
        root=column();content=column();root.addView(content,new LinearLayout.LayoutParams(-1,0,1));nav=row();root.addView(nav);setContentView(root);
        root.setOnApplyWindowInsetsListener((v,insets)->{if(Build.VERSION.SDK_INT>=30){android.graphics.Insets i=insets.getInsets(WindowInsets.Type.systemBars());root.setPadding(i.left,i.top,i.right,i.bottom);}else root.setPadding(insets.getSystemWindowInsetLeft(),insets.getSystemWindowInsetTop(),insets.getSystemWindowInsetRight(),insets.getSystemWindowInsetBottom());return insets;});
        if(Build.VERSION.SDK_INT>=30)getWindow().setDecorFitsSystemWindows(false);
        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE|View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN|View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION|View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR|View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        renderNav();showListen();if(notebook.loadError!=null)message(notebook.loadError);
        io.execute(()->{try{notebook.recoverPending(getApplicationContext());atlas.load();main.post(()->{if(alive&&page==2)pages.atlas(false);});}catch(Exception e){message("图鉴加载失败："+e.getMessage());}});
        main.post(ticker);
    }
    @Override protected void onDestroy(){alive=false;main.removeCallbacks(ticker);stopPlayback();session.close();io.shutdown();super.onDestroy();}
    @Override protected void onStop(){super.onStop();if(isFinishing()&&session.recording)session.stop();}
    @Override public void onBackPressed(){if(page!=0){navigate(0);}else if(session.recording){new AlertDialog.Builder(this).setTitle("结束本次识别？").setMessage("完整录音会保存到本机。").setNegativeButton("继续听鸟",null).setPositiveButton("停止并退出",(d,w)->{session.stop();finish();}).show();}else if(session.review()){returnToReady();}else super.onBackPressed();}
    int accent(){return colors[theme][2];}
    void navigate(int p){stopPlayback();page=p;renderNav();if(p==0)showListen();else if(p==1)pages.stations(true);else if(p==2)pages.atlas(false);else if(p==3)pages.overview();else pages.dataHub();}
    void renderNav(){
        nav.removeAllViews();nav.setPadding(dp(20),dp(5),dp(20),dp(6));nav.setBackgroundColor(Color.TRANSPARENT);
        LinearLayout pill=row();pill.setPadding(dp(4),dp(4),dp(4),dp(4));pill.setBackground(round(0xf5ffffff,32));
        String[] names={"总览","听鸟","站点","数据","图鉴"},icons={"leaf","wave","map","chart","book"};int[] ids={3,0,1,4,2};
        for(int i=0;i<5;i++){final int index=ids[i];boolean selected=page==index;LinearLayout item=column();item.setGravity(Gravity.CENTER);
            if(selected)item.setBackground(round(0xffdfeaed,28));
            FrameLayout circle=new FrameLayout(this);if(selected)circle.setBackground(round(0xff39bd62,15));
            Icon icon=new Icon(icons[i],selected?Color.WHITE:0xff263b35);
            circle.addView(icon,new FrameLayout.LayoutParams(dp(20),dp(20),Gravity.CENTER));item.addView(circle,new LinearLayout.LayoutParams(dp(27),dp(27)));
            TextView label=text(names[i],10,false);label.setTextColor(selected?0xff34b957:0xff263b35);label.setGravity(Gravity.CENTER);item.addView(label);
            item.setContentDescription(names[i]);item.setOnClickListener(v->navigate(index));pill.addView(item,new LinearLayout.LayoutParams(0,dp(50),1));
        }nav.addView(pill,new LinearLayout.LayoutParams(-1,dp(60)));
    }
    void clearPage(){content.removeAllViews();content.setBackgroundColor(colors[theme][0]);root.setBackgroundColor(colors[theme][0]);plot=null;results=null;scopeRow=null;statusLabel=null;startButton=null;playButton=null;}
    LinearLayout header(String title,Runnable back){
        LinearLayout bar=row();bar.setPadding(dp(12),0,dp(12),0);
        TextView left=plain(back==null?"":"‹",20,back);bar.addView(left,new LinearLayout.LayoutParams(dp(48),dp(44)));
        TextView t=text(title,17,true);t.setGravity(Gravity.CENTER);bar.addView(t,new LinearLayout.LayoutParams(0,dp(44),1));
        bar.addView(new View(this),new LinearLayout.LayoutParams(dp(48),dp(44)));return bar;
    }
    void showListen(){
        if(!alive)return;int oldScroll=listenScroll==null?0:listenScroll.getScrollY();double oldStart=plot==null?0:plot.viewStart;
        clearPage();page=0;
        LinearLayout bar=row();bar.setPadding(dp(12),0,dp(12),0);
        View themeButton=iconButton("palette","声谱主题",()->new AlertDialog.Builder(this).setTitle("声谱主题").setSingleChoiceItems(themes,theme,(d,w)->{theme=w;getPreferences(0).edit().putInt("theme",w).apply();d.dismiss();renderNav();showListen();}).show());
        themeButton.setBackground(round(0xbfffffff,24));LinearLayout leading=row();leading.addView(themeButton,new LinearLayout.LayoutParams(dp(42),dp(42)));bar.addView(leading,new LinearLayout.LayoutParams(0,dp(48),1));
        TextView title=text("听鸟",17,true);title.setGravity(Gravity.CENTER);bar.addView(title,new LinearLayout.LayoutParams(dp(60),dp(44)));
        LinearLayout trailing=row();trailing.setGravity(Gravity.RIGHT);
        View history=iconButton("history","我的录音",()->pages.history());history.setEnabled(!session.busy());history.setAlpha(session.busy()?.35f:1);trailing.addView(history,new LinearLayout.LayoutParams(dp(38),dp(44)));
        View region=iconButton("location","识别地区",()->chooseRegion());region.setBackground(round(0xbfffffff,24));region.setEnabled(!session.busy());region.setAlpha(session.busy()?.35f:1);trailing.addView(region,new LinearLayout.LayoutParams(dp(42),dp(42)));if(session.busy())history.setVisibility(View.GONE);bar.addView(trailing,new LinearLayout.LayoutParams(0,dp(44),1));content.addView(bar);
        listenScroll=new ScrollView(this);listenScroll.setFillViewport(true);body=column();body.setPadding(0,dp(14),0,dp(26));listenScroll.addView(body);content.addView(listenScroll,new LinearLayout.LayoutParams(-1,0,1));
        boolean review=session.review();
        if(!review){LinearLayout stage=row();LinearLayout text=column();TextView h=text((session.recording?"● 持续识别与实时发现":"● 等待声音"),17,true);android.text.SpannableString stageTitle=new android.text.SpannableString(h.getText());stageTitle.setSpan(new android.text.style.ForegroundColorSpan(session.recording?0xfff23c45:accent()),0,1,0);stageTitle.setSpan(new android.text.style.AbsoluteSizeSpan(9,true),0,1,0);h.setText(stageTitle);text.addView(h);text.addView(caption(session.recording?"正在持续捕捉 0–16 kHz 声景":"点击开始后会一直识别，直到你手动停止"));stage.addView(text,new LinearLayout.LayoutParams(0,-2,1));LinearLayout regionInfo=column();TextView reg=text(provinces[session.province],12,true);reg.setGravity(Gravity.RIGHT);regionInfo.addView(reg);TextView mode=caption(session.province==0?"本地模型 · 音频不上传":"云端模型 · 仅支持导入");mode.setTextSize(10);mode.setGravity(Gravity.RIGHT);regionInfo.addView(mode);stage.addView(regionInfo);inset(body,stage,16,0,16,14);}
        LinearLayout tools=row();
        if(review){LinearLayout seg=segments(new String[]{"时间","时频"},timeMode?0:1,i->{timeMode=i==0;showListen();});tools.addView(seg,new LinearLayout.LayoutParams(0,dp(31),1));}
        else tools.addView(new View(this),new LinearLayout.LayoutParams(0,1,1));
        confidenceButton=chip("☷ 置信度 "+(int)Math.round(threshold*100)+"% "+(confidenceOpen?"⌃":"⌄"),()->{confidenceOpen=!confidenceOpen;showListen();});LinearLayout.LayoutParams conf=new LinearLayout.LayoutParams(-2,dp(31));conf.leftMargin=dp(10);tools.addView(confidenceButton,conf);confidenceButton.setBackground(round(0xcfffffff,18));inset(body,tools,16,0,16,0);
        if(confidenceOpen){SeekBar slider=slider(90,(int)Math.round(threshold*100)-5,(p)->{threshold=(p+5)/100.0;getPreferences(0).edit().putFloat("confidence",(float)threshold).apply();confidenceButton.setText("☷ 置信度 "+(p+5)+"% ⌃");renderResults();});slider.setContentDescription("识别置信度阈值");inset(body,slider,16,4,16,0);}
        plot=new SpectrogramView(this);plot.setPalette(colors[theme][1],accent());plot.timeMode=timeMode;plot.viewStart=oldStart;plot.listener=new SpectrogramView.Listener(){public void created(AudioSelection s){stopPlayback();session.select(s);activate(session.active);}public void activated(int i){activate(i);}};bindPlot();int plotHeight=Math.min(300,Math.round(getResources().getDisplayMetrics().widthPixels/getResources().getDisplayMetrics().density*.70f));inset(body,plot,0,14,0,0,plotHeight);
        LinearLayout timeline=column();
        if(review){progress=slider(10000,(int)(playTime/Math.max(.01,session.duration)*10000),p->seek(session.duration*p/10000.0));progress.setContentDescription("完整录音播放进度");timeline.addView(progress,new LinearLayout.LayoutParams(-1,dp(28)));}
        else progress=null;
        LinearLayout times=row();timeLabel=caption(format(session.recording?session.duration:playTime));timeLabel.setTypeface(Typeface.MONOSPACE,Typeface.BOLD);times.addView(timeLabel,new LinearLayout.LayoutParams(0,-2,1));totalLabel=caption(review?format(session.duration):session.recording?"正在识别":"等待开始");times.addView(totalLabel);timeline.addView(times);
        if(review&&session.duration>15){viewport=slider(1000,(int)(oldStart/(Math.max(5,session.duration)-15)*1000),p->{plot.viewStart=p/1000.0*(Math.max(5,session.duration)-15);plot.invalidate();});viewport.setContentDescription("声谱时间视窗");timeline.addView(viewport,new LinearLayout.LayoutParams(-1,dp(28)));}else viewport=null;
        inset(body,timeline,16,14,16,0);
        if(review){
            LinearLayout playback=row();playButton=solid(player!=null&&player.isPlaying()?"Ⅱ":"▶",()->togglePlayback());playButton.setTextSize(19);playButton.setBackground(round(accent(),23));playback.addView(playButton,new LinearLayout.LayoutParams(dp(46),dp(46)));playback.addView(new View(this),new LinearLayout.LayoutParams(0,1,1));playback.addView(chip("•••",this::recordMenu),new LinearLayout.LayoutParams(dp(44),dp(38)));inset(body,playback,16,14,16,0);
            LinearLayout next=row();TextView ready=chip("返回初始界面",this::returnToReady);TextView restart=chip("开始新识别",this::recordAction);TextView imp=chip("导入音频",this::importAudio);
            next.addView(ready,new LinearLayout.LayoutParams(0,dp(42),1));LinearLayout.LayoutParams restartLayout=new LinearLayout.LayoutParams(0,dp(42),1);restartLayout.leftMargin=dp(6);next.addView(restart,restartLayout);LinearLayout.LayoutParams importLayout=new LinearLayout.LayoutParams(0,dp(42),1);importLayout.leftMargin=dp(6);next.addView(imp,importLayout);inset(body,next,16,12,16,0);
            HorizontalScrollView scopes=new HorizontalScrollView(this);scopes.setHorizontalScrollBarEnabled(false);scopeRow=row();scopes.addView(scopeRow);inset(body,scopes,16,14,16,12);renderScopes();
        }else{
            LinearLayout recordControl=row();recordControl.setPadding(dp(14),0,dp(14),0);
            boolean running=session.recording||session.preparing;int tint=running?0xffdc414c:accent();
            recordControl.setBackground(round(SpectrogramView.alpha(tint,.12),24));
            startButton=plain(session.preparing?"■ 取消准备":session.recording?"■ 停止识别":"◉ 开始识别",15,this::recordAction);
            startButton.setTextColor(tint);startButton.setGravity(Gravity.LEFT|Gravity.CENTER_VERTICAL);startButton.setEnabled(!session.analyzing||session.recording);
            recordControl.addView(startButton,new LinearLayout.LayoutParams(0,dp(44),1));
            runMetrics=caption(session.preparing?"模型加载与预热中":session.recording?format(session.duration)+" · 已分析 "+session.completed+" 次":"手动停止");
            runMetrics.setTextColor(tint);runMetrics.setTypeface(Typeface.DEFAULT_BOLD);recordControl.addView(runMetrics);
            recordControl.setOnClickListener(v->recordAction());inset(body,recordControl,16,14,16,0,44);
            LinearLayout secondary=row();TextView imp=chip("⇩ 导入现有音频",this::importAudio);imp.setEnabled(!session.busy());secondary.addView(imp,new LinearLayout.LayoutParams(0,dp(42),1));if(session.analyzing){TextView cancel=chip("×",session::cancel);secondary.addView(cancel,new LinearLayout.LayoutParams(dp(42),dp(42)));}inset(body,secondary,16,14,16,0);
            statusLabel=caption(session.status);if(!session.status.isEmpty())inset(body,statusLabel,16,8,16,0);
        }
        if(!review)body.addView(new View(this),new LinearLayout.LayoutParams(-1,dp(34)));
        LinearLayout drawer=column();drawer.setPadding(dp(16),review?0:dp(10),dp(16),dp(22));
        if(!review){drawer.setBackground(round(0xfff5f7f7,28));LinearLayout grip=row();grip.setGravity(Gravity.CENTER);View pill=new View(this);pill.setBackground(round(0xffb8c0c3,4));grip.addView(pill,new LinearLayout.LayoutParams(dp(42),dp(5)));grip.setOnClickListener(v->{drawerRaised=!drawerRaised;showListen();});drawer.addView(grip,new LinearLayout.LayoutParams(-1,dp(22)));discoveryTitle=text(session.recording?"正在听到":"本次识别",22,true);drawer.addView(discoveryTitle);discoverySubtitle=caption("候选鸟种会在识别后出现在这里");drawer.addView(discoverySubtitle);}else{discoveryTitle=null;discoverySubtitle=null;}
        results=column();inset(drawer,results,0,review?0:16,0,0);inset(body,drawer,review?0:8,review?0:drawerRaised?-118:-18,review?0:8,0);renderResults();
        listenScroll.post(()->listenScroll.scrollTo(0,Math.min(oldScroll,body.getHeight())));
    }
    void chooseRegion(){new AlertDialog.Builder(this).setTitle("识别地区").setSingleChoiceItems(new String[]{"江苏 · 481 种","海南 · 337 种","广东 · 422 种"},session.province,(d,w)->{if(!session.busy()){session.province=w;d.dismiss();showListen();}}).setNegativeButton("取消",null).show();}
    void recordAction(){if(session.recording){session.stop();return;}if(session.preparing){session.cancel();return;}if(session.province!=0){message("当前地区使用云端模型，仅支持导入音频。");return;}if(checkSelfPermission(Manifest.permission.RECORD_AUDIO)!=PackageManager.PERMISSION_GRANTED){requestPermissions(new String[]{Manifest.permission.RECORD_AUDIO},41);return;}stopPlayback();playTime=0;session.start();}
    void returnToReady(){
        if(session.busy())return;
        if(session.audio!=null&&session.archive==null){message("当前录音尚未保存，请先导出音频");return;}
        stopPlayback();playTime=0;timeMode=true;drawerRaised=false;
        if(listenScroll!=null)listenScroll.scrollTo(0,0);
        if(plot!=null)plot.viewStart=0;
        session.returnToReady();
    }
    @Override public void onRequestPermissionsResult(int request,String[] permissions,int[] grants){super.onRequestPermissionsResult(request,permissions,grants);if(request==41){if(grants.length>0&&grants[0]==PackageManager.PERMISSION_GRANTED)recordAction();else message("需要麦克风权限才能开始识别。可在系统设置中允许使用麦克风。");}}
    void importAudio(){if(session.busy())return;Intent i=new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("audio/*").addCategory(Intent.CATEGORY_OPENABLE);startActivityForResult(i,42);}
    @Override protected void onActivityResult(int req,int result,Intent data){super.onActivityResult(req,result,data);if(req==42&&result==RESULT_OK&&data!=null&&data.getData()!=null){stopPlayback();playTime=0;session.importAudio(data.getData());}}
    long lastRefresh;String scopesSignature="",resultsSignature="";
    @Override public void changed(boolean layout){if(page!=0||!alive)return;if(layout)showListen();else{if(System.currentTimeMillis()-lastRefresh<150)return;lastRefresh=System.currentTimeMillis();bindPlot();renderScopes();renderResults();if(timeLabel!=null)timeLabel.setText(format(session.recording?session.duration:playTime));if(startButton!=null&&session.recording)runMetrics.setText(format(session.duration)+" · 已分析 "+session.completed+" 次");if(statusLabel!=null)statusLabel.setText(session.status);}}
    @Override public void failure(String s){message(s);}
    void bindPlot(){if(plot!=null){plot.bind(session.frames,session.selections,session.duration,session.recording,session.review());plot.active=session.active;plot.playhead=playTime;}}
    void renderScopes(){if(scopeRow==null||!session.review())return;String signature=System.identityHashCode(scopeRow)+":"+session.selections.size()+":"+session.active;if(signature.equals(scopesSignature))return;scopesSignature=signature;scopeRow.removeAllViews();TextView all=scope("↔ 全部",session.active<0,accent(),()->activate(-1));scopeRow.addView(all);for(int i=0;i<session.selections.size();i++){final int index=i;AudioSelection s=session.selections.get(i);TextView b=scope((s.timeOnly()?"↔ ":"∿ ")+"选区 "+(i+1),i==session.active,s.timeOnly()?0xffff9500:0xff32ade6,()->activate(index));b.setOnLongClickListener(v->{selectionMenu(index);return true;});scopeRow.addView(b);}if(session.active>=0){TextView menu=scope("•••",false,accent(),()->selectionMenu(session.active));scopeRow.addView(menu);}}
    TextView scope(String label,boolean selected,int color,Runnable run){TextView t=chip(label,run);t.setTextSize(12);t.setBackground(round(selected?color:SpectrogramView.alpha(color,.09),10));t.setTextColor(selected?Color.WHITE:color);LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(-2,dp(36));p.rightMargin=dp(8);t.setLayoutParams(p);return t;}
    void activate(int i){if(i>=session.selections.size())return;session.active=i;if(i>=0){AudioSelection s=session.selections.get(i);seek(s.start);if(plot!=null)plot.reveal(s.start);}else{playEnd=Double.MAX_VALUE;}bindPlot();renderScopes();renderResults();}
    void renderResults(){
        if(results==null||page!=0)return;
        String signature=System.identityHashCode(results)+":"+session.completed+":"+session.active+":"+threshold+":"+session.preparing+":"+session.recording+":"+(session.recording?(int)(session.duration*2):0)+":"+session.legacy.size();
        for(AudioSelection selection:session.selections)signature+=selection.id+selection.analyzing+selection.predictions.size();
        if(signature.equals(resultsSignature))return;resultsSignature=signature;
        results.removeAllViews();List<Prediction> list;
        AudioSelection selected=session.active>=0&&session.active<session.selections.size()?session.selections.get(session.active):null;
        if(selected!=null){
            if(selected.analyzing){results.addView(empty("正在识别当前选区"));return;}list=new ArrayList<>();for(Prediction p:selected.predictions)if(p.probability>=threshold)list.add(p);
            if(list.isEmpty()){results.addView(empty(selected.error!=null?"选区识别失败\n"+selected.error:"当前选区没有符合条件的结果\n可以调低置信度，或从选区菜单重新识别。"));return;}
        }else{list=session.aggregate(threshold,session.recording);if(session.recording&&list.size()>3)list=list.subList(0,3);}
        if(discoverySubtitle!=null)discoverySubtitle.setText(session.preparing?"首次使用，正在准备识别模型…":session.recording&&!list.isEmpty()?"鸟种会随声音出现，并在没有新支持后淡出":list.isEmpty()?"候选鸟种会在识别后出现在这里":"按鸟种汇总 · 点击查看支持它的5秒片段");
        if(list.isEmpty()){results.addView(empty(session.windows.isEmpty()&&!session.recording?"还没有发现\n现场录制 5 秒，或从文件中导入一段音频。":"暂无符合条件的鸟种\n当前没有达到 "+(int)Math.round(threshold*100)+"% 置信度的鸟种"));return;}
        for(Prediction p:list){
            Bird bird=atlas.find(p.code);LinearLayout card=column();card.setPadding(dp(10),dp(10),dp(10),dp(10));card.setBackground(round(0xaaffffff,18));LinearLayout row=row();ImageView photo=pages.photo(bird,false,54);row.addView(photo,new LinearLayout.LayoutParams(dp(54),dp(54)));LinearLayout labels=column();labels.setPadding(dp(12),0,dp(8),0);labels.addView(text(bird==null?p.name:bird.name,17,true));List<EvidenceWindow> support=session.supporting(p.code,threshold);double age=Math.max(0,session.duration-session.latest(p.code,threshold));
            labels.addView(caption(selected!=null?"当前选区候选":session.recording?(age<1.8?"刚刚识别到":age<4?String.format(Locale.CHINA,"%.1f秒前",age):"正在淡出"):support.size()+" 个窗口支持"));row.addView(labels,new LinearLayout.LayoutParams(0,-2,1));TextView probability=text(String.format(Locale.CHINA,"%.1f%%  ›",p.probability*100),15,true);probability.setTextColor(accent());row.addView(probability);row.setOnClickListener(v->{if(bird!=null)pages.birdDetail(bird);});card.addView(row);
            if(session.recording)card.setAlpha((float)Math.max(.3,1-age/7));
            if(!session.recording&&selected==null&&!support.isEmpty()){inset(card,chip("▣ 连续核验 "+merged(support).size()+" 段",()->reviewEvidence(support)),0,8,0,0,31);HorizontalScrollView hsv=new HorizontalScrollView(this);LinearLayout windows=row();hsv.addView(windows);for(EvidenceWindow w:support.subList(0,Math.min(8,support.size()))){TextView b=scope(String.format(Locale.CHINA,"▶ %.1f–%.1fs",w.start,w.end),false,accent(),()->playRange(w.start,w.end));windows.addView(b);}inset(card,hsv,0,8,0,0);}
            inset(results,card,0,0,0,8);
        }
    }
    List<double[]> merged(List<EvidenceWindow> windows){List<double[]> ranges=new ArrayList<>();for(EvidenceWindow w:windows){if(ranges.isEmpty()||w.start>ranges.get(ranges.size()-1)[1]+.25)ranges.add(new double[]{w.start,w.end});else ranges.get(ranges.size()-1)[1]=Math.max(ranges.get(ranges.size()-1)[1],w.end);}return ranges;}
    final ArrayDeque<double[]> reviewQueue=new ArrayDeque<>();
    void reviewEvidence(List<EvidenceWindow> windows){stopPlayback();reviewQueue.addAll(merged(windows));nextReview();}
    void nextReview(){if(reviewQueue.isEmpty())return;double[] r=reviewQueue.removeFirst();playRange(r[0],r[1]);}
    void playRange(double a,double b){try{ensurePlayer(session.audio);playEnd=b;player.seekTo((int)(a*1000));playTime=a;player.start();if(plot!=null)plot.reveal(a);}catch(Exception e){message("回听失败："+e.getMessage());}}
    void ensurePlayer(File file)throws Exception{if(file==null)throw new IOException("没有可播放的录音");if(player!=null&&file.getAbsolutePath().equals(playerPath))return;releasePlayer();player=new MediaPlayer();player.setDataSource(file.getAbsolutePath());player.prepare();playerPath=file.getAbsolutePath();player.setOnCompletionListener(p->{if(!reviewQueue.isEmpty())nextReview();});}
    void togglePlayback(){try{if(player!=null&&player.isPlaying()){player.pause();reviewQueue.clear();return;}if(playerOffset!=0){releasePlayer();playerOffset=0;}ensurePlayer(session.audio);playEnd=Double.MAX_VALUE;player.seekTo((int)(playTime*1000));player.start();}catch(Exception e){message("回放失败："+e.getMessage());}}
    void seek(double t){try{playTime=Math.max(0,Math.min(session.duration,t));boolean resume=player!=null&&player.isPlaying();if(playerOffset!=0){releasePlayer();playerOffset=0;}ensurePlayer(session.audio);playEnd=Double.MAX_VALUE;reviewQueue.clear();player.seekTo((int)(playTime*1000));if(resume)player.start();if(plot!=null){plot.playhead=playTime;plot.reveal(playTime);}}catch(Exception e){message("无法定位音频："+e.getMessage());}}
    void releasePlayer(){if(player!=null){try{player.release();}catch(Exception ignored){}player=null;}playerPath=null;}
    void stopPlayback(){playbackVersion++;reviewQueue.clear();releasePlayer();playerOffset=0;playEnd=Double.MAX_VALUE;}
    final Runnable ticker=new Runnable(){public void run(){if(!alive)return;if(player!=null){try{if(player.isPlaying()){playTime=playerOffset+player.getCurrentPosition()/1000.0;if(playTime>=playEnd){player.pause();nextReview();}if(page==0){if(progress!=null&&!seeking)progress.setProgress((int)(playTime/Math.max(.01,session.duration)*10000));if(plot!=null){plot.playhead=playTime;plot.reveal(playTime);}if(timeLabel!=null)timeLabel.setText(format(playTime));}}if(playButton!=null)playButton.setText(player.isPlaying()?"Ⅱ":"▶");}catch(IllegalStateException e){releasePlayer();}}main.postDelayed(this,120);}};
    void recordMenu(){String[] options={"导入其他音频","从头播放全部","导出完整录音 WAV","导出完整录音 M4A","开始新的识别"};new AlertDialog.Builder(this).setItems(options,(d,w)->{switch(w){case 0:importAudio();break;case 1:stopPlayback();seek(0);togglePlayback();break;case 2:exportAudio(null,false);break;case 3:exportAudio(null,true);break;case 4:recordAction();break;}}).show();}
    void selectionMenu(int index){if(index<0||index>=session.selections.size())return;AudioSelection s=session.selections.get(index);String[] options={"重新识别",s.timeOnly()?"试听选区":"试听所选频段","导出音频 WAV","导出音频 M4A","导出声谱 PNG","删除选区"};new AlertDialog.Builder(this).setTitle("选区 "+(index+1)+" · "+s.label()).setItems(options,(d,w)->{switch(w){case 0:session.analyzeSelection(s);break;case 1:previewSelection(s);break;case 2:exportAudio(s,false);break;case 3:exportAudio(s,true);break;case 4:new AlertDialog.Builder(this).setTitle("声谱 PNG").setItems(new String[]{"带时间与频率坐标","带选框","干净的选区裁剪"},(d2,style)->exportPng(s,style)).show();break;case 5:session.selections.remove(s);session.active=Math.min(index,session.selections.size()-1);bindPlot();renderScopes();renderResults();break;}}).show();}
    void previewSelection(AudioSelection s){File src=session.audio;int token=++playbackVersion;io.execute(()->{try{File dst=AudioFiles.slice(src,new File(getCacheDir(),"preview-"+s.id+".wav"),s.start,s.end,s.low,s.high);main.post(()->{if(!alive||token!=playbackVersion)return;try{ensurePlayer(dst);playerOffset=s.start;playEnd=s.end;player.start();if(playButton!=null)playButton.setBackground(round(s.timeOnly()?accent():0xffff9500,23));message(s.timeOnly()?"正在回听选区":"正在试听所选频段");}catch(Exception e){message(e.getMessage());}});}catch(Exception e){message("选区试听失败："+e.getMessage());}});}
    File exportDir(){File d=new File(getCacheDir(),"exports");d.mkdirs();return d;}
    void exportAudio(AudioSelection s,boolean m4a){File src=session.audio;if(src==null)return;message("正在生成音频");io.execute(()->{try{String name=s==null?"完整录音":String.format(Locale.ROOT,"选区_%.1f-%.1fs",s.start,s.end);File wav=new File(exportDir(),name+".wav");if(s==null)NotebookStore.copy(src,wav);else AudioFiles.slice(src,wav,s.start,s.end,s.low,s.high);File result=m4a?AudioFiles.m4a(wav,new File(exportDir(),name+".m4a")):wav;main.post(()->shareFile(result,m4a?"audio/mp4":"audio/wav"));}catch(Exception e){message("导出失败："+e.getMessage());}});}
    void exportPng(AudioSelection s,int style){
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
    void shareFile(File f,String type){try{Uri uri=FileProvider.getUriForFile(this,getPackageName()+".files",f);Intent i=new Intent(Intent.ACTION_SEND).setType(type).putExtra(Intent.EXTRA_STREAM,uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);i.setClipData(ClipData.newRawUri("分享",uri));startActivity(Intent.createChooser(i,"分享"));}catch(Exception e){message("导出失败："+e.getMessage());}}
    void message(String s){main.post(()->{if(alive)Toast.makeText(this,s,Toast.LENGTH_LONG).show();});}
    LinearLayout column(){LinearLayout v=new LinearLayout(this);v.setOrientation(1);return v;}
    LinearLayout row(){LinearLayout v=column();v.setOrientation(0);v.setGravity(Gravity.CENTER_VERTICAL);return v;}
    TextView text(String value,float size,boolean bold){TextView t=new TextView(this);t.setText(value);t.setTextSize(size);t.setTextColor(0xff223136);t.setTypeface(Typeface.create("sans-serif",bold?Typeface.BOLD:Typeface.NORMAL));return t;}
    TextView caption(String value){TextView t=text(value,12,false);t.setTextColor(0xff798588);t.setLineSpacing(dp(3),1);return t;}
    TextView plain(String s,int size,Runnable r){TextView t=text(s,size,true);t.setTextColor(accent());t.setGravity(Gravity.CENTER);if(r!=null)t.setOnClickListener(v->r.run());return t;}
    TextView chip(String s,Runnable r){TextView t=plain(s,13,r);t.setPadding(dp(11),dp(5),dp(11),dp(5));t.setBackground(round(SpectrogramView.alpha(accent(),.09),10));return t;}
    TextView solid(String s,Runnable r){TextView t=chip(s,r);t.setBackground(round(accent(),10));t.setTextColor(Color.WHITE);return t;}
    TextView empty(String s){TextView t=text(s,14,false);t.setLineSpacing(dp(7),1);t.setPadding(dp(14),dp(20),dp(14),dp(20));t.setBackground(round(SpectrogramView.alpha(accent(),.055),18));return t;}
    GradientDrawable round(int color,int radius){GradientDrawable d=new GradientDrawable();d.setColor(color);d.setCornerRadius(dp(radius));return d;}
    void inset(LinearLayout parent,View v,int l,int t,int r,int b){inset(parent,v,l,t,r,b,-2);}
    void inset(LinearLayout parent,View v,int l,int t,int r,int b,int h){LinearLayout.LayoutParams p=new LinearLayout.LayoutParams(-1,h<0?h:dp(h));p.setMargins(dp(l),dp(t),dp(r),dp(b));parent.addView(v,p);}
    interface IndexAction{void run(int index);}
    LinearLayout segments(String[] values,int selected,IndexAction action){LinearLayout row=row();row.setPadding(dp(2),dp(2),dp(2),dp(2));row.setBackground(round(0x14748080,8));for(int i=0;i<values.length;i++){final int n=i;TextView t=plain(values[i],13,()->action.run(n));t.setTextColor(0xff28383a);if(i==selected){t.setBackground(round(Color.WHITE,6));t.setElevation(dp(1));}row.addView(t,new LinearLayout.LayoutParams(0,-1,1));}return row;}
    SeekBar slider(int max,int value,IndexAction action){SeekBar s=new SeekBar(this);s.setMax(max);s.setProgress(value);GradientDrawable track=round(0xffd2dadd,4),fill=round(accent(),4);
        android.graphics.drawable.ClipDrawable clip=new android.graphics.drawable.ClipDrawable(fill,Gravity.LEFT,android.graphics.drawable.ClipDrawable.HORIZONTAL);
        android.graphics.drawable.LayerDrawable layers=new android.graphics.drawable.LayerDrawable(new android.graphics.drawable.Drawable[]{track,clip});
        layers.setId(0,android.R.id.background);layers.setId(1,android.R.id.progress);
        for(int i=0;i<2;i++){layers.setLayerHeight(i,dp(6));layers.setLayerGravity(i,Gravity.CENTER_VERTICAL|Gravity.FILL_HORIZONTAL);}
        s.setProgressDrawable(layers);s.setProgressTintList(null);s.setProgressBackgroundTintList(null);
        GradientDrawable thumb=round(Color.WHITE,14);thumb.setSize(dp(36),dp(24));thumb.setStroke(dp(1),0xffe7ecee);
        s.setThumb(thumb);s.setThumbTintList(null);s.setThumbOffset(dp(18));s.setSplitTrack(false);s.setPadding(dp(18),dp(3),dp(18),dp(3));s.setMinimumHeight(dp(36));s.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener(){public void onProgressChanged(SeekBar b,int p,boolean user){if(user)action.run(p);}public void onStartTrackingTouch(SeekBar b){seeking=true;}public void onStopTrackingTouch(SeekBar b){seeking=false;}});return s;}
    TextWatcher watcher(Runnable r){return new TextWatcher(){public void beforeTextChanged(CharSequence s,int a,int c,int f){}public void onTextChanged(CharSequence s,int a,int b,int c){r.run();}public void afterTextChanged(Editable e){}};}
    int dp(float n){return Math.round(n*getResources().getDisplayMetrics().density);}
    String format(double sec){int n=(int)Math.max(0,sec);return String.format(Locale.CHINA,"%02d:%04.1f",n/60,Math.max(0,sec)%60);}
    View iconButton(String name,String description,Runnable click){FrameLayout f=new FrameLayout(this);Icon i=new Icon(name,name.equals("palette")?0xff35bd63:accent());FrameLayout.LayoutParams p=new FrameLayout.LayoutParams(dp(22),dp(22),Gravity.CENTER);f.addView(i,p);f.setContentDescription(description);f.setOnClickListener(v->click.run());return f;}
    final class Icon extends View {
        final String name;final Paint p=new Paint(3);final int color;
        Icon(String n,int c){super(MainActivity.this);name=n;color=c;}
        protected void onDraw(Canvas canvas){Canvas c=canvas;c.save();c.scale(getWidth()/24f,getHeight()/24f);p.setColor(color);p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(1.8f);p.setStrokeCap(Paint.Cap.ROUND);p.setStrokeJoin(Paint.Join.ROUND);
            if(name.equals("palette")){p.setStyle(Paint.Style.FILL);c.drawCircle(12,12,10,p);p.setColor(Color.WHITE);c.drawCircle(7,9,1.7f,p);c.drawCircle(12,6,1.7f,p);c.drawCircle(17,9,1.7f,p);c.drawCircle(8,15,1.7f,p);c.drawCircle(15,16,3,p);}
            else if(name.equals("location")){Path path=new Path();path.moveTo(3,10);path.lineTo(22,2);path.lineTo(14,22);path.lineTo(11,13);path.close();p.setStyle(Paint.Style.FILL);c.drawPath(path,p);}
            else if(name.equals("chart")){Path path=new Path();path.moveTo(2,2);path.lineTo(2,21);path.lineTo(22,21);c.drawPath(path,p);path.reset();path.moveTo(4,14);path.lineTo(9,9);path.lineTo(15,13);path.lineTo(21,6);c.drawPath(path,p);p.setStyle(Paint.Style.FILL);c.drawCircle(9,9,2,p);c.drawCircle(15,13,2,p);c.drawCircle(21,6,2,p);}
            else if(name.equals("leaf")){c.drawCircle(12,12,10,p);Path path=new Path();path.moveTo(7,7);path.cubicTo(18,6,18,15,15,17);path.cubicTo(7,18,5,11,7,7);c.drawPath(path,p);c.drawLine(8,9,15,16,p);}
            else if(name.equals("wave")){for(int i=0;i<7;i++){float h=new float[]{3,6,10,7,10,5,2}[i];c.drawLine(3+i*3,12-h,3+i*3,12+h,p);}}
            else if(name.equals("book")){Path a=new Path();a.moveTo(12,5);a.cubicTo(8,2,3,3,2,4);a.lineTo(2,20);a.cubicTo(6,18,9,19,12,21);a.cubicTo(15,19,18,18,22,20);a.lineTo(22,4);a.cubicTo(18,2,15,3,12,5);a.lineTo(12,21);c.drawPath(a,p);}
            else if(name.equals("map")){Path a=new Path();a.moveTo(2,5);a.lineTo(8,2);a.lineTo(16,5);a.lineTo(22,2);a.lineTo(22,19);a.lineTo(16,22);a.lineTo(8,19);a.lineTo(2,22);a.close();c.drawPath(a,p);c.drawLine(8,2,8,19,p);c.drawLine(16,5,16,22,p);}
            else{c.drawArc(3,3,21,21,-140,310,false,p);c.drawLine(2,2,2,8,p);c.drawLine(2,8,8,8,p);c.drawLine(12,7,12,12,p);c.drawLine(12,12,16,14,p);}c.restore();
        }
    }
}

