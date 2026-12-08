from pathlib import Path
root=Path(r'C:\Users\youandyourself\Documents\APP\BirdSoundAndroid')
src=root/'app/src/main/java/icu/webird/soundscape'
p=src/'MainActivity.java';s=p.read_text(encoding='utf-8-sig')
s=s.replace('getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR|View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);', 'if(Build.VERSION.SDK_INT>=30)getWindow().setDecorFitsSystemWindows(false);\n        getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE|View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN|View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION|View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR|View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);')
s=s.replace('else if(p==1)pages.stations(true);else pages.atlas(false);','else if(p==1)pages.stations(true);else if(p==2)pages.atlas(false);else if(p==3)pages.overview();else pages.dataHub();')
start=s.index('    void renderNav(){');end=s.index('    void clearPage()',start)
s=s[:start]+'''    void renderNav(){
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
'''+s[end:]
s=s.replace('TextView themeButton=plain("◉ "+themes[theme],12,()->new AlertDialog.Builder(this)', 'View themeButton=iconButton("palette","声谱主题",()->new AlertDialog.Builder(this)')
s=s.replace('bar.addView(themeButton,new LinearLayout.LayoutParams(0,dp(44),1));', 'themeButton.setBackground(round(0xbfffffff,24));LinearLayout leading=row();leading.addView(themeButton,new LinearLayout.LayoutParams(dp(42),dp(42)));bar.addView(leading,new LinearLayout.LayoutParams(0,dp(48),1));')
old='TextView region=plain("⌖ "+provinces[session.province],14,()->chooseRegion());region.setEnabled(!session.busy());region.setAlpha(session.busy()?.35f:1);trailing.addView(region,new LinearLayout.LayoutParams(dp(60),dp(44)));'
new='View region=iconButton("location","识别地区",()->chooseRegion());region.setBackground(round(0xbfffffff,24));region.setEnabled(!session.busy());region.setAlpha(session.busy()?.35f:1);trailing.addView(region,new LinearLayout.LayoutParams(dp(42),dp(42)));if(session.busy())history.setVisibility(View.GONE);'
assert old in s;s=s.replace(old,new)
s=s.replace('private boolean ', 'private boolean ')
# Source spacing: stage has 34pt bottom padding; drawer offsets -18 / -118.
s=s.replace('LinearLayout drawer=column();drawer.setPadding', 'if(!review)body.addView(new View(this),new LinearLayout.LayoutParams(-1,dp(34)));\n        LinearLayout drawer=column();drawer.setPadding')
s=s.replace('review?0:drawerRaised?8:16','review?0:drawerRaised?-118:-18')
# Rounded record control and a separately right-aligned time/count.
s=s.replace('TextView timeLabel,totalLabel,startButton,playButton,', 'TextView runMetrics,timeLabel,totalLabel,startButton,playButton,')
start=s.index('            startButton=chip(');end=s.index('            LinearLayout secondary=',start)
s=s[:start]+'''            LinearLayout recordControl=row();recordControl.setPadding(dp(14),0,dp(14),0);
            boolean running=session.recording||session.preparing;int tint=running?0xffdc414c:accent();
            recordControl.setBackground(round(SpectrogramView.alpha(tint(),.12),24));
            startButton=plain(session.preparing?"■ 取消准备":session.recording?"■ 停止识别":"◉ 开始识别",15,this::recordAction);
            startButton.setTextColor(tint);startButton.setGravity(Gravity.LEFT|Gravity.CENTER_VERTICAL);startButton.setEnabled(!session.analyzing||session.recording);
            recordControl.addView(startButton,new LinearLayout.LayoutParams(0,dp(44),1));
            runMetrics=caption(session.preparing?"模型加载与预热中":session.recording?format(session.duration)+" · 已分析 "+session.completed+" 次":"手动停止");
            runMetrics.setTextColor(tint);runMetrics.setTypeface(Typeface.DEFAULT_BOLD);recordControl.addView(runMetrics);
            recordControl.setOnClickListener(v->recordAction());inset(body,recordControl,16,14,16,0,44);
'''.replace('tint()','tint')+s[end:]
s=s.replace('startButton.setText("■ 停止识别     "+format(session.duration)+" · 已分析 "+session.completed+" 次");','runMetrics.setText(format(session.duration)+" · 已分析 "+session.completed+" 次");')
s=s.replace('Typeface.create(bold?"sans-serif-medium":"sans-serif",0)', 'Typeface.create("sans-serif",bold?Typeface.BOLD:Typeface.NORMAL)')
s=s.replace('return String.format(Locale.CHINA,"%02d:%02d",n/60,n%60);', 'return String.format(Locale.CHINA,"%02d:%04.1f",n/60,Math.max(0,sec)%60);')
needle='            if(name.equals("wave"))'
new='''            if(name.equals("palette")){c.drawCircle(12,12,10,p);p.setStyle(Paint.Style.FILL);c.drawCircle(7,9,1.7f,p);c.drawCircle(12,6,1.7f,p);c.drawCircle(17,9,1.7f,p);c.drawCircle(8,15,1.7f,p);c.drawCircle(15,16,3,p);}
            else if(name.equals("location")){Path path=new Path();path.moveTo(3,10);path.lineTo(22,2);path.lineTo(14,22);path.lineTo(11,13);path.close();p.setStyle(Paint.Style.FILL);c.drawPath(path,p);}
            else if(name.equals("chart")){Path path=new Path();path.moveTo(2,2);path.lineTo(2,21);path.lineTo(22,21);c.drawPath(path,p);path.reset();path.moveTo(4,14);path.lineTo(9,9);path.lineTo(15,13);path.lineTo(21,6);c.drawPath(path,p);p.setStyle(Paint.Style.FILL);c.drawCircle(9,9,2,p);c.drawCircle(15,13,2,p);c.drawCircle(21,6,2,p);}
            else if(name.equals("leaf")){c.drawCircle(12,12,10,p);Path path=new Path();path.moveTo(7,7);path.cubicTo(18,6,18,15,15,17);path.cubicTo(7,18,5,11,7,7);c.drawPath(path,p);c.drawLine(8,9,15,16,p);}
            else if(name.equals("wave"))'''
