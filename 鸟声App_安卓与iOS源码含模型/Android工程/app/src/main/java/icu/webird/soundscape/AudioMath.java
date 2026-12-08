package icu.webird.soundscape;
import java.util.*;
/** Numerics shared by Android and the bounded desktop verification harness. */
final class AudioMath {
    static final int RATE=32000,WINDOW=160000,FFT=2048,HOP=256,MEL=256,FRAMES=626;
    static List<Double> windowStarts(double seconds){
        List<Double> starts=new ArrayList<>();double t=0;
        while(t+5<=seconds+.000001){starts.add(t);t+=1.5;}
        if(starts.isEmpty())starts.add(0.0);else if(starts.get(starts.size()-1)+5<seconds-.000001)starts.add(starts.get(starts.size()-1)+1.5);
        return starts;
    }
    static float[] features(float[] input,float[] mel) {
        float[] samples=new float[WINDOW];System.arraycopy(input,0,samples,0,Math.min(input.length,WINDOW));
        float[] out=new float[FRAMES*MEL], re=new float[FFT], im=new float[FFT], power=new float[1025],hann=new float[FFT];
        for(int i=0;i<FFT;i++){float angle=2*(float)Math.PI*i/FFT;hann[i]=.5f-.5f*(float)Math.cos(angle);}
        int[] first=new int[MEL],last=new int[MEL];
        for(int m=0;m<MEL;m++){first[m]=1025;for(int f=0;f<1025;f++)if(mel[f*MEL+m]!=0){first[m]=Math.min(first[m],f);last[m]=f+1;}}
        for(int frame=0;frame<FRAMES;frame++){
            int start=frame*HOP;
            for(int i=0;i<FFT;i++){int src=reflect(start+i-FFT/2,WINDOW);re[i]=samples[src]*hann[i];im[i]=0;}
            fft(re,im);for(int f=0;f<1025;f++)power[f]=re[f]*re[f]+im[f]*im[f];
            int row=frame*MEL;
            for(int m=0;m<MEL;m++){float energy=0;int wi=first[m]*MEL+m;for(int f=first[m];f<last[m];f++,wi+=MEL)energy+=power[f]*mel[wi];out[row+m]=((float)(10*Math.log10(Math.max(energy,1e-10)))+13.369f)/13.162f;}
        }
        return out;
    }
    static void fft(float[] re,float[] im){int n=re.length;for(int i=1,j=0;i<n;i++){int bit=n>>1;for(; (j&bit)!=0;bit>>=1)j^=bit;j^=bit;if(i<j){float t=re[i];re[i]=re[j];re[j]=t;t=im[i];im[i]=im[j];im[j]=t;}}for(int len=2;len<=n;len<<=1){double a=-2*Math.PI/len;float wr0=(float)Math.cos(a),wi0=(float)Math.sin(a);for(int i=0;i<n;i+=len){float wr=1,wi=0;for(int j=0;j<len/2;j++){int u=i+j,v=u+len/2;float vr=re[v]*wr-im[v]*wi,vi=re[v]*wi+im[v]*wr;re[v]=re[u]-vr;im[v]=im[u]-vi;re[u]+=vr;im[u]+=vi;float nw=wr*wr0-wi*wi0;wi=wr*wi0+wi*wr0;wr=nw;}}}}

    /** Isolates the frequency range represented by a spectrogram rectangle. */
    static float[] bandpass(float[] input,double requestedLow,double requestedHigh){
        double low=Math.max(0,Math.min(16000,Math.min(requestedLow,requestedHigh)));
        double high=Math.max(low,Math.min(16000,Math.max(requestedLow,requestedHigh)));
        if(low<1&&high>15999)return Arrays.copyOf(input,input.length);
        final int n=2048,hop=512;
        float[] output=new float[input.length],normalization=new float[input.length];
        float[] window=new float[n],re=new float[n],im=new float[n];
        for(int i=0;i<n;i++)window[i]=(float)(.5-.5*Math.cos(2*Math.PI*i/(n-1)));
        double transition=Math.max(62.5,Math.min(250,(high-low)*.12));
        for(int start=-n+hop;start<input.length;start+=hop){
            Arrays.fill(re,0);Arrays.fill(im,0);
            for(int i=0;i<n;i++){int source=start+i;if(source>=0&&source<input.length)re[i]=input[source]*window[i];}
            fft(re,im);
            for(int i=0;i<n;i++){
                double frequency=(i<=n/2?i:n-i)*(double)RATE/n;
                double gain=bandGain(frequency,low,high,transition);
                re[i]*=gain;im[i]*=gain;
            }
            for(int i=0;i<n;i++)im[i]=-im[i];
            fft(re,im);
            for(int i=0;i<n;i++){
                int target=start+i;if(target<0||target>=input.length)continue;
                float w=window[i];output[target]+=re[i]/n*w;normalization[target]+=w*w;
            }
        }
        for(int i=0;i<output.length;i++){
            if(normalization[i]>.000001f)output[i]/=normalization[i];
            output[i]=Math.max(-1,Math.min(1,output[i]));
        }
        return output;
    }

    private static double bandGain(double frequency,double low,double high,double transition){
        double gain=1;
        if(low>20){
            if(frequency<=low-transition)return 0;
            if(frequency<low+transition)gain*=.5-.5*Math.cos(Math.PI*(frequency-low+transition)/(2*transition));
        }
        if(high<15920){
            if(frequency>=high+transition)return 0;
            if(frequency>high-transition)gain*=.5+.5*Math.cos(Math.PI*(frequency-high+transition)/(2*transition));
        }
        return gain;
    }
    static int reflect(int i,int count){while(i<0||i>=count)i=i<0?-i:2*count-2-i;return i;}
}
