package icu.webird.soundscape;
import android.content.Context;
import android.graphics.*;
import android.view.*;
import java.util.*;

final class AudioSelection {
    final String id=UUID.randomUUID().toString();
    final double start,end,low,high;
    List<Prediction> predictions=new ArrayList<>(); boolean analyzing; String error;
    AudioSelection(double a,double b,double l,double h){start=a;end=b;low=l;high=h;}
    boolean timeOnly(){return low<1&&high>15999;}
    String label(){return String.format(Locale.CHINA,"%.1f–%.1f 秒 · %.1f–%.1f kHz",start,end,low/1000,high/1000);}
}
final class SpectralFrame {
    final double time;final float[] levels;
    SpectralFrame(double t,float[] a){time=t;levels=a;}
    static SpectralFrame from(float[] audio,double time){
        int n=2048;float[] re=new float[n],im=new float[n];int count=Math.min(n,audio.length);System.arraycopy(audio,audio.length-count,re,0,count);
        float mean=0;for(float v:re)mean+=v;mean/=n;for(int i=0;i<n;i++)re[i]=(re[i]-mean)*(float)(.5-.5*Math.cos(2*Math.PI*i/n));
        LocalInferenceEngine.fft(re,im);float[] levels=new float[128];
        for(int b=0;b<128;b++){float peak=0;for(int k=b*8;k<(b+1)*8;k++)peak=Math.max(peak,(float)Math.hypot(re[k],im[k])*2/n);float db=(float)(20*Math.log10(Math.max(peak,1e-6)));levels[b]=(float)Math.pow(Math.max(0,Math.min(1,(db+92)/68)),.78);}
        return new SpectralFrame(time,levels);
    }
}
final class SpectrogramView extends View {
    interface Listener{void created(AudioSelection selection);void activated(int index);}
    final Paint paint=new Paint(Paint.ANTI_ALIAS_FLAG);
    List<SpectralFrame> frames=Collections.emptyList(); List<AudioSelection> selections=Collections.emptyList();
    double duration=5,viewStart,viewDuration=5,playhead;boolean canSelect,timeMode=true,showPlayhead,showLabels=true;
    int active=-1,background=0xff000006,accent=0xff32d6ff;Listener listener;
    float downX,downY;AudioSelection draft;
    SpectrogramView(Context context){super(context);setContentDescription("录音声谱图");}
    void bind(List<SpectralFrame> f,List<AudioSelection> s,double d,boolean live,boolean select){frames=f;selections=s;duration=Math.max(5,d);viewDuration=Math.min(live?5:15,duration);viewStart=live?Math.max(0,d-viewDuration):Math.min(viewStart,Math.max(0,duration-viewDuration));canSelect=select;showPlayhead=!live&&d>0;setContentDescription(select?"拖动框选声谱区域":"录音声谱图");invalidate();}
    void setPalette(int b,int a){background=b;accent=a;invalidate();}
    void reveal(double t){if(t<viewStart||t>viewStart+viewDuration*.88)viewStart=Math.max(0,Math.min(duration-viewDuration,t-viewDuration*.18));invalidate();}
    @Override protected void onDraw(Canvas c){super.onDraw(c);drawPlot(c,getWidth(),getHeight(),viewStart,viewDuration,0,16000,false);}
    void drawPlot(Canvas c,float w,float h,double start,double span,double low,double high,boolean export){
        c.drawColor(0xff000006);paint.setStyle(Paint.Style.FILL);
        synchronized(frames){for(SpectralFrame f:frames){if(f.time<start||f.time>start+span)continue;float x=(float)((f.time-start)/span*w),cw=Math.max(1.2f,w/118+.4f);
            for(int i=0;i<f.levels.length;i++){float v=f.levels[i];if(v<=.018)continue;double hz=i*125;if(hz<low||hz>high)continue;paint.setColor(heatColor(v));float y=(float)(h-(hz+125-low)/(high-low)*h);c.drawRect(x,y,x+cw,y+(float)(125/(high-low)*h)+.45f,paint);}
        }}
        paint.setStrokeWidth(dp(.7f));paint.setColor(0x263e8da8);for(int i=0;i<=4;i++)c.drawLine(0,h*i/4,w,h*i/4,paint);for(int i=0;i<=5;i++)c.drawLine(w*i/5,0,w*i/5,h,paint);
        if(!export){for(int i=0;i<selections.size();i++)box(c,selections.get(i),i,i==active,w,h,start,span);if(draft!=null)box(c,draft,-1,true,w,h,start,span);
            if(showPlayhead&&playhead>=start&&playhead<=start+span){paint.setColor(0xffffe36e);paint.setStrokeWidth(dp(1.5f));float x=(float)((playhead-start)/span*w);c.drawLine(x,0,x,h,paint);}}
        paint.setStyle(Paint.Style.FILL);paint.setColor(0xb8a9dff5);paint.setTextSize(dp(9));paint.setTypeface(Typeface.create("sans-serif-medium",0));
        if(showLabels)for(int i=0;i<=4;i++){double hz=high-(high-low)*i/4;String label=hz<1?"0":String.format(Locale.ROOT,"%.0fk",hz/1000);c.drawText(label,dp(5),Math.max(dp(11),Math.min(h-dp(4),h*i/4)),paint);}
    }
    void drawExportBox(Canvas c,AudioSelection s,float w,float h){box(c,s,-1,true,w,h,s.start,s.end-s.start);}
    private RectF rect(AudioSelection s,float w,float h,double start,double span){return new RectF((float)((Math.max(start,s.start)-start)/span*w),(float)((1-s.high/16000)*h),(float)((Math.min(start+span,s.end)-start)/span*w),(float)((1-s.low/16000)*h));}
    private void box(Canvas c,AudioSelection s,int index,boolean selected,float w,float h,double start,double span){if(s.end<=start||s.start>=start+span)return;RectF r=rect(s,w,h,start,span);int color=s.timeOnly()?0xffff9500:0xff32ade6;
        paint.setStyle(Paint.Style.FILL);paint.setColor(alpha(color,index<0?.22:.1));c.drawRect(r,paint);paint.setStyle(Paint.Style.STROKE);paint.setStrokeWidth(dp(selected?2:1.4f));paint.setColor(alpha(color,selected?.96:.7));c.drawRect(r,paint);paint.setStyle(Paint.Style.FILL);
        for(float x:new float[]{r.left,r.right})for(float y:new float[]{r.top,r.bottom})c.drawCircle(x,y,dp(3.5f),paint);
        if(index>=0){c.drawCircle(r.left+dp(11),r.top+dp(11),dp(9),paint);paint.setColor(Color.WHITE);paint.setTextSize(dp(10));paint.setTextAlign(Paint.Align.CENTER);c.drawText(""+(index+1),r.left+dp(11),r.top+dp(14),paint);paint.setTextAlign(Paint.Align.LEFT);}
    }
    private AudioSelection make(float x,float y){
        double a=Math.min(duration,viewStart+clamp(Math.min(downX,x)/getWidth())*viewDuration);
        double b=Math.min(duration,Math.min(viewStart+clamp(Math.max(downX,x)/getWidth())*viewDuration,a+5));
        if(b-a<.5){b=Math.min(duration,a+.5);a=Math.max(0,b-.5);}
        double low=timeMode?0:(1-clamp(Math.max(downY,y)/getHeight()))*16000;
        double high=timeMode?16000:(1-clamp(Math.min(downY,y)/getHeight()))*16000;
        if(!timeMode&&high-low<400){high=Math.min(16000,low+400);low=Math.max(0,high-400);}
        return new AudioSelection(a,b,low,high);
    }
    static int heatColor(float input){
        float v=Math.max(0,Math.min(1,input));
        float[] stops={0,.10f,.25f,.42f,.60f,.76f,.90f,1};
        int[] colors={0xff000006,0xff001336,0xff063b79,0xff461579,0xff92208f,0xffd82d70,0xffff713d,0xffffd86a};
        int i=0;while(i<stops.length-2&&v>stops[i+1])i++;
        float amount=(v-stops[i])/(stops[i+1]-stops[i]);
        return blend(colors[i],colors[i+1],amount);
    }
    private static int blend(int a,int b,float amount){
        int red=Math.round(((a>>16)&255)*(1-amount)+((b>>16)&255)*amount);
        int green=Math.round(((a>>8)&255)*(1-amount)+((b>>8)&255)*amount);
        int blue=Math.round((a&255)*(1-amount)+(b&255)*amount);
        return 0xff000000|(red<<16)|(green<<8)|blue;
    }
    @Override public boolean onTouchEvent(MotionEvent e){if(!canSelect||getWidth()==0||getHeight()==0)return false;switch(e.getActionMasked()){
        case MotionEvent.ACTION_DOWN:downX=e.getX();downY=e.getY();getParent().requestDisallowInterceptTouchEvent(true);return true;
        case MotionEvent.ACTION_MOVE:draft=make(e.getX(),e.getY());invalidate();return true;
        case MotionEvent.ACTION_UP:AudioSelection s=make(e.getX(),e.getY());draft=null;getParent().requestDisallowInterceptTouchEvent(false);
            if(Math.abs(e.getX()-downX)>=dp(12)&&s.end-s.start>=.02&&s.high-s.low>=20){if(listener!=null)listener.created(s);}else{for(int i=selections.size()-1;i>=0;i--){RectF r=rect(selections.get(i),getWidth(),getHeight(),viewStart,viewDuration);r.inset(-dp(6),-dp(6));if(r.contains(e.getX(),e.getY())){if(listener!=null)listener.activated(i);break;}}performClick();}invalidate();return true;
        case MotionEvent.ACTION_CANCEL:draft=null;getParent().requestDisallowInterceptTouchEvent(false);invalidate();return true;
    }return true;}
    @Override public boolean performClick(){super.performClick();return true;}
    static int alpha(int c,double a){return(c&0xffffff)|((int)(255*a)<<24);}static double clamp(double x){return Math.max(0,Math.min(1,x));}float dp(float n){return n*getResources().getDisplayMetrics().density;}
}