assert needle in s;s=s.replace(needle,new)
p.write_text(s,encoding='utf-8')
p=src/'Pages.java';s=p.read_text(encoding='utf-8-sig')
pos=s.index('    void atlas(boolean collection)')
add='''    void useAppBackground(){a.content.setBackground(new android.graphics.drawable.GradientDrawable(android.graphics.drawable.GradientDrawable.Orientation.TL_BR,new int[]{0xfffaf2e0,0xffe8f5e8,0xffe0f0f2}));}
    void overview(){
        LinearLayout p=page("总览");useAppBackground();LinearLayout hero=section("");
        Bird wagtail=a.atlas.find("whiwag");ImageView image=photo(wagtail,false,400);a.inset(hero,image,0,0,0,18,210);
        TextView hint=a.caption("生命声 × 环境声 × 人类活动声");hint.setTextColor(0xff34a968);hero.addView(hint);
        a.inset(hero,a.text("把一片土地的声音，翻译成生态感知数据。",34,true),0,18,0,18);
        TextView intro=a.text("鸟、蛙、虫、兽，风雨、水流、雷声，以及交通、机械和施工，都会在时间轴上留下生态线索。",16,false);intro.setTextColor(0xff78867e);intro.setLineSpacing(a.dp(5),1);hero.addView(intro);
        LinearLayout metrics=a.row();a.inset(hero,metrics,0,18,0,18);overviewMetrics(metrics);
        LinearLayout actions=a.row();TextView listen=a.solid("开始识别",()->a.navigate(0));listen.setBackground(a.round(0xff35aa65,12));actions.addView(listen,new LinearLayout.LayoutParams(0,a.dp(42),1));TextView stations=a.chip("查看站点",()->a.navigate(1));LinearLayout.LayoutParams action=new LinearLayout.LayoutParams(0,a.dp(42),1);action.leftMargin=a.dp(12);actions.addView(stations,action);hero.addView(actions);a.inset(p,hero,0,0,0,18);
        p.addView(a.text("声景信息来源",23,true));
        String[][] layers={{"生命声","物种存在、繁殖行为、昼夜节律和群落变化。"},{"环境声","风雨、水文、雷声和栖息地背景条件。"},{"人类声","交通、机械、施工与保护区干扰压力。"}};
        for(String[] item:layers){LinearLayout box=section(item[0]);box.addView(a.caption(item[1]));a.inset(p,box,0,12,0,0);}
        LinearLayout evidence=section("为什么要听见生态");TextView words=a.text("自动站点能覆盖清晨、夜晚、雨前雨后和迁徙季；音频本身也会保留为可复查证据，今天听不懂的声音，未来仍能被新模型和专家重新分析。",16,false);words.setLineSpacing(a.dp(5),1);evidence.addView(words);a.inset(p,evidence,0,18,0,18);
        LinearLayout flow=section("生态感知链路");String[][] steps={{"采集","站点与公众录音"},{"识别","物种与声音事件"},{"沉淀","位置、时间、音频证据"},{"判断","趋势、异常、治理成效"}};for(String[] step:steps)a.inset(flow,a.chip(step[0]+"     "+step[1],null),0,0,0,10,48);p.addView(flow);
        refreshMetrics(()->{if(metrics.isAttachedToWindow())overviewMetrics(metrics);});
    }
    void metric(LinearLayout row,int value,String label){LinearLayout tile=a.column();tile.setPadding(a.dp(10),a.dp(9),a.dp(8),a.dp(9));tile.setBackground(a.round(0xaaffffff,14));TextView number=a.text(String.valueOf(value),22,true);number.setTextColor(0xff329b60);tile.addView(number);tile.addView(a.caption(label));LinearLayout.LayoutParams lp=new LinearLayout.LayoutParams(0,-2,1);lp.rightMargin=a.dp(7);row.addView(tile,lp);}
    int stationMetric(String name){int sum=0;for(int i=0;i<stationList.length();i++){JSONObject station=stationList.optJSONObject(i);JSONObject stats=station==null?null:station.optJSONObject("stats");if(stats!=null)sum+=stats.optInt(name);}return sum;}
    void overviewMetrics(LinearLayout row){row.removeAllViews();try{List<Bird> all=a.atlas.load();metric(row,(int)all.stream().filter(b->b.supported).count(),"可识别鸟类");metric(row,all.size(),"全国图鉴");metric(row,stationMetric("recordings"),"站点录音");}catch(Exception e){a.message(e.getMessage());}}
    void refreshMetrics(Runnable update){a.io.execute(()->{try{JSONObject json=ApiClient.getJson("/api/mobile/stations");JSONArray list=json.optJSONArray("stations");if(list!=null)a.main.post(()->{stationList=list;update.run();});}catch(Exception ignored){}});}
    void dataHub(){
        LinearLayout p=page("数据");useAppBackground();p.addView(a.text("数据中台",34,true));TextView text=a.text("把录音、时间、地点、GPS、模型置信度和持续监测会话整理成可以分析、复核和训练的数据资产。",16,false);text.setTextColor(0xff748279);text.setLineSpacing(a.dp(5),1);a.inset(p,text,0,14,0,18);
        LinearLayout metrics=a.row();p.addView(metrics);Runnable render=()->{metrics.removeAllViews();metric(metrics,stationMetric("recordings"),"录音记录");metric(metrics,stationMetric("continuous_sessions"),"持续会话");metric(metrics,stationMetric("species_seen"),"已见物种");};render.run();refreshMetrics(()->{if(metrics.isAttachedToWindow())render.run();});
        LinearLayout chart=section("最近声景活跃度");chart.addView(new ActivityBars(a),new LinearLayout.LayoutParams(-1,a.dp(160)));a.inset(p,chart,0,18,0,18);p.addView(a.text("能力路线",23,true));
        for(String item:new String[]{"鸟类识别","多物种共现","行为与生态语义","局部生态模型","蛙类/昆虫/蝙蝠扩展"}){TextView capability=a.chip("✓  "+item,null);capability.setTextColor(0xff309d5e);capability.setGravity(Gravity.LEFT|Gravity.CENTER_VERTICAL);capability.setBackground(a.round(0xc7ffffff,18));a.inset(p,capability,0,12,0,0,50);}
    }
    static final class ActivityBars extends View {
        final Paint p=new Paint(3);final float[] values={.32f,.58f,.46f,.74f,.88f,.64f,.39f,.52f,.71f,.48f,.67f,.83f};
        ActivityBars(android.content.Context c){super(c);}
        protected void onDraw(Canvas c){float unit=getWidth()/12f;for(int i=0;i<12;i++){float top=getHeight()*(1-values[i]);p.setShader(new LinearGradient(0,top,0,getHeight(),0xff39ba6a,0xff4199b8,Shader.TileMode.CLAMP));c.drawRoundRect(i*unit+3,top,(i+1)*unit-3,getHeight(),8,8,p);p.setShader(null);p.setTextAlign(Paint.Align.CENTER);p.setTextSize(24);p.setColor(0xddffffff);c.drawText(""+(i+1),(i+.5f)*unit,getHeight()-8,p);}}
    }
'''
s=s[:pos]+add+s[pos:]
p.write_text(s,encoding='utf-8')
print('Five-tab navigation, overview/data source pages and screenshot controls restored')

