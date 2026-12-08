package icu.webird.soundscape;
import android.content.*;
import android.graphics.*;
import android.net.Uri;
import android.util.LruCache;
import android.view.*;
import java.io.*;
import java.net.*;
import java.util.*;
import java.util.concurrent.*;

final class GeoMap extends View {
    static final class Point{final double lat,lon;final String label;Point(double a,double o,String l){lat=a;lon=o;label=l;}}
    final MainActivity a;final List<Point> points;final Paint paint=new Paint(3);
    static final LruCache<String,Bitmap> tiles=new LruCache<>(48);
    static final ExecutorService network=Executors.newFixedThreadPool(2);
    static final Set<String> pending=ConcurrentHashMap.newKeySet();static final Map<String,Long> failures=new ConcurrentHashMap<>();
    double centerX,centerY;int zoom;float lastX,lastY;final ScaleGestureDetector scale;boolean scaling;
    GeoMap(MainActivity activity,List<Point> pts,boolean station){super(activity);a=activity;points=pts;zoom=station?12:4;Point first=points.isEmpty()?new Point(32,118,""):points.get(0);centerX=mx(first.lon);centerY=my(first.lat);if(!station){centerX=mx(105);centerY=my(35);}setBackground(a.round(0xffe6ece5,26));setClipToOutline(true);setContentDescription("地图，可拖动和双指缩放");scale=new ScaleGestureDetector(a,new ScaleGestureDetector.SimpleOnScaleGestureListener(){float factor=1;public boolean onScale(ScaleGestureDetector d){factor*=d.getScaleFactor();if(factor>1.45){zoom=Math.min(18,zoom+1);factor=1;}if(factor<.7){zoom=Math.max(2,zoom-1);factor=1;}invalidate();return true;}});}
    double mx(double lon){return(lon+180)/360;}double my(double lat){double r=Math.toRadians(Math.max(-85,Math.min(85,lat)));return(1-Math.log(Math.tan(r)+1/Math.cos(r))/Math.PI)/2;}
    protected void onDraw(Canvas c){
        c.drawColor(0xffe6ece5);int n=1<<zoom;double size=256.0*n,ox=centerX*size-getWidth()/2.0,oy=centerY*size-getHeight()/2.0;
        for(int y=(int)Math.floor(oy/256);y<=(int)Math.floor((oy+getHeight())/256);y++)for(int x=(int)Math.floor(ox/256);x<=(int)Math.floor((ox+getWidth())/256);x++){
            if(y<0||y>=n)continue;int tileX=((x%n)+n)%n;String key=zoom+"/"+tileX+"/"+y;Bitmap b=tiles.get(key);float px=(float)(x*256-ox),py=(float)(y*256-oy);if(b!=null)c.drawBitmap(b,px,py,paint);else{paint.setColor(0xffd8e2d9);paint.setStyle(Paint.Style.STROKE);paint.setStrokeWidth(1);c.drawRect(px,py,px+256,py+256,paint);paint.setStyle(Paint.Style.FILL);load(key);}
        }
        for(Point p:points){float x=(float)(mx(p.lon)*size-ox),y=(float)(my(p.lat)*size-oy);if(x<0||y<0||x>getWidth()||y>getHeight())continue;paint.setColor(0xdd309b72);c.drawCircle(x,y,a.dp(6),paint);paint.setColor(Color.WHITE);c.drawCircle(x,y,a.dp(2),paint);}
        if(!points.isEmpty()){Point p=points.get(0);paint.setColor(0xeaffffff);c.drawRoundRect(a.dp(12),a.dp(12),getWidth()-a.dp(12),a.dp(78),a.dp(16),a.dp(16),paint);paint.setColor(0xff263b30);paint.setTextSize(a.dp(17));paint.setTypeface(Typeface.DEFAULT_BOLD);c.drawText(p.label,a.dp(24),a.dp(38),paint);paint.setTypeface(Typeface.DEFAULT);paint.setTextSize(a.dp(11));c.drawText(String.format(Locale.ROOT,"%.5f, %.5f",p.lat,p.lon),a.dp(24),a.dp(60),paint);}
        paint.setColor(0xecffffff);c.drawRect(0,getHeight()-a.dp(19),getWidth(),getHeight(),paint);paint.setColor(0xff527168);paint.setTextSize(a.dp(10));c.drawText("© OpenStreetMap contributors",a.dp(7),getHeight()-a.dp(5),paint);
    }
    void load(String key){
        if(pending.contains(key)||System.currentTimeMillis()-failures.getOrDefault(key,0L)<60000)return;pending.add(key);
        network.execute(()->{try{File dir=new File(a.getCacheDir(),"map-tiles");dir.mkdirs();File file=new File(dir,key.replace('/','_')+".png");
            if(!file.exists()||System.currentTimeMillis()-file.lastModified()>7L*24*3600000){HttpURLConnection c=(HttpURLConnection)new URL("https://tile.openstreetmap.org/"+key+".png").openConnection();c.setRequestProperty("User-Agent","WeBirdAndroid/1.1 (icu.webird.soundscape)");c.setConnectTimeout(10000);c.setReadTimeout(10000);if(file.exists())c.setIfModifiedSince(file.lastModified());try{int status=c.getResponseCode();if(status==200){File tmp=new File(dir,file.getName()+".tmp");try(InputStream in=c.getInputStream();FileOutputStream out=new FileOutputStream(tmp)){byte[] b=new byte[8192];int n;while((n=in.read(b))>=0)out.write(b,0,n);}java.nio.file.Files.move(tmp.toPath(),file.toPath(),java.nio.file.StandardCopyOption.REPLACE_EXISTING);}else if(status==304)file.setLastModified(System.currentTimeMillis());else throw new IOException("Map HTTP "+status);}finally{c.disconnect();}}
            Bitmap bitmap=BitmapFactory.decodeFile(file.getAbsolutePath());if(bitmap!=null){tiles.put(key,bitmap);postInvalidate();}else failures.put(key,System.currentTimeMillis());
        }catch(Exception e){failures.put(key,System.currentTimeMillis());}finally{pending.remove(key);}});
    }
    public boolean onTouchEvent(android.view.MotionEvent e){scale.onTouchEvent(e);switch(e.getActionMasked()){
        case MotionEvent.ACTION_DOWN:lastX=e.getX();lastY=e.getY();getParent().requestDisallowInterceptTouchEvent(true);return true;
        case MotionEvent.ACTION_MOVE:if(!scale.isInProgress()){double size=256.0*(1<<zoom);centerX-=(e.getX()-lastX)/size;centerY=Math.max(0,Math.min(1,centerY-(e.getY()-lastY)/size));}lastX=e.getX();lastY=e.getY();invalidate();return true;
        case MotionEvent.ACTION_UP:case MotionEvent.ACTION_CANCEL:getParent().requestDisallowInterceptTouchEvent(false);performClick();return true;
    }return true;}
    @Override public boolean performClick(){super.performClick();return true;}
}

