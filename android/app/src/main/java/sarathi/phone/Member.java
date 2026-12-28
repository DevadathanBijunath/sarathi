package sarathi.phone;

import org.json.*;

/** One of your devices, in your private account. */
public class Member {
    public String id = "", name = "", kind = "", pub = "", addr = ""; public int port; public double added, gone;
    public boolean here() { return gone == 0 || gone < added; }
    JSONObject json() throws JSONException { JSONObject o = new JSONObject().put("id", id).put("name", name).put("kind", kind).put("pub", pub).put("addr", addr).put("port", port).put("added", added); if (gone > 0) o.put("gone", gone); return o; }
    static Member of(JSONObject o) { Member m = new Member(); m.id = o.optString("id"); m.name = Link.cut(o.optString("name"), 30); m.kind = o.optString("kind"); m.pub = o.optString("pub"); m.addr = o.optString("addr"); m.port = o.optInt("port"); m.added = o.optDouble("added", 0); m.gone = o.optDouble("gone", 0); return m; }
}
