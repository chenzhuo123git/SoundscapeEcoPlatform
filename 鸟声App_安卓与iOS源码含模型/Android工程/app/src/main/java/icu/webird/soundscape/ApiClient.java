package icu.webird.soundscape;

import org.json.JSONArray;
import org.json.JSONObject;
import java.io.BufferedInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;

final class ApiClient {
    static final String BASE = "https://webird.icu";

    static JSONObject getJson(String path) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(BASE + path).openConnection();
        c.setConnectTimeout(15000); c.setReadTimeout(45000); c.setRequestProperty("Accept", "application/json");
        try { return new JSONObject(read(c)); } finally { c.disconnect(); }
    }

    static List<Prediction> predict(File wav, String province) throws Exception {
        String boundary = "SoundscapeBoundary-" + UUID.randomUUID();
        HttpURLConnection c = (HttpURLConnection) new URL(BASE + "/predict").openConnection();
        c.setConnectTimeout(20000); c.setReadTimeout(90000); c.setDoOutput(true); c.setRequestMethod("POST");
        c.setRequestProperty("Content-Type", "multipart/form-data; boundary=" + boundary);
        try (OutputStream out = c.getOutputStream()) {
            field(out, boundary, "model_type", "webird");
            field(out, boundary, "province", province);
            write(out, "--" + boundary + "\r\nContent-Disposition: form-data; name=\"file\"; filename=\"recording.wav\"\r\nContent-Type: audio/wav\r\n\r\n");
            try (InputStream in = new BufferedInputStream(new FileInputStream(wav))) {
                byte[] buf = new byte[32768]; int n; while ((n = in.read(buf)) >= 0) out.write(buf, 0, n);
            }
            write(out, "\r\n--" + boundary + "--\r\n");
        }
        try {
            JSONObject root = new JSONObject(read(c));
            JSONArray a = root.optJSONArray("results");
            List<Prediction> result = new ArrayList<>();
            if (a != null) for (int i = 0; i < a.length(); i++) result.add(Prediction.fromJson(a.getJSONObject(i)));
            return result;
        } finally { c.disconnect(); }
    }

    private static void field(OutputStream out, String boundary, String key, String value) throws Exception {
        write(out, "--" + boundary + "\r\nContent-Disposition: form-data; name=\"" + key + "\"\r\n\r\n" + value + "\r\n");
    }
    private static void write(OutputStream out, String s) throws Exception { out.write(s.getBytes(StandardCharsets.UTF_8)); }
    private static String read(HttpURLConnection c) throws Exception {
        int status = c.getResponseCode(); InputStream in = status >= 200 && status < 300 ? c.getInputStream() : c.getErrorStream();
        ByteArrayOutputStream out = new ByteArrayOutputStream(); byte[] b = new byte[16384]; int n;
        while (in != null && (n = in.read(b)) >= 0) out.write(b, 0, n);
        String text = out.toString(StandardCharsets.UTF_8.name());
        if (status < 200 || status >= 300) throw new IllegalStateException("服务器返回 " + status + (text.isEmpty() ? "" : "：" + text));
        return text;
    }
}
