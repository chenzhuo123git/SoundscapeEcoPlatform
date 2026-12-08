package icu.webird.soundscape;

import org.json.JSONArray;
import org.json.JSONObject;
import java.util.ArrayList;
import java.util.List;

final class Bird {
    int id;
    String code = "", name = "", commonName = "", scientificName = "", description = "", image = "";
    boolean supported;JSONObject distribution=new JSONObject();
    final List<String> provinces = new ArrayList<>();

    static Bird fromJson(JSONObject o) {
        Bird b = new Bird();
        b.id = o.optInt("id");
        b.code = o.optString("code");
        b.name = o.optString("name", b.code);
        b.commonName = o.optString("common_name");
        b.scientificName = o.optString("scientific_name");
        b.description = o.optString("description");
        b.image = o.optString("image");
        try{for(String key:new String[]{"distribution_points","distribution_source","gbif_distribution"})if(o.has(key))b.distribution.put(key,o.get(key));}catch(Exception ignored){}
        b.supported = o.optJSONArray("models") != null && o.optJSONArray("models").length() > 0;
        JSONArray p = o.optJSONArray("province_names");
        if (p != null) for (int i = 0; i < p.length(); i++) b.provinces.add(p.optString(i));
        return b;
    }
}

final class Prediction {
    String code = "", name = "", scientific = "";
    double probability;

    static Prediction fromJson(JSONObject o) {
        Prediction p = new Prediction();
        p.code = o.optString("code");
        p.name = o.optString("name", p.code);
        p.scientific = o.optString("scientific");
        p.probability = o.has("confidence_percent") ? o.optDouble("confidence_percent") / 100.0 : parsePercent(o.optString("prob"));
        return p;
    }

    private static double parsePercent(String value) {
        try { return Double.parseDouble(value.replace("%", "").trim()) / 100.0; }
        catch (Exception ignored) { return 0; }
    }
}

final class RecordingRecord {
    String id, title, audioFile, note = "", localSite = "", created, sourceName = "";
    double duration;
    boolean favorite;
    final List<Prediction> birds = new ArrayList<>();
    final List<String> confirmedCodes = new ArrayList<>();

    JSONObject toJson() {
        JSONObject o = new JSONObject();
        try {
            o.put("id", id).put("title", title).put("audioFile", audioFile).put("note", note)
                .put("sourceName",sourceName).put("localSite", localSite).put("created", created).put("duration", duration).put("favorite", favorite);
            JSONArray a = new JSONArray();
            for (Prediction p : birds) a.put(new JSONObject().put("code", p.code).put("name", p.name).put("scientific", p.scientific).put("probability", p.probability));
            o.put("birds", a).put("confirmedCodes", new JSONArray(confirmedCodes));
        } catch (Exception ignored) {}
        return o;
    }

    static RecordingRecord fromJson(JSONObject o) {
        RecordingRecord r = new RecordingRecord();
        r.id = o.optString("id"); r.title = o.optString("title"); r.audioFile = o.optString("audioFile");
        r.sourceName=o.optString("sourceName"); r.note = o.optString("note"); r.localSite = o.optString("localSite"); r.created = o.optString("created");
        r.duration = o.optDouble("duration"); r.favorite = o.optBoolean("favorite");
        JSONArray a = o.optJSONArray("birds");
        if (a != null) for (int i = 0; i < a.length(); i++) {
            JSONObject x = a.optJSONObject(i); if (x == null) continue;
            Prediction p = new Prediction(); p.code=x.optString("code"); p.name=x.optString("name");
            p.scientific=x.optString("scientific"); p.probability=x.optDouble("probability"); r.birds.add(p);
        }
        JSONArray c = o.optJSONArray("confirmedCodes");
        if (c != null) for (int i = 0; i < c.length(); i++) r.confirmedCodes.add(c.optString(i));
        return r;
    }
}
