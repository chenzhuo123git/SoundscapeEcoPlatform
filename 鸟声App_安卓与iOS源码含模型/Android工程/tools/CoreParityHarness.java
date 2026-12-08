package icu.webird.soundscape;
import java.io.*;
import java.nio.*;
import java.nio.file.*;
import java.util.*;
public final class CoreParityHarness {
    static int count;
    static void check(boolean ok,String name){if(!ok)throw new AssertionError(name);System.out.println("PASS "+name);count++;}
    public static void main(String[] args)throws Exception{
        Path output=Paths.get(args[1]);Files.createDirectories(output);
        check(AudioMath.windowStarts(12.2).equals(Arrays.asList(0.0,1.5,3.0,4.5,6.0,7.5)),"iOS tail window included");
        check(AudioMath.windowStarts(5).equals(Arrays.asList(0.0)),"exact 5s boundary");
        check(AudioMath.windowStarts(6.5).equals(Arrays.asList(0.0,1.5)),"exact hop boundary");
        check(AudioMath.windowStarts(.02).equals(Arrays.asList(0.0)),"short audio gets padded window");
        float[] re=new float[2048],im=new float[2048];for(int i=0;i<2048;i++)re[i]=(float)Math.sin(2*Math.PI*32*i/2048);
        AudioMath.fft(re,im);check(Math.abs(im[32]+1024)<.02&&Math.abs(re[32])<.02,"FFT sine amplitude and sign");
        check(AudioMath.reflect(-1,160000)==1&&AudioMath.reflect(160000,160000)==159998,"reflect padding boundaries");
        float[] tones=new float[160000];for(int i=0;i<tones.length;i++)tones[i]=(float)(.25*Math.sin(2*Math.PI*3000*i/32000)+.25*Math.sin(2*Math.PI*5000*i/32000));
        float[] selected=AudioMath.bandpass(tones,2400,3600),empty=AudioMath.bandpass(tones,8000,10000);
        check(tone(selected,3000)/tone(tones,3000)>.90&&tone(selected,5000)/tone(tones,5000)<.001,"frequency selection rejects out-of-band tone");
        check(rms(empty)<rms(tones)*.001,"empty frequency selection is effectively silent");
        byte[] bytes=Files.readAllBytes(Paths.get(args[0]));float[] mel=new float[bytes.length/4];ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer().get(mel);
        float[] signal=new float[160000];long random=123456789;
        for(int i=0;i<signal.length;i++){random=(1664525*random+1013904223)&0xffffffffL;signal[i]=(float)(.12*Math.sin(2*Math.PI*(500+2500.0*i/160000)*i/32000)+.01*(random/2147483648.0-1));}
        float[] features=AudioMath.features(signal,mel);check(features.length==626*256,"feature tensor shape 1x626x256");
        check(allFinite(features),"features finite across broadband signal");
        float[] silence=AudioMath.features(new float[120],mel);double expected=(-100+13.369)/13.162;double max=0;for(float v:silence)max=Math.max(max,Math.abs(v-expected));check(max<.00001,"short silence padded and normalized");
        write(output.resolve("signal.f32"),signal);write(output.resolve("features.f32"),features);
        System.out.println("PASS "+count+" checks; maxHeapMB="+Runtime.getRuntime().maxMemory()/1048576);
    }
    static boolean allFinite(float[] data){for(float v:data)if(!Float.isFinite(v))return false;return true;}
    static double tone(float[] x,int hz){double r=0,i=0;for(int k=3200;k<x.length;k++){r+=x[k]*Math.cos(2*Math.PI*hz*k/32000);i+=x[k]*Math.sin(2*Math.PI*hz*k/32000);}return Math.hypot(r,i);}
    static double rms(float[] x){double sum=0;for(float v:x)sum+=v*v;return Math.sqrt(sum/Math.max(1,x.length));}
    static void write(Path path,float[] values)throws Exception{ByteBuffer b=ByteBuffer.allocate(values.length*4).order(ByteOrder.LITTLE_ENDIAN);b.asFloatBuffer().put(values);Files.write(path,b.array());}
}

