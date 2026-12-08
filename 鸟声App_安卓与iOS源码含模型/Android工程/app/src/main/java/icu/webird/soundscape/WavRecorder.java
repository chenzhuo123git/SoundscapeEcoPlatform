package icu.webird.soundscape;

import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import java.io.File;
import java.io.FileOutputStream;
import java.io.RandomAccessFile;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.atomic.AtomicBoolean;

final class WavRecorder {
    interface Listener { void onLevel(float[] recent, double seconds); void onStopped(File file, double seconds, Exception error); }
    static final int RATE = 32000;
    private AudioRecord record;
    private Thread thread;
    private final AtomicBoolean running = new AtomicBoolean();
    private File file;
    private long samples;

    boolean isRunning() { return running.get(); }
    void start(File output, Listener listener) throws Exception {
        if (running.get()) return;
        int min = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT);
        record = new AudioRecord(MediaRecorder.AudioSource.UNPROCESSED, RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, Math.max(min, 8192));
        if (record.getState() != AudioRecord.STATE_INITIALIZED) { record.release();record=null;throw new IllegalStateException("没有可用的麦克风输入"); }
        file = output; samples = 0;
        try { record.startRecording(); if(record.getRecordingState()!=AudioRecord.RECORDSTATE_RECORDING)throw new IllegalStateException("麦克风未能开始录音");running.set(true); }
        catch(RuntimeException e){running.set(false);record.release();record=null;throw e;}
        thread = new Thread(() -> capture(listener), "bird-audio-capture"); thread.start();
    }
    void stop() {
        running.set(false);
        try { if (record != null) record.stop(); } catch (Exception ignored) {}
    }
    private void capture(Listener listener) {
        Exception failure = null; short[] buf = new short[2048];
        try (FileOutputStream out = new FileOutputStream(file)) {
            out.write(new byte[44]);
            while (running.get()) {
                int n = record.read(buf, 0, buf.length);
                if (n < 0) { if (running.get()) throw new java.io.IOException("麦克风读取中断："+n); break; } if (n == 0) continue;
                byte[] bytes = new byte[n * 2]; float[] recent = new float[n];
                for (int i=0;i<n;i++) { short s=buf[i]; bytes[i*2]=(byte)(s&255); bytes[i*2+1]=(byte)((s>>>8)&255); recent[i]=s/32768f; }
                out.write(bytes); samples += n; listener.onLevel(recent, samples/(double)RATE);
            }
        } catch (Exception e) { failure=e; }
        try { if (record != null) { record.release(); record=null; } writeHeader(file, samples); } catch(Exception e) { if(failure==null) failure=e; }
        running.set(false); listener.onStopped(file, samples/(double)RATE, failure);
    }
    static void writeHeader(File file, long samples) throws Exception {
        try(RandomAccessFile r=new RandomAccessFile(file,"rw")) {
            long data=samples*2; r.seek(0); r.writeBytes("RIFF"); le32(r,36+data); r.writeBytes("WAVEfmt "); le32(r,16); le16(r,1); le16(r,1);
            le32(r,RATE); le32(r,RATE*2); le16(r,2); le16(r,16); r.writeBytes("data"); le32(r,data);
        }
    }
    private static void le16(RandomAccessFile r,long v)throws Exception{r.write((int)v&255);r.write((int)(v>>8)&255);}
    private static void le32(RandomAccessFile r,long v)throws Exception{r.write((int)v&255);r.write((int)(v>>8)&255);r.write((int)(v>>16)&255);r.write((int)(v>>24)&255);}
}
