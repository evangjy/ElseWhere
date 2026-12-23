package com.abandon.score;

import android.content.Context;
import android.media.AudioDeviceInfo;
import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.util.function.DoubleConsumer;

final class Recorder {
    private static final int RATE = 48000;
    private final AudioManager audio;
    private final LibraryStore library;
    private final DoubleConsumer onLevel;
    private AudioRecord input;
    private Thread reader;
    private volatile boolean running;
    private volatile boolean failed;
    private boolean recording;
    private ByteArrayOutputStream samples;
    private byte[] lastTake;

    Recorder(Context context, LibraryStore library, DoubleConsumer onLevel) {
        audio = context.getSystemService(AudioManager.class);
        this.library = library;
        this.onLevel = onLevel;
    }

    Object run(JSONObject args) throws Exception {
        String device = args.optString("deviceId");
        switch (args.getString("cmd")) {
            case "devices": {
                JSONArray devices = new JSONArray().put(new JSONObject().put("id", "").put("name", "系统默认输入"));
                for (AudioDeviceInfo source : audio.getDevices(AudioManager.GET_DEVICES_INPUTS)) {
                    String name = source.getProductName().toString().replace("&", "&amp;")
                            .replace("<", "&lt;").replace(">", "&gt;");
                    devices.put(new JSONObject().put("id", source.getId()).put("name", name));
                }
                return devices;
            }
            case "meter":
                if (!recording) {
                    close();
                    if (args.optBoolean("on")) start(device, false);
                }
                return true;
            case "start":
                close();
                lastTake = null;
                start(device, true);
                return true;
            case "stop": {
                boolean wasRecording = recording;
                close();
                if (!wasRecording || failed || samples == null || samples.size() == 0) {
                    samples = null;
                    throw new IOException("没有录到声音");
                }
                lastTake = wav(samples.toByteArray());
                samples = null;
                return new JSONObject().put("dur", (lastTake.length - 44) / (2.0 * RATE));
            }
            case "read":
                return LibraryStore.encode(take());
            case "save":
                library.saveRecording(args.getString("path"), take());
                return true;
            case "discard":
                lastTake = null;
                return true;
            default:
                throw new IOException("未知的录音操作");
        }
    }

    private byte[] take() throws IOException {
        if (lastTake == null) throw new IOException("没有录音文件");
        return lastTake;
    }

    private void start(String device, boolean capture) throws IOException {
        int minimum = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT);
        if (minimum <= 0) throw new IOException("设备不支持 48 kHz 录音");
        AudioRecord source = new AudioRecord(MediaRecorder.AudioSource.MIC, RATE, AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT, Math.max(minimum, 8192));
        try {
            if (source.getState() != AudioRecord.STATE_INITIALIZED) throw new IOException("无法初始化录音设备");
            if (!device.isEmpty()) {
                boolean selected = false;
                for (AudioDeviceInfo candidate : audio.getDevices(AudioManager.GET_DEVICES_INPUTS)) {
                    if (Integer.toString(candidate.getId()).equals(device)) selected = source.setPreferredDevice(candidate);
                }
                if (!selected) throw new IOException("录音输入设备已不可用");
            }
            source.startRecording();
            if (source.getRecordingState() != AudioRecord.RECORDSTATE_RECORDING) {
                throw new IOException("无法启动录音");
            }
        } catch (IOException | RuntimeException error) {
            source.release();
            throw error;
        }
        samples = capture ? new ByteArrayOutputStream() : null;
        input = source;
        running = true;
        failed = false;
        recording = capture;
        final ByteArrayOutputStream destination = samples;
        reader = new Thread(() -> read(source, destination), "ABandOn audio");
        reader.start();
    }

    private void read(AudioRecord source, ByteArrayOutputStream destination) {
        byte[] buffer = new byte[4096];
        while (running) {
            int count = source.read(buffer, 0, buffer.length);
            if (count < 0) {
                failed = running;
                return;
            }
            if (destination != null) destination.write(buffer, 0, count);
            int peak = 0;
            for (int i = 0; i + 1 < count; i += 2) {
                short sample = (short) ((buffer[i] & 255) | (buffer[i + 1] << 8));
                peak = Math.max(peak, Math.abs((int) sample));
            }
            if (count > 0 && running) onLevel.accept(peak / 32768.0);
        }
    }

    void close() throws InterruptedException {
        if (input == null) return;
        running = false;
        try {
            input.stop();
        } catch (IllegalStateException ignored) {
            // The input may already have been disconnected.
        }
        reader.join();
        input.release();
        input = null;
        reader = null;
        recording = false;
        onLevel.accept(0);
    }

    private static byte[] wav(byte[] pcm) {
        ByteBuffer result = ByteBuffer.allocate(44 + pcm.length).order(ByteOrder.LITTLE_ENDIAN);
        result.put(new byte[]{'R','I','F','F'}).putInt(36 + pcm.length);
        result.put(new byte[]{'W','A','V','E','f','m','t',' '}).putInt(16);
        result.putShort((short) 1).putShort((short) 1).putInt(RATE).putInt(RATE * 2);
        result.putShort((short) 2).putShort((short) 16);
        result.put(new byte[]{'d','a','t','a'}).putInt(pcm.length).put(pcm);
        return result.array();
    }
}
