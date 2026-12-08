package icu.webird.soundscape;

import android.content.Context;
import org.json.JSONArray;
import org.json.JSONObject;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

final class AtlasRepository {
    private final Context context;
    private final List<Bird> birds = new ArrayList<>();
    private final Map<String, Bird> byCode = new HashMap<>();
    AtlasRepository(Context context) { this.context = context.getApplicationContext(); }

    synchronized List<Bird> load() throws Exception {
        if (!birds.isEmpty()) return new ArrayList<>(birds);
        String json = readAsset("china-bird-atlas.json");
        JSONArray list = new JSONObject(json).getJSONArray("birds");
        if (list.length() < 1800) throw new IllegalStateException("内置图鉴数据不完整");
        for (int i = 0; i < list.length(); i++) {
            Bird b = Bird.fromJson(list.getJSONObject(i));
            if (byCode.containsKey(b.code)) throw new IllegalStateException("图鉴 code 重复: " + b.code);
            birds.add(b); byCode.put(b.code, b);
        }
        return new ArrayList<>(birds);
    }

    synchronized Bird find(String code) { return byCode.get(code); }

    String readAsset(String name) throws Exception {
        try (InputStream in = context.getAssets().open(name); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            byte[] buffer = new byte[32768]; int n;
            while ((n = in.read(buffer)) >= 0) out.write(buffer, 0, n);
            return out.toString(StandardCharsets.UTF_8.name());
        }
    }
}
