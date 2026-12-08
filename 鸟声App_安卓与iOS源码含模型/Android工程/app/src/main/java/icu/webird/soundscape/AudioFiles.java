package icu.webird.soundscape;

import android.content.Context;
import android.media.*;
import android.net.Uri;
import java.io.*;
import java.nio.*;

/** All working audio is mono PCM16/32 kHz; decoders and exports stream, never load a full recording. */
final class AudioFiles {
    static final int RATE = 32000;
    static double duration(File f) { return Math.max(0, (f.length()-44)/64000.0); }
    static float[] read(File f, double start, double seconds) throws Exception {
        long first=Math.max(0, Math.round(start*RATE));
        int count=(int)Math.min(Math.max(0, Math.round(seconds*RATE)), Math.max(0,(f.length()-44)/2-first));
        float[] result=new float[count];
        try(RandomAccessFile in=new RandomAccessFile(f,"r")) {
            in.seek(44+first*2); byte[] b=new byte[count*2]; in.readFully(b);
            for(int i=0;i<count;i++) result[i]=(short)((b[i*2]&255)|(b[i*2+1]<<8))/32768f;
        }
        return result;
    }
    static void writePcm(OutputStream out,float[] data)throws Exception {
        byte[] b=new byte[data.length*2];
        for(int i=0;i<data.length;i++){int n=Math.max(-32768,Math.min(32767,Math.round(data[i]*32768)));b[2*i]=(byte)n;b[2*i+1]=(byte)(n>>8);}
        out.write(b);
    }
    static File slice(File src,File dst,double start,double end,double low,double high)throws Exception {
        double limit=Math.min(duration(src),end); long count=0;
        try(FileOutputStream out=new FileOutputStream(dst)) {
            out.write(new byte[44]);
            double first=Math.max(0,start);
            if(low>1||high<15999){
                float[] data=AudioMath.bandpass(read(src,first,limit-first),low,high);
                writePcm(out,data);count=data.length;
            }else for(double t=first;t<limit;t+=1){
                float[] data=read(src,t,Math.min(1,limit-t));writePcm(out,data);count+=data.length;
            }
        }
        if(count==0)throw new IOException("选区内没有音频");
        WavRecorder.writeHeader(dst,count);return dst;
    }
    static File decode(Context context,Uri uri,File dst)throws Exception {
        MediaExtractor extractor=new MediaExtractor();MediaCodec codec=null;
        try {
            extractor.setDataSource(context,uri,null);int track=-1;
            for(int i=0;i<extractor.getTrackCount();i++)if(extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME).startsWith("audio/")){track=i;break;}
            if(track<0)throw new IOException("文件中没有可解码的音频");
            extractor.selectTrack(track);MediaFormat fmt=extractor.getTrackFormat(track);
            codec=MediaCodec.createDecoderByType(fmt.getString(MediaFormat.KEY_MIME));codec.configure(fmt,null,null,0);codec.start();
            int rate=fmt.getInteger(MediaFormat.KEY_SAMPLE_RATE),channels=fmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT),encoding=AudioFormat.ENCODING_PCM_16BIT;
            boolean inputDone=false,done=false;MediaCodec.BufferInfo info=new MediaCodec.BufferInfo();
            try(FileOutputStream out=new FileOutputStream(dst)) {
                out.write(new byte[44]);Resampler resample=new Resampler(out,rate);
                while(!done){
                    if(Thread.currentThread().isInterrupted())throw new InterruptedException();
                    if(!inputDone){int i=codec.dequeueInputBuffer(10000);if(i>=0){ByteBuffer b=codec.getInputBuffer(i);int n=extractor.readSampleData(b,0);if(n<0){codec.queueInputBuffer(i,0,0,0,MediaCodec.BUFFER_FLAG_END_OF_STREAM);inputDone=true;}else{codec.queueInputBuffer(i,0,n,extractor.getSampleTime(),0);extractor.advance();}}}
                    int i=codec.dequeueOutputBuffer(info,10000);
                    if(i==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED){MediaFormat f=codec.getOutputFormat();rate=f.getInteger(MediaFormat.KEY_SAMPLE_RATE);channels=f.getInteger(MediaFormat.KEY_CHANNEL_COUNT);encoding=f.containsKey(MediaFormat.KEY_PCM_ENCODING)?f.getInteger(MediaFormat.KEY_PCM_ENCODING):AudioFormat.ENCODING_PCM_16BIT;resample.rate=rate;}
                    else if(i>=0){ByteBuffer b=codec.getOutputBuffer(i).order(ByteOrder.LITTLE_ENDIAN);b.position(info.offset);b.limit(info.offset+info.size);int size=encoding==AudioFormat.ENCODING_PCM_FLOAT?4:2;
                        while(b.remaining()>=size*channels){float mono=0;for(int ch=0;ch<channels;ch++)mono+=encoding==AudioFormat.ENCODING_PCM_FLOAT?b.getFloat():b.getShort()/32768f;resample.add(mono/channels);}
                        done=(info.flags&MediaCodec.BUFFER_FLAG_END_OF_STREAM)!=0;codec.releaseOutputBuffer(i,false);
                    }
                }
                resample.finish();out.getFD().sync();
                if(resample.written==0)throw new IOException("音频为空");
                WavRecorder.writeHeader(dst,resample.written);
            }
            return dst;
        } finally {if(codec!=null){try{codec.stop();}finally{codec.release();}}extractor.release();}
    }
    private static final class Resampler {
        final OutputStream out;double rate,next;long input,written;float previous;final ByteArrayOutputStream buffer=new ByteArrayOutputStream(32768);
        Resampler(OutputStream o,int r){out=o;rate=r;}
        void emit(float x)throws Exception{int s=Math.max(-32768,Math.min(32767,Math.round(x*32768)));buffer.write(s&255);buffer.write((s>>8)&255);written++;if(buffer.size()>=32768){buffer.writeTo(out);buffer.reset();}}
        void add(float x)throws Exception{if(input==0){previous=x;}while(next<=input){double a=Math.max(0,Math.min(1,next-(input-1)));emit((float)(previous*(1-a)+x*a));next+=rate/RATE;}previous=x;input++;}
        void finish()throws Exception{while(next<input){emit(previous);next+=rate/RATE;}buffer.writeTo(out);}
    }
    static File m4a(File wav,File dst)throws Exception {
        MediaFormat fmt=MediaFormat.createAudioFormat("audio/mp4a-latm",RATE,1);fmt.setInteger(MediaFormat.KEY_AAC_PROFILE,MediaCodecInfo.CodecProfileLevel.AACObjectLC);fmt.setInteger(MediaFormat.KEY_BIT_RATE,128000);fmt.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE,8192);
        MediaCodec codec=MediaCodec.createEncoderByType("audio/mp4a-latm");MediaMuxer mux=null;boolean started=false;
        try(RandomAccessFile in=new RandomAccessFile(wav,"r")){
            codec.configure(fmt,null,null,MediaCodec.CONFIGURE_FLAG_ENCODE);codec.start();mux=new MediaMuxer(dst.getAbsolutePath(),MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4);
            in.seek(44);boolean inputDone=false,done=false;int track=-1;long samples=0;MediaCodec.BufferInfo info=new MediaCodec.BufferInfo();
            while(!done){
                if(!inputDone){int i=codec.dequeueInputBuffer(10000);if(i>=0){ByteBuffer b=codec.getInputBuffer(i);byte[] bytes=new byte[Math.min(b.capacity(),8192)];int n=in.read(bytes);long pts=samples*1000000/RATE;if(n<0){codec.queueInputBuffer(i,0,0,pts,MediaCodec.BUFFER_FLAG_END_OF_STREAM);inputDone=true;}else{b.put(bytes,0,n);codec.queueInputBuffer(i,0,n,pts,0);samples+=n/2;}}}
                int i=codec.dequeueOutputBuffer(info,10000);
                if(i==MediaCodec.INFO_OUTPUT_FORMAT_CHANGED){track=mux.addTrack(codec.getOutputFormat());mux.start();started=true;}
                else if(i>=0){if((info.flags&MediaCodec.BUFFER_FLAG_CODEC_CONFIG)==0&&info.size>0&&started){ByteBuffer b=codec.getOutputBuffer(i);b.position(info.offset);b.limit(info.offset+info.size);mux.writeSampleData(track,b,info);}done=(info.flags&MediaCodec.BUFFER_FLAG_END_OF_STREAM)!=0;codec.releaseOutputBuffer(i,false);}
            }
            return dst;
        }finally{try{codec.stop();}finally{codec.release();}if(mux!=null){if(started)mux.stop();mux.release();}}
    }
}
