from pathlib import Path
root=Path(r'C:\Users\youandyourself\Documents\APP\BirdSoundAndroid')
src=root/'app/src/main/java/icu/webird/soundscape'
p=src/'LocalInferenceEngine.java'
s=p.read_text(encoding='utf-8-sig')
begin=s.index('    float[] features(')
end=s.index('    private static float[] readWav',begin)
math=s[begin:end]
math=math.replace('float[] features(float[] input)', 'static float[] features(float[] input,float[] mel)')
math=math.replace('private static int reflect', 'static int reflect')
math=math.replace('float[] out=new float[FRAMES*MEL], re=new float[FFT], im=new float[FFT], power=new float[1025];','''float[] out=new float[FRAMES*MEL], re=new float[FFT], im=new float[FFT], power=new float[1025],hann=new float[FFT];
        for(int i=0;i<FFT;i++){float angle=2*(float)Math.PI*i/FFT;hann[i]=.5f-.5f*(float)Math.cos(angle);}
        int[] first=new int[MEL],last=new int[MEL];
        for(int m=0;m<MEL;m++){first[m]=1025;for(int f=0;f<1025;f++)if(mel[f*MEL+m]!=0){first[m]=Math.min(first[m],f);last[m]=f+1;}}''')
math=math.replace('samples[src]*(float)(0.5-0.5*Math.cos(2*Math.PI*i/FFT))','samples[src]*hann[i]')
math=math.replace('int wi=m;for(int f=0;f<1025;f++,wi+=MEL)', 'int wi=first[m]*MEL+m;for(int f=first[m];f<last[m];f++,wi+=MEL)')
prefix='''package icu.webird.soundscape;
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
'''
(src/'AudioMath.java').write_text(prefix+math+'}\n',encoding='utf-8')
s=s[:begin]+'''    float[] features(float[] input){return AudioMath.features(input,mel);}
    static void fft(float[] re,float[] im){AudioMath.fft(re,im);}
'''+s[end:]
p.write_text(s,encoding='utf-8')
p=src/'ListeningSession.java';s=p.read_text(encoding='utf-8-sig')
start=s.index('    static List<Double> windowStarts(');end=s.index('    private void dispose()',start)
s=s[:start]+'    static List<Double> windowStarts(double seconds){return AudioMath.windowStarts(seconds);}\n'+s[end:]
# A live species' displayed peak is over all supporting windows, as in Swift.
s=s.replace('for(EvidenceWindow w:windows){if(w.end<cutoff)continue;', 'for(EvidenceWindow w:windows){')
s=s.replace('List<Prediction> list=new ArrayList<>(result.values());list.sort','List<Prediction> list=new ArrayList<>(result.values());if(live)list.removeIf(p->latest(p.code,threshold)<cutoff);list.sort')
p.write_text(s,encoding='utf-8')
p=src/'MainActivity.java';s=p.read_text(encoding='utf-8-sig')
start=s.index('    void oldExportPng(');end=s.index('    void exportPng(',start);s=s[:start]+s[end:]
p.write_text(s,encoding='utf-8')
(root/'gradle.properties').write_text('org.gradle.jvmargs=-Xmx768m -XX:ActiveProcessorCount=2 -Dfile.encoding=UTF-8\norg.gradle.workers.max=1\norg.gradle.parallel=false\nandroid.useAndroidX=true\nandroid.nonTransitiveRClass=true\n')
print('Math isolated; sparse Mel spans preserve summation order; build limited to 768 MB / 1 worker')

