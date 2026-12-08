package icu.webird.soundscape;
import android.app.*;
import android.graphics.*;
import android.graphics.drawable.BitmapDrawable;
import android.media.MediaPlayer;
import android.net.Uri;
import android.os.Handler;
import android.util.LruCache;
import android.view.*;
import android.widget.*;
import org.json.*;
import java.io.*;
import java.net.*;
import java.util.*;

final class Pages {
    final MainActivity a;final LruCache<String,Bitmap> images=new LruCache<>(16*1024*1024){protected int sizeOf(String k,Bitmap b){return b.getByteCount();}};
    JSONArray stationList=new JSONArray();String selectedStation="";boolean continuous=true;
    Pages(MainActivity activity){a=activity;}
    LinearLayout page(String title){a.clearPage();a.content.addView(a.header(title,null));ScrollView scroll=new ScrollView(a);LinearLayout p=a.column();p.setPadding(a.dp(18),a.dp(12),a.dp(18),a.dp(24));scroll.addView(p);a.content.addView(scroll,new LinearLayout.LayoutParams(-1,0,1));return p;}
    LinearLayout section(String title){LinearLayout p=a.column();p.setPadding(a.dp(16),a.dp(14),a.dp(16),a.dp(14));p.setBackground(a.round(0xdfffffff,22));if(!title.isEmpty())a.inset(p,a.text(title,19,true),0,0,0,12);return p;}
    void useAppBackground(){a.content.setBackground(new android.graphics.drawable.GradientDrawable(android.graphics.drawable.GradientDrawable.Orientation.TL_BR,new int[]{0xfffaf2e0,0xffe8f5e8,0xffe0f0f2}));}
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
        LinearLayout chart=section("最近声景活跃度");ActivityBars bars=new ActivityBars(a);chart.addView(bars,new LinearLayout.LayoutParams(-1,a.dp(150)));refreshActivity(bars);a.inset(p,chart,0,18,0,18);p.addView(a.text("能力路线",23,true));
        for(String item:new String[]{"鸟类识别","多物种共现","行为与生态语义","局部生态模型","蛙类/昆虫/蝙蝠扩展"}){TextView capability=a.chip("✓  "+item,null);capability.setTextColor(0xff309d5e);capability.setGravity(Gravity.LEFT|Gravity.CENTER_VERTICAL);capability.setBackground(a.round(0xc7ffffff,18));a.inset(p,capability,0,12,0,0,50);}
    }
    void refreshActivity(ActivityBars bars){
        a.io.execute(()->{try{
            JSONArray list=stationList;if(list.length()==0)list=ApiClient.getJson("/api/mobile/stations").getJSONArray("stations");
            JSONObject selected=null;for(int i=0;i<list.length();i++){JSONObject item=list.optJSONObject(i);if(item!=null&&(selected==null||item.optString("id").equals(selectedStation)))selected=item;}
            if(selected==null)return;JSONObject response=ApiClient.getJson("/api/mobile/stations/"+encode(selected.optString("id"))+"/recordings?mode=single&limit=20");
            JSONArray records=response.optJSONArray("recordings");int count=records==null?0:Math.min(12,records.length());if(count==0)return;
            a.main.post(()->{if(!bars.isAttachedToWindow())return;for(int i=0;i<12;i++)bars.values[11-i]=i<count?(float)(.35+Math.min(.65,(count-i)/(double)count)):.18f;bars.invalidate();});
        }catch(Exception ignored){}});
    }
    static final class ActivityBars extends View {
        final Paint p=new Paint(3);final float[] values={.32f,.58f,.46f,.74f,.88f,.64f,.39f,.52f,.71f,.48f,.67f,.83f};
        ActivityBars(android.content.Context c){super(c);}
        protected void onDraw(Canvas c){float unit=getWidth()/12f;for(int i=0;i<12;i++){float top=getHeight()*(1-values[i]);p.setShader(new LinearGradient(0,top,0,getHeight(),0xff39ba6a,0xff4199b8,Shader.TileMode.CLAMP));c.drawRoundRect(i*unit+3,top,(i+1)*unit-3,getHeight(),8,8,p);p.setShader(null);p.setTextAlign(Paint.Align.CENTER);p.setTextSize(24);p.setColor(0xddffffff);c.drawText(""+(i+1),(i+.5f)*unit,getHeight()-8,p);}}
    }
    void atlas(boolean collection){
        a.clearPage();useAppBackground();a.inset(a.content,a.segments(new String[]{"全部鸟类","我的图册"},collection?1:0,i->atlas(i==1)),16,5,16,8,32);
        a.content.addView(a.header(collection?"我的图册":"鸟类图鉴",null));LinearLayout container=a.column();a.content.addView(container,new LinearLayout.LayoutParams(-1,0,1));
        if(collection){ScrollView scroll=new ScrollView(a);LinearLayout list=a.column();list.setPadding(a.dp(18),a.dp(18),a.dp(18),a.dp(24));scroll.addView(list);container.addView(scroll);Set<String> mine=a.notebook.confirmedCodes();if(mine.isEmpty())list.addView(a.empty("从一声鸟鸣开始\n在录音记录中确认鸟种，它就会出现在这里。"));try{for(Bird b:a.atlas.load())if(mine.contains(b.code)){LinearLayout row=a.row();row.addView(photo(b,true,84),new LinearLayout.LayoutParams(a.dp(84),a.dp(84)));TextView name=a.text(b.name+"  ›",17,true);name.setPadding(a.dp(12),0,0,0);row.addView(name,new LinearLayout.LayoutParams(0,-2,1));row.setOnClickListener(v->collected(b));a.inset(list,row,0,0,0,14);}}catch(Exception e){a.message(e.getMessage());}return;}
        EditText query=edit("搜索鸟名、学名或 code","");query.setSingleLine(true);query.setBackground(a.round(0x12607070,10));a.inset(container,query,18,4,18,8,40);
        ScrollView scroll=new ScrollView(a);LinearLayout list=a.column();list.setPadding(a.dp(18),a.dp(8),a.dp(18),a.dp(20));scroll.addView(list);container.addView(scroll,new LinearLayout.LayoutParams(-1,0,1));
        Runnable render=()->{try{
            list.removeAllViews();List<Bird> all=a.atlas.load();long supported=all.stream().filter(b->b.supported).count();
            LinearLayout head=a.column();head.addView(a.text("全国鸟类图鉴",23,true));a.inset(head,a.caption("当前口径：全国图鉴 "+all.size()+" 类，云端模型可识别 "+supported+" 种。"),0,10,0,10);head.addView(a.chip(all.size()+"  图鉴条目       "+supported+"  可识别",null));a.inset(list,head,0,8,0,18);
            String q=query.getText().toString().trim().toLowerCase(Locale.ROOT);int count=0;
            for(Bird b:all){if(!q.isEmpty()&&!(b.name+" "+b.code+" "+b.commonName+" "+b.scientificName).toLowerCase(Locale.ROOT).contains(q))continue;if(count++>=80)break;
                LinearLayout row=a.row();row.addView(photo(b,false,72),new LinearLayout.LayoutParams(a.dp(72),a.dp(72)));LinearLayout labels=a.column();labels.setPadding(a.dp(12),0,a.dp(5),0);
                TextView title=a.text(b.name+(b.supported?"  可识别":""),16,true);labels.addView(title);a.inset(labels,a.caption(b.code+" · "+b.scientificName),0,4,0,4);TextView desc=a.caption(b.description);desc.setMaxLines(2);labels.addView(desc);row.addView(labels,new LinearLayout.LayoutParams(0,-2,1));row.addView(a.caption("›"));row.setOnClickListener(v->birdDetail(b));a.inset(list,row,0,0,0,18);
            }if(count==0)list.addView(a.empty("没有匹配的鸟类"));
        }catch(Exception e){a.message(e.getMessage());}};
        query.addTextChangedListener(a.watcher(render));render.run();
    }
    Dialog sheet(String title,LinearLayout body){Dialog d=new Dialog(a);LinearLayout root=a.column();root.setBackground(a.round(a.colors[a.theme][0],24));LinearLayout bar=a.row();TextView t=a.text(title,17,true);t.setGravity(Gravity.CENTER);bar.addView(t,new LinearLayout.LayoutParams(0,a.dp(50),1));TextView done=a.plain("完成",15,d::dismiss);bar.addView(done,new LinearLayout.LayoutParams(a.dp(62),a.dp(50)));root.addView(bar);ScrollView sv=new ScrollView(a);sv.addView(body);root.addView(sv,new LinearLayout.LayoutParams(-1,0,1));d.setContentView(root);d.getWindow().setBackgroundDrawableResource(android.R.color.transparent);d.getWindow().setLayout(-1,(int)(a.getResources().getDisplayMetrics().heightPixels*.9));d.getWindow().setGravity(Gravity.BOTTOM);d.show();d.getWindow().setLayout(-1,(int)(a.getResources().getDisplayMetrics().heightPixels*.9));return d;}
    void history(){if(a.session.busy())return;LinearLayout p=a.column();p.setPadding(a.dp(18),a.dp(14),a.dp(18),a.dp(24));Dialog d=sheet("我的录音",p);List<RecordingRecord> records=a.notebook.all();if(records.isEmpty())p.addView(a.empty("还没有录音记录\n识别完成后会保存在本机。"));for(RecordingRecord r:records){LinearLayout row=recordRow(r);row.setOnClickListener(v->recordDetail(r));a.inset(p,row,0,0,0,10);}}
    LinearLayout recordRow(RecordingRecord r){LinearLayout row=section("");row.addView(a.text((r.favorite?"★ ":"∿ ")+r.title+"  ›",16,true));a.inset(row,a.caption(String.format(Locale.CHINA,"%.1f 秒 · %d 种已确认",r.duration,r.confirmedCodes.size())),0,6,0,0);return row;}
    void recordDetail(RecordingRecord r){
        LinearLayout p=a.column();p.setPadding(a.dp(18),a.dp(14),a.dp(18),a.dp(24));Dialog dialog=sheet("录音详情",p);
        LinearLayout form=section("录音");EditText title=edit("名称",r.title),site=edit("本地观察地点（不会绑定硬件站点）",r.localSite),note=edit("备注",r.note);form.addView(title);
        Switch favorite=new Switch(a);favorite.setText("收藏录音");favorite.setChecked(r.favorite);a.inset(form,favorite,0,8,0,8,40);form.addView(site);form.addView(note);
        audioPlayer(form,a.notebook.audio(r).getAbsolutePath(),dialog);
        a.inset(form,a.chip("↑ 导出原始音频",()->a.shareFile(a.notebook.audio(r),"audio/wav")),0,12,0,0,42);a.inset(p,form,0,0,0,18);
        LinearLayout birds=section("鸟种 · 请结合回听确认");if(r.birds.isEmpty())birds.addView(a.caption("没有保存的本地鸟种候选"));
        for(Prediction candidate:r.birds){
            Bird b=a.atlas.find(candidate.code);LinearLayout row=a.row();row.addView(photo(b,false,48),new LinearLayout.LayoutParams(a.dp(48),a.dp(48)));LinearLayout label=a.column();label.setPadding(a.dp(10),0,0,0);label.addView(a.text(b==null?candidate.name:b.name,15,true));TextView state=a.caption(String.format(Locale.CHINA,"%.1f%% · %s",candidate.probability*100,r.confirmedCodes.contains(candidate.code)?"用户已确认":"待确认"));label.addView(state);row.addView(label,new LinearLayout.LayoutParams(0,-2,1));
            Switch confirmed=new Switch(a);confirmed.setContentDescription("确认 "+(b==null?candidate.name:b.name));confirmed.setChecked(r.confirmedCodes.contains(candidate.code));confirmed.setOnCheckedChangeListener((v,on)->{if(on){if(!r.confirmedCodes.contains(candidate.code))r.confirmedCodes.add(candidate.code);}else r.confirmedCodes.remove(candidate.code);save(r);state.setText(String.format(Locale.CHINA,"%.1f%% · %s",candidate.probability*100,on?"用户已确认":"待确认"));});row.addView(confirmed);a.inset(birds,row,0,0,0,8);if(b!=null)a.inset(birds,a.plain("查看物种资料  ›",13,()->birdDetail(b)),0,0,0,14,32);
        }a.inset(p,birds,0,0,0,14);p.addView(a.caption("关闭确认开关即可撤回；模型候选本身不会算作已收集。所有记录保存在本机。"));
        Runnable update=()->{r.title=title.getText().toString();r.localSite=site.getText().toString();r.note=note.getText().toString();r.favorite=favorite.isChecked();save(r);};title.addTextChangedListener(a.watcher(update));site.addTextChangedListener(a.watcher(update));note.addTextChangedListener(a.watcher(update));favorite.setOnCheckedChangeListener((v,on)->update.run());
    }
    void save(RecordingRecord r){try{a.notebook.update(r);}catch(Exception e){a.message(e.getMessage());}}
    EditText edit(String hint,String value){EditText e=new EditText(a);e.setTextSize(15);e.setHint(hint);e.setText(value);e.setPadding(a.dp(10),a.dp(10),a.dp(10),a.dp(10));e.setBackgroundColor(Color.TRANSPARENT);e.setSingleLine(!hint.equals("备注"));return e;}
    void collected(Bird b){
        LinearLayout p=a.column();p.setPadding(a.dp(18),a.dp(14),a.dp(18),a.dp(24));sheet(b.name,p);ImageView img=photo(b,true,320);img.setScaleType(ImageView.ScaleType.FIT_CENTER);p.addView(img,new LinearLayout.LayoutParams(-1,a.dp(220)));TextView name=a.text(b.name,24,true);name.setGravity(Gravity.CENTER);a.inset(p,name,0,12,0,8);TextView info=a.caption("由你确认的鸟声记录");info.setGravity(Gravity.CENTER);p.addView(info);a.inset(p,a.chip("↑ 分享图册卡片",()->shareCard(b,img)),0,14,0,14,42);a.inset(p,a.chip("查看真实照片与物种资料  ›",()->birdDetail(b)),0,0,0,20,42);p.addView(a.text("相关录音",19,true));
        for(RecordingRecord r:a.notebook.all())if(r.confirmedCodes.contains(b.code)){LinearLayout row=recordRow(r);row.setOnClickListener(v->recordDetail(r));a.inset(p,row,0,12,0,0);}a.inset(p,a.caption("分享的是静态图片，不含音频，也不会自动上传录音。"),0,20,0,0);
    }
    void shareCard(Bird b,ImageView image){try{if(!(image.getDrawable() instanceof BitmapDrawable)){a.message("图片仍在加载，请稍后再分享");return;}Bitmap src=((BitmapDrawable)image.getDrawable()).getBitmap();Bitmap result=Bitmap.createBitmap(752,960,Bitmap.Config.ARGB_8888);Canvas c=new Canvas(result);c.drawColor(0xfff7f5eb);float scale=Math.min(640f/src.getWidth(),640f/src.getHeight());float w=src.getWidth()*scale,h=src.getHeight()*scale;c.drawBitmap(src,null,new RectF((752-w)/2,56+(640-h)/2,(752+w)/2,56+(640+h)/2),new Paint(3));Paint p=new Paint(3);p.setColor(0xff243238);p.setTextAlign(Paint.Align.CENTER);p.setTypeface(Typeface.DEFAULT_BOLD);p.setTextSize(56);c.drawText(b.name,376,786,p);p.setTypeface(Typeface.DEFAULT);p.setTextSize(30);c.drawText("我的鸟声图册 · 用户确认",376,862,p);File f=new File(a.exportDir(),"图册_"+b.code+".png");try(FileOutputStream out=new FileOutputStream(f)){result.compress(Bitmap.CompressFormat.PNG,100,out);}result.recycle();a.shareFile(f,"image/png");}catch(Exception e){a.message("图卡生成失败："+e.getMessage());}}
    void birdDetail(Bird b){
        LinearLayout p=a.column();p.setPadding(a.dp(18),a.dp(14),a.dp(18),a.dp(24));sheet(b.name,p);
        if(a.session.recording)a.inset(p,a.caption("录音与实时识别仍在继续"),0,0,0,12);
        ImageView image=photo(b,false,1400);p.addView(image,new LinearLayout.LayoutParams(-1,a.dp(280)));LinearLayout details=section("");details.addView(a.caption(b.code));a.inset(details,a.text(b.name,34,true),0,10,0,8);TextView sci=a.text(b.scientificName,17,false);sci.setTypeface(Typeface.DEFAULT,Typeface.ITALIC);details.addView(sci);TextView description=a.text(b.description,16,false);description.setTextColor(0xff718078);description.setLineSpacing(a.dp(6),1);a.inset(details,description,0,12,0,0);a.inset(p,details,0,18,0,18);
        LinearLayout dist=section("分布与观察记录");p.addView(dist);TextView status=a.caption("正在加载分布数据");dist.addView(status);
        a.io.execute(()->{try{JSONObject result=ApiClient.getJson("/distributions/"+encode(b.code)+".json");JSONObject bird=result.optJSONObject("bird");if(bird==null)bird=result;JSONObject data=bird; a.main.post(()->{dist.removeView(status);distribution(dist,data,b);});}catch(Exception e){a.main.post(()->{dist.removeView(status);distribution(dist,b.distribution,b);});}});
    }
    void distribution(LinearLayout p,JSONObject data,Bird b){
        JSONArray points=data.optJSONArray("distribution_points");if(points==null)points=data.optJSONArray("points");JSONObject gbif=data.optJSONObject("gbif_distribution");if(gbif!=null&&gbif.optJSONArray("points")!=null)points=gbif.optJSONArray("points");
        List<GeoMap.Point> positions=new ArrayList<>();if(points!=null)for(int i=0;i<points.length();i++){JSONObject x=points.optJSONObject(i);if(x==null)continue;double lat=x.optDouble("lat",x.optDouble("latitude",Double.NaN)),lon=x.optDouble("lon",x.optDouble("longitude",Double.NaN));if(Double.isFinite(lat)&&Double.isFinite(lon))positions.add(new GeoMap.Point(lat,lon,x.optString("name",b.name)));}
        if(!positions.isEmpty()){GeoMap map=new GeoMap(a,positions,false);a.inset(p,map,0,0,0,12,260);}p.addView(a.caption("记录地区："+(b.provinces.isEmpty()?"暂无省级记录":String.join("、",b.provinces))));if(positions.isEmpty())a.inset(p,a.caption("暂无可用的分布坐标"),0,8,0,0);else a.inset(p,a.caption("分布记录点 "+positions.size()+" · "+(gbif!=null?"GBIF":"图鉴资料")),0,8,0,0);
    }
    ImageView photo(Bird b,boolean illustration,int pixels){
        ImageView image=new ImageView(a);image.setScaleType(illustration?ImageView.ScaleType.FIT_CENTER:ImageView.ScaleType.CENTER_CROP);image.setBackground(a.round(0xffe0ebe1,14));image.setClipToOutline(true);if(b==null)return image;String key=(illustration?"i:":"p:")+b.code+":"+(pixels>500?"large":"small");Bitmap cached=images.get(key);if(cached!=null){image.setImageBitmap(cached);return image;}
        a.io.execute(()->{Bitmap bitmap=null;try{if(illustration)try(InputStream in=a.getAssets().open("NotebookIllustrations/"+b.code+".jpg")){bitmap=BitmapFactory.decodeStream(in);}catch(IOException ignored){}if(bitmap==null)try(InputStream in=a.getAssets().open("BirdThumbnails/"+b.code+".jpg")){bitmap=BitmapFactory.decodeStream(in);}if(bitmap!=null){Bitmap local=bitmap;images.put(key,local);a.main.post(()->image.setImageBitmap(local));}
            if(!illustration&&pixels>500&&!b.image.isEmpty()){String url=resource(b.image);HttpURLConnection c=(HttpURLConnection)new URL(url).openConnection();c.setConnectTimeout(10000);c.setReadTimeout(15000);File file=new File(a.getCacheDir(),"photo-"+b.code+".jpg");try{if(!file.exists())try(InputStream in=c.getInputStream();FileOutputStream out=new FileOutputStream(file)){byte[] bytes=new byte[16384];int n;while((n=in.read(bytes))>=0)out.write(bytes,0,n);}BitmapFactory.Options opt=new BitmapFactory.Options();opt.inJustDecodeBounds=true;BitmapFactory.decodeFile(file.getAbsolutePath(),opt);opt.inSampleSize=Math.max(1,Math.max(opt.outWidth,opt.outHeight)/1400);opt.inJustDecodeBounds=false;Bitmap remote=BitmapFactory.decodeFile(file.getAbsolutePath(),opt);if(remote!=null){images.put(key,remote);a.main.post(()->image.setImageBitmap(remote));}}finally{c.disconnect();}}
        }catch(Exception ignored){} });return image;
    }
    void stations(boolean local){
        a.clearPage();useAppBackground();a.inset(a.content,a.segments(new String[]{"我的观察地点","硬件监测站点"},local?0:1,i->stations(i==0)),16,5,16,8,32);a.content.addView(a.header(local?"观察地点":"站点网络",null));
        ScrollView scroll=new ScrollView(a);LinearLayout p=a.column();p.setPadding(a.dp(18),a.dp(12),a.dp(18),a.dp(24));scroll.addView(p);a.content.addView(scroll,new LinearLayout.LayoutParams(-1,0,1));
        if(local){TreeMap<String,List<RecordingRecord>> places=new TreeMap<>();for(RecordingRecord r:a.notebook.all())if(!r.localSite.trim().isEmpty())places.computeIfAbsent(r.localSite,k->new ArrayList<>()).add(r);if(places.isEmpty())p.addView(a.empty("在录音详情中填写观察地点，即可在这里按地点整理。手机记录不会自动绑定远程硬件。"));for(String place:places.keySet()){a.inset(p,a.text(place,20,true),0,10,0,12);for(RecordingRecord r:places.get(place)){LinearLayout row=recordRow(r);row.setOnClickListener(v->recordDetail(r));a.inset(p,row,0,0,0,10);}}return;}
        File cache=new File(a.getCacheDir(),"stations.json");if(stationList.length()==0&&cache.exists())try{stationList=new JSONObject(new String(java.nio.file.Files.readAllBytes(cache.toPath()),java.nio.charset.StandardCharsets.UTF_8)).getJSONArray("stations");}catch(Exception ignored){}
        Runnable render=()->renderStations(p);render.run();a.io.execute(()->{try{JSONObject response=ApiClient.getJson("/api/mobile/stations");JSONArray list=response.getJSONArray("stations");try(FileOutputStream out=new FileOutputStream(cache)){out.write(response.toString().getBytes(java.nio.charset.StandardCharsets.UTF_8));}a.main.post(()->{stationList=list;if(p.isAttachedToWindow())render.run();});}catch(Exception e){a.main.post(()->{if(p.isAttachedToWindow())a.inset(p,a.chip("加载失败，点击重试",()->stations(false)),0,12,0,0,42);});}});
    }
    void renderStations(LinearLayout p){
        p.removeAllViews();if(stationList.length()==0){p.addView(a.empty("正在加载站点"));return;}JSONObject selected=null;List<GeoMap.Point> points=new ArrayList<>();for(int i=0;i<stationList.length();i++){JSONObject station=stationList.optJSONObject(i);if(station==null)continue;if(selected==null||station.optString("id").equals(selectedStation))selected=station;double lat=station.optDouble("gps_lat",station.optDouble("lat",Double.NaN)),lon=station.optDouble("gps_lon",station.optDouble("lon",Double.NaN));if(Double.isFinite(lat)&&Double.isFinite(lon))points.add(new GeoMap.Point(lat,lon,station.optString("name")));}
        if(selected==null)return;selectedStation=selected.optString("id");JSONObject station=selected;
        double chosenLat=station.optDouble("gps_lat",station.optDouble("lat",Double.NaN)),chosenLon=station.optDouble("gps_lon",station.optDouble("lon",Double.NaN));
        if(Double.isFinite(chosenLat)&&Double.isFinite(chosenLon)){points.removeIf(x->x.lat==chosenLat&&x.lon==chosenLon);points.add(0,new GeoMap.Point(chosenLat,chosenLon,station.optString("name")));}
        GeoMap map=new GeoMap(a,points,true);a.inset(p,map,0,0,0,18,330);
        HorizontalScrollView chooser=new HorizontalScrollView(a);LinearLayout choices=a.row();chooser.addView(choices);for(int i=0;i<stationList.length();i++){JSONObject s=stationList.optJSONObject(i);if(s==null)continue;TextView button=a.scope(s.optString("short_name",s.optString("name")),s.optString("id").equals(selectedStation),a.accent(),()->{selectedStation=s.optString("id");renderStations(p);});choices.addView(button);}a.inset(p,chooser,0,0,0,18);
        LinearLayout overview=section(station.optString("name"));overview.addView(a.caption(station.optString("location")+" · "+station.optString("status")));a.inset(overview,a.caption(station.optString("hardware")+" · "+station.optString("role")),0,8,0,8);JSONObject stats=station.optJSONObject("stats");if(stats!=null)overview.addView(a.chip(stats.optInt("recordings")+"  录音     "+stats.optInt("continuous_sessions")+"  会话     "+stats.optInt("species_seen")+"  物种",null));a.inset(p,overview,0,0,0,18);
        a.inset(p,a.segments(new String[]{"持续监测","单次监测"},continuous?0:1,i->{continuous=i==0;renderStations(p);}),0,0,0,18,34);
        LinearLayout records=a.column();p.addView(records);String id=selectedStation;loadPage(records,id,continuous,null,null);
    }
    void loadPage(LinearLayout list,String station,boolean sessions,String sessionId,String cursor){
        TextView loading=a.caption("正在加载");a.inset(list,loading,0,10,0,10);String base="/api/mobile/stations/"+encode(station);
        String path=sessions?base+"/sessions?limit=20":sessionId==null?base+"/recordings?mode=single&limit=20":base+"/sessions/"+encode(sessionId)+"/recordings?limit=20";
        if(cursor!=null)path+="&cursor="+encode(cursor);String url=path;
        a.io.execute(()->{try{JSONObject root=ApiClient.getJson(url);JSONArray rows=root.optJSONArray(sessions?"sessions":"recordings");a.main.post(()->{
            if(!list.isAttachedToWindow())return;list.removeView(loading);if(rows==null||rows.length()==0){list.addView(a.empty(sessions?"暂无持续监测会话":"暂无录音"));return;}
            for(int i=0;i<rows.length();i++){JSONObject record=rows.optJSONObject(i);if(record==null)continue;LinearLayout card=section(sessions?record.optString("started_at","持续监测"):record.optString("best_bird","未识别到可信鸟类"));
                card.addView(a.caption(sessions?record.optInt("recording_count")+" 段录音 · "+record.optInt("species_count")+" 种鸟 · "+(record.optBoolean("is_active")?"监测中":"已结束"):record.optString("received_at")+" · "+record.optInt("duration_sec")+" 秒 · "+record.optString("best_conf")));
                card.setOnClickListener(v->{if(sessions)sessionDetail(station,record);else remoteRecord(station,record);});a.inset(list,card,0,0,0,12);
            }
            if(root.optBoolean("has_more")&&!root.isNull("next_cursor")){TextView more=a.chip("加载更多",null);more.setOnClickListener(v->{list.removeView(more);loadPage(list,station,sessions,sessionId,root.optString("next_cursor"));});a.inset(list,more,0,8,0,8,42);}
        });}catch(Exception e){a.main.post(()->{list.removeView(loading);TextView retry=a.chip("加载失败 · 点击重试",()->loadPage(list,station,sessions,sessionId,cursor));a.inset(list,retry,0,8,0,8,42);});}});
    }
    void sessionDetail(String station,JSONObject session){LinearLayout p=a.column();p.setPadding(a.dp(18),a.dp(14),a.dp(18),a.dp(24));sheet("持续监测会话",p);a.inset(p,a.text(session.optString("started_at"),23,true),0,0,0,12);a.inset(p,a.caption(session.optInt("recording_count")+" 段录音 · "+session.optInt("species_count")+" 种鸟"),0,0,0,12);JSONArray top=session.optJSONArray("top_birds");if(top!=null){StringBuilder text=new StringBuilder();for(int i=0;i<top.length();i++){JSONObject b=top.optJSONObject(i);if(b!=null)text.append(b.optString("name")).append(" · ").append(b.optInt("count")).append(" 次\n");}p.addView(a.caption(text.toString()));}loadPage(p,station,false,session.optString("id"),null);}
    void remoteRecord(String station,JSONObject seed){LinearLayout p=a.column();p.setPadding(a.dp(18),a.dp(14),a.dp(18),a.dp(24));Dialog d=sheet("录音详情",p);TextView loading=a.caption("正在加载这条记录的 Top5 详情");p.addView(loading);a.io.execute(()->{try{JSONObject root=ApiClient.getJson("/api/mobile/stations/"+encode(station)+"/recordings/"+encode(seed.optString("id")));JSONObject record=root.optJSONObject("recording");if(record==null)record=root;JSONObject data=record;a.main.post(()->{p.removeAllViews();a.inset(p,a.caption(data.optString("model_label","模型输出")),0,0,0,10);a.inset(p,a.text(data.optString("best_bird","未识别到可信鸟类"),30,true),0,0,0,10);a.inset(p,a.caption(data.optString("received_at")),0,0,0,18);if(!data.optString("audio_url").isEmpty())audioPlayer(p,resource(data.optString("audio_url")),d);JSONArray results=data.optJSONArray("results");if(results!=null)for(int i=0;i<results.length();i++){JSONObject x=results.optJSONObject(i);if(x==null)continue;Bird b=a.atlas.find(x.optString("code"));LinearLayout card=section(x.optString("name"));card.addView(a.caption(x.optString("prob")));if(b!=null)card.setOnClickListener(v->birdDetail(b));a.inset(p,card,0,12,0,0);}});}catch(Exception e){a.main.post(()->loading.setText("Top5 详情加载失败："+e.getMessage()));}});}
    void audioPlayer(LinearLayout p,String path,Dialog dialog){
        LinearLayout card=section("原始录音");TextView play=a.chip("▶ 播放",null),clock=a.caption("00:00");SeekBar seek=new SeekBar(a);seek.setMax(1000);card.addView(play,new LinearLayout.LayoutParams(-1,a.dp(40)));card.addView(seek);card.addView(clock);a.inset(p,card,0,12,0,0);
        MediaPlayer player=new MediaPlayer();boolean[] ready={false},closed={false};Handler h=new Handler();
        try{player.setDataSource(path);player.setOnPreparedListener(m->{ready[0]=true;clock.setText(a.format(m.getDuration()/1000.0));});player.setOnErrorListener((m,w,e)->{play.setText("音频加载失败");return true;});player.prepareAsync();}catch(Exception e){play.setText("音频无法播放");}
        play.setOnClickListener(v->{if(ready[0]){if(player.isPlaying())player.pause();else player.start();}});
        seek.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener(){public void onProgressChanged(SeekBar s,int v,boolean user){if(user&&ready[0])player.seekTo((int)(v*player.getDuration()/1000.0));}public void onStartTrackingTouch(SeekBar s){}public void onStopTrackingTouch(SeekBar s){}});
        Runnable tick=new Runnable(){public void run(){if(closed[0])return;if(ready[0])try{play.setText(player.isPlaying()?"Ⅱ 暂停":"▶ 播放");seek.setProgress((int)(player.getCurrentPosition()*1000.0/Math.max(1,player.getDuration())));clock.setText(a.format(player.getCurrentPosition()/1000.0)+" / "+a.format(player.getDuration()/1000.0));}catch(IllegalStateException ignored){}h.postDelayed(this,200);}};h.post(tick);dialog.setOnDismissListener(d->{closed[0]=true;h.removeCallbacks(tick);player.release();});
    }
    static String encode(String s){return Uri.encode(s);}
    static String resource(String path){if(path.startsWith("http://124.221.43.69:8000"))return ApiClient.BASE+path.substring("http://124.221.43.69:8000".length());return path.startsWith("https://")?path:ApiClient.BASE+(path.startsWith("/")?"":"/")+path;}
}

