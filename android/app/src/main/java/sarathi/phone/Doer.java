package sarathi.phone;

import android.Manifest;
import android.app.KeyguardManager;
import android.content.*;
import android.content.pm.*;
import android.database.Cursor;
import android.hardware.camera2.*;
import android.media.*;
import android.net.Uri;
import android.os.*;
import android.provider.*;
import android.telephony.*;
import android.view.KeyEvent;
import java.io.*;
import java.text.SimpleDateFormat;
import java.util.*;

/** Does what Rules understood. Calls, messages and risky buttons always ask first, wherever they were asked from. */
class Doer {
    final Context c; Doer(Context c) { this.c = c; }
    static class No extends Exception { No(String s) { super(s); } }
    boolean can(String p) { return c.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED; }
    boolean locked() { return ((KeyguardManager) c.getSystemService(Context.KEYGUARD_SERVICE)).isKeyguardLocked(); }
    private static final String SCREEN = "open|settings|camera|map|search|tap|type|scroll|screen|press|shot|whatsapp|alarm|timer|remind|remindin|file";

    /** Null when nothing here is for the phone, so a computer or the web can answer instead. */
    Link.Reply handle(String text, boolean sure, boolean here) {
        List<Rules.Act> acts = new ArrayList<>(); for (String p : Rules.parts(text)) { Rules.Act a = Rules.parse(p); if (a == null) return null; acts.add(a); } if (acts.isEmpty()) return null;
        StringBuilder ask = new StringBuilder(), o = new StringBuilder(); try { if (!sure) for (Rules.Act a : acts) { String q = question(a); if (q != null) ask.append(ask.length() > 0 ? " " : "").append(q); } } catch (No e) { return new Link.Reply(e.getMessage(), false); } if (ask.length() > 0) return new Link.Reply(ask.toString(), true);
        for (int n = 0; n < acts.size(); n++) { Rules.Act a = acts.get(n); String r; try { if (a.skill.matches(SCREEN)) light(); if (locked() && a.skill.matches(SCREEN)) throw new No((here ? "" : "The phone is locked. ") + "Unlock it first."); if (a.skill.matches("tap|type|scroll|screen|shot")) settle(); r = run(a); if (a.skill.matches("open|settings|search|map|camera|tap|press")) moved = SystemClock.uptimeMillis(); } catch (No e) { r = e.getMessage(); n = acts.size(); } catch (Exception e) { r = "That didn't work on this phone."; } o.append(o.length() > 0 ? "\n" : "").append(r); }
        return new Link.Reply(o.toString(), false);
    }
    private long moved; private void settle() { long n = moved + 1600 - SystemClock.uptimeMillis(); if (n > 0) SystemClock.sleep(n); }   // a page that was just opened needs a moment
    /** Lights the screen, as if you had picked the phone up. It can't unlock it. */
    @SuppressWarnings("deprecation") void light() { PowerManager p = (PowerManager) c.getSystemService(Context.POWER_SERVICE); if (p.isInteractive()) return; p.newWakeLock(PowerManager.SCREEN_BRIGHT_WAKE_LOCK | PowerManager.ACQUIRE_CAUSES_WAKEUP, "sarathi:screen").acquire(15000); SystemClock.sleep(900); }
    private String question(Rules.Act a) throws No {
        switch (a.skill) {
            case "call": { String[] p = person(a.x); return "Call " + p[0] + (p[0].equals(p[1]) ? "" : ", " + p[1]) + "?"; }
            case "text": { String[] p = person(a.x); return "Text " + p[0] + (p[0].equals(p[1]) ? "" : ", " + p[1]) + ": \"" + a.y + "\"?"; }
            case "reply": { if (Notes.it == null) throw new No(Notes.OFF); android.service.notification.StatusBarNotification n = Notes.waiting(a.x); if (n == null) throw new No(a.x.isEmpty() ? "There's no message waiting that I can answer." : "There's no message from " + a.x + " waiting that I can answer."); return "Reply to " + Notes.name(n) + ": \"" + a.y + "\"?"; }
            case "tap": return a.x.toLowerCase(Locale.ROOT).matches(".*\\b(?:send|post|publish|share|pay|buy|order|purchase|transfer|delete|remove|erase|reset|uninstall|call|confirm|allow|accept|agree|install|subscribe|log ?out|sign ?out)\\b.*") ? "Tap \"" + a.x + "\"?" : null;
        } return null;
    }
    private Hands hands() throws No { Hands h = Hands.it; if (h == null) throw new No(Hands.OFF); return h; }
    private void go(Intent i) throws No { i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK); Context from = Hands.it != null ? Hands.it : Main.showing != null ? Main.showing : null; if (from == null) throw new No(Hands.OFF); try { from.startActivity(i); } catch (ActivityNotFoundException | SecurityException e) { throw new No("There's no app here for that."); } }
    private String run(Rules.Act a) throws Exception {
        AudioManager au = (AudioManager) c.getSystemService(Context.AUDIO_SERVICE);
        switch (a.skill) {
            case "help": return "Try: open YouTube, turn on the torch, set an alarm for 7 am, read my notifications, call someone, text someone saying hi, take a screenshot, or open Notes on the MacBook.";
            case "calc": return a.x;
            case "battery": { BatteryManager b = (BatteryManager) c.getSystemService(Context.BATTERY_SERVICE); return "Battery is at " + b.getIntProperty(BatteryManager.BATTERY_PROPERTY_CAPACITY) + "%" + (b.isCharging() ? ", charging." : "."); }
            case "now": return a.x.equals("date") ? "It's " + new SimpleDateFormat("EEEE, d MMMM", Locale.ENGLISH).format(new Date()) + "." : "It's " + android.text.format.DateFormat.getTimeFormat(c).format(new Date()) + ".";
            case "torch": { CameraManager m = (CameraManager) c.getSystemService(Context.CAMERA_SERVICE); for (String id : m.getCameraIdList()) if (Boolean.TRUE.equals(m.getCameraCharacteristics(id).get(CameraCharacteristics.FLASH_INFO_AVAILABLE))) { m.setTorchMode(id, a.x.equals("on")); return "Torch " + a.x + "."; } return "This phone has no torch."; }
            case "volume": { int s = AudioManager.STREAM_MUSIC; if (a.x.equals("set")) { au.setStreamVolume(s, Math.round(au.getStreamMaxVolume(s) * a.n / 100f), AudioManager.FLAG_SHOW_UI); return "Volume is at " + a.n + "%."; } if (a.x.equals("mute")) { au.adjustStreamVolume(s, AudioManager.ADJUST_MUTE, 0); try { au.setRingerMode(AudioManager.RINGER_MODE_VIBRATE); } catch (SecurityException e) { } return "Muted. Calls will vibrate."; } if (a.x.equals("unmute")) { au.adjustStreamVolume(s, AudioManager.ADJUST_UNMUTE, 0); try { au.setRingerMode(AudioManager.RINGER_MODE_NORMAL); } catch (SecurityException e) { } return "Sound is on."; } for (int k = 0; k < 2; k++) au.adjustStreamVolume(s, a.x.equals("up") ? AudioManager.ADJUST_RAISE : AudioManager.ADJUST_LOWER, AudioManager.FLAG_SHOW_UI); return "Volume " + a.x + "."; }
            case "media": { int k = a.x.equals("next") ? KeyEvent.KEYCODE_MEDIA_NEXT : a.x.equals("previous") ? KeyEvent.KEYCODE_MEDIA_PREVIOUS : KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE; au.dispatchMediaKeyEvent(new KeyEvent(KeyEvent.ACTION_DOWN, k)); au.dispatchMediaKeyEvent(new KeyEvent(KeyEvent.ACTION_UP, k)); return "Done."; }
            case "shot": { File f = picture(); try { save(f, f.getName(), true); } finally { f.delete(); } return "Saved a screenshot in Pictures, Sarathi."; }
            case "lock": return hands().press("lock"); case "press": return hands().press(a.x); case "scroll": return hands().scroll(a.x); case "tap": return hands().tap(a.x); case "type": return hands().type(a.x); case "screen": return hands().read();
            case "notes": return Notes.read(a.x);
            case "reply": { android.service.notification.StatusBarNotification n = Notes.waiting(a.x); return n == null ? "That message has gone." : Notes.reply(n, a.y); }
            case "timer": go(new Intent(AlarmClock.ACTION_SET_TIMER).putExtra(AlarmClock.EXTRA_LENGTH, a.n).putExtra(AlarmClock.EXTRA_SKIP_UI, true)); return "Timer set for " + (a.n % 3600 == 0 ? a.n / 3600 + (a.n == 3600 ? " hour." : " hours.") : a.n % 60 == 0 ? a.n / 60 + (a.n == 60 ? " minute." : " minutes.") : a.n + " seconds.");
            case "alarm": return alarm(a.n % 1440, "Sarathi", "Alarm set for "); case "remind": return alarm(a.n % 1440, a.x, "I'll remind you to " + a.x + " at "); case "remindin": { Calendar k = Calendar.getInstance(); k.add(Calendar.MINUTE, a.n); return alarm(k.get(Calendar.HOUR_OF_DAY) * 60 + k.get(Calendar.MINUTE), a.x, "I'll remind you to " + a.x + " at "); }
            case "call": { need(Manifest.permission.CALL_PHONE); String[] p = person(a.x); go(new Intent(Intent.ACTION_CALL, Uri.fromParts("tel", p[1], null))); return "Calling " + p[0] + "."; }
            case "text": { need(Manifest.permission.SEND_SMS); String[] p = person(a.x); SmsManager m = SmsManager.getDefault(); m.sendMultipartTextMessage(p[1], null, m.divideMessage(a.y), null, null); return "Sent to " + p[0] + "."; }
            case "whatsapp": { String[] p = person(a.x); TelephonyManager t = (TelephonyManager) c.getSystemService(Context.TELEPHONY_SERVICE); String iso = t.getSimCountryIso(); String n = PhoneNumberUtils.formatNumberToE164(p[1], (iso == null || iso.isEmpty() ? Locale.getDefault().getCountry() : iso).toUpperCase(Locale.ROOT)); go(new Intent(Intent.ACTION_VIEW, Uri.parse("https://wa.me/" + (n == null ? p[1] : n).replaceAll("\\D", "") + "?text=" + Uri.encode(a.y))).setPackage("com.whatsapp")); return "It's written to " + p[0] + " in WhatsApp. Press send when it looks right."; }
            case "settings": return settings(a.x);
            case "camera": go(new Intent(a.x.equals("video") ? MediaStore.INTENT_ACTION_VIDEO_CAMERA : MediaStore.INTENT_ACTION_STILL_IMAGE_CAMERA).putExtra("android.intent.extras.CAMERA_FACING", a.x.equals("front") ? 1 : 0).putExtra("android.intent.extra.USE_FRONT_CAMERA", a.x.equals("front"))); return "The camera is ready.";
            case "map": go(new Intent(Intent.ACTION_VIEW, Uri.parse("google.navigation:q=" + Uri.encode(a.x)))); return "Finding the way to " + a.x + ".";
            case "search": return search(a.x, a.y);
            case "open": return open(a.x);
            case "file": { File f = find(a.x); if (f == null) throw new No("I couldn't find that."); Uri u = MediaStore.Files.getContentUri("external"); try (Cursor q = c.getContentResolver().query(u, new String[]{"_id", "mime_type"}, "_data=?", new String[]{f.getPath()}, null)) { if (q != null && q.moveToFirst()) { go(new Intent(Intent.ACTION_VIEW).setDataAndType(ContentUris.withAppendedId(u, q.getLong(0)), q.getString(1)).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)); return "Here's " + f.getName() + "."; } } return "I found " + f.getName() + ", but nothing here opens it."; }
            case "ring": ((Body) c).ring(); return "Here I am!";
        } throw new No("I can't do that yet.");
    }
    private void need(String p) throws No { if (!can(p)) throw new No("On the phone, open Sarathi, Set up, and allow Calls and texts first."); }
    private String alarm(int m, String label, String say) throws No { go(new Intent(AlarmClock.ACTION_SET_ALARM).putExtra(AlarmClock.EXTRA_HOUR, m / 60).putExtra(AlarmClock.EXTRA_MINUTES, m % 60).putExtra(AlarmClock.EXTRA_MESSAGE, label).putExtra(AlarmClock.EXTRA_SKIP_UI, true)); Calendar k = Calendar.getInstance(); k.set(Calendar.HOUR_OF_DAY, m / 60); k.set(Calendar.MINUTE, m % 60); return say + android.text.format.DateFormat.getTimeFormat(c).format(k.getTime()) + "."; }
    private String search(String q, String where) throws No {
        String e = Uri.encode(q), u; switch (where) { case "youtube": u = "https://www.youtube.com/results?search_query=" + e; break; case "spotify": u = "https://open.spotify.com/search/" + e; break; case "maps": u = "geo:0,0?q=" + e; break; case "play store": u = "market://search?q=" + e; break; case "amazon": u = "https://www.amazon.in/s?k=" + e; break; case "flipkart": u = "https://www.flipkart.com/search?q=" + e; break; default: u = "https://www.google.com/search?q=" + e; } go(new Intent(Intent.ACTION_VIEW, Uri.parse(u))); return "Here's " + q + (where.equals("google") ? "." : " on " + where + ".");
    }
    /** The app with that name, and what it's really called. Null when it isn't on this phone. */
    private Object[] app(String what) {
        String w = what.toLowerCase(Locale.ROOT).trim(); PackageManager pm = c.getPackageManager(); ResolveInfo best = null; int score = 0; String name = ""; for (ResolveInfo r : pm.queryIntentActivities(new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)) { String l = r.loadLabel(pm).toString(), x = l.toLowerCase(Locale.ROOT); int s = x.equals(w) ? 9 : x.replace(" ", "").equals(w.replace(" ", "")) ? 8 : x.startsWith(w) ? 6 : x.matches(".*\\b" + java.util.regex.Pattern.quote(w) + "\\b.*") ? 5 : w.length() > 3 && x.contains(w) ? 4 : w.length() > 4 && x.length() > 3 && w.contains(x) ? 3 : 0; if (s > score) { score = s; best = r; name = l; } }
        return best == null ? null : new Object[]{best, name};
    }
    boolean installed(String what) { return app(what) != null; }
    /** Opens an app that's on this phone, and nothing else. */
    String launch(String what) { if (!installed(what)) return "I can't find an app called " + what + " on this phone."; try { light(); if (locked()) return "The phone is locked. Unlock it first."; return open(what); } catch (No e) { return e.getMessage(); } }
    private String open(String what) throws No {
        String w = what.toLowerCase(Locale.ROOT).trim(); Object[] found = app(what);
        if (found != null) { ResolveInfo best = (ResolveInfo) found[0]; String name = (String) found[1]; go(new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setClassName(best.activityInfo.packageName, best.activityInfo.name).addFlags(Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)); return "Opened " + name + "."; }
        if (w.matches("(?:https?://)?[\\w-]+(?:\\.[\\w-]+)+(?:/\\S*)?")) { go(new Intent(Intent.ACTION_VIEW, Uri.parse(w.startsWith("http") ? w : "https://" + w))); return "Opened " + w + "."; } throw new No("I can't find an app called " + what + " on this phone.");
    }
    private String settings(String w) throws No {
        String[][] t = {{"wi-?fi|internet|network", Settings.ACTION_WIFI_SETTINGS}, {"bluetooth", Settings.ACTION_BLUETOOTH_SETTINGS}, {"(?:mobile )?data.*|sim.*", Settings.ACTION_DATA_ROAMING_SETTINGS}, {"hotspot|tethering|connections?", Settings.ACTION_WIRELESS_SETTINGS}, {"location|gps", Settings.ACTION_LOCATION_SOURCE_SETTINGS}, {"(?:airplane|flight).*", Settings.ACTION_AIRPLANE_MODE_SETTINGS}, {"do not disturb|dnd", "android.settings.ZEN_MODE_SETTINGS"}, {"dark mode|display|brightness|screen|wallpaper", Settings.ACTION_DISPLAY_SETTINGS}, {"nfc", Settings.ACTION_NFC_SETTINGS}, {"privacy|permissions?", Settings.ACTION_PRIVACY_SETTINGS}, {"security|fingerprint|lock screen", Settings.ACTION_SECURITY_SETTINGS}, {"battery|power", Intent.ACTION_POWER_USAGE_SUMMARY}, {"sounds?.*|volume|ringtone", Settings.ACTION_SOUND_SETTINGS}, {"storage|memory", Settings.ACTION_INTERNAL_STORAGE_SETTINGS}, {"apps?|applications?", Settings.ACTION_APPLICATION_SETTINGS}, {"notifications?", "android.settings.NOTIFICATION_SETTINGS"}, {"accessibility", Settings.ACTION_ACCESSIBILITY_SETTINGS}, {"language|keyboard", Settings.ACTION_LOCALE_SETTINGS}, {"date|time|date and time", Settings.ACTION_DATE_SETTINGS}, {"accounts?", Settings.ACTION_SYNC_SETTINGS}, {"about.*|device info", Settings.ACTION_DEVICE_INFO_SETTINGS}, {"vpn", Settings.ACTION_VPN_SETTINGS}, {"developer.*", Settings.ACTION_APPLICATION_DEVELOPMENT_SETTINGS}};
        for (String[] x : t) if (w.matches(x[0])) { go(new Intent(x[1])); return x[0].startsWith("privacy") ? "Here are the privacy settings." : "Here are the " + w + " settings."; } go(new Intent(Settings.ACTION_SETTINGS)); return w.isEmpty() ? "Here are the settings." : "I opened Settings. I don't know a page called " + w + ".";
    }
    /** A contact's name and number, or the number itself. */
    private String[] person(String who) throws No {
        String d = who.replaceAll("[ ()-]", ""); if (d.matches("\\+?\\d{3,15}")) return new String[]{d, d}; if (!can(Manifest.permission.READ_CONTACTS)) throw new No("On the phone, open Sarathi, Set up, and allow Calls and texts first."); String w = who.toLowerCase(Locale.ROOT).replaceFirst("^my ", "").trim(); Map<String, String> hit = new LinkedHashMap<>(); int best = 0;
        try (Cursor q = c.getContentResolver().query(ContactsContract.CommonDataKinds.Phone.CONTENT_URI, new String[]{"display_name", "data1", "is_super_primary"}, null, null, "is_super_primary desc, times_used desc")) { while (q != null && q.moveToNext()) { String n = q.getString(0), x = n == null ? "" : n.toLowerCase(Locale.ROOT).trim(); int s = x.equals(w) ? 3 : (" " + x + " ").contains(" " + w + " ") ? 2 : 0; if (s == 0 || s < best) continue; if (s > best) { best = s; hit.clear(); } hit.putIfAbsent(n, q.getString(1)); } }
        if (hit.isEmpty()) throw new No("I can't find " + who + " in your contacts."); if (hit.size() > 1) throw new No("Which one: " + String.join(", ", new ArrayList<>(hit.keySet()).subList(0, Math.min(5, hit.size()))) + "? Say the whole name."); Map.Entry<String, String> e = hit.entrySet().iterator().next(); return new String[]{e.getKey(), e.getValue()};
    }

    // --- files
    File picture() throws IOException { light(); settle(); if (locked()) throw new IOException("The phone is locked, so I can't see its screen."); Hands h = Hands.it; if (h == null) throw new IOException(Hands.OFF); h.hide(); SystemClock.sleep(150); File f = new File(c.getCacheDir(), "Screenshot " + new SimpleDateFormat("yyyy-MM-dd HH.mm.ss", Locale.ENGLISH).format(new Date()) + ".png"); h.picture(f); return f; }
    /** Puts a file in Pictures or Downloads, in a folder called Sarathi. */
    Uri save(File f, String name, boolean pic) throws IOException {
        ContentValues v = new ContentValues(); v.put("_display_name", name); v.put("relative_path", (pic ? "Pictures" : "Download") + "/Sarathi"); String ext = name.contains(".") ? name.substring(name.lastIndexOf('.') + 1).toLowerCase(Locale.ROOT) : "", mime = android.webkit.MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext); v.put("mime_type", mime == null ? "application/octet-stream" : mime);
        Uri u = c.getContentResolver().insert(pic ? MediaStore.Images.Media.EXTERNAL_CONTENT_URI : MediaStore.Downloads.EXTERNAL_CONTENT_URI, v); if (u == null) throw new IOException(); try (OutputStream o = c.getContentResolver().openOutputStream(u); InputStream i = new FileInputStream(f)) { byte[] b = new byte[65536]; int n; while ((n = i.read(b)) > 0) o.write(b, 0, n); } return u;
    }
    /** The newest photo, screenshot, video or file that fits the words. */
    File find(String what) {
        String w = what.toLowerCase(Locale.ROOT).replaceAll("\\b(?:my|the|a|latest|last|newest|most recent|recent|new|file|called|named)\\b", " ").trim(), type = null, sel = "1=1"; List<String> args = new ArrayList<>();
        if (w.matches(".*\\bscreen ?shots?\\b.*")) { sel += " and media_type=1 and (_display_name like ? or relative_path like ?)"; args.add("%screenshot%"); args.add("%screenshot%"); w = w.replaceAll("screen ?shots?", ""); } else if (w.matches(".*\\b(?:photos?|pictures?|pics?|images?|selfie)\\b.*")) { sel += " and media_type=1"; w = w.replaceAll("\\b(?:photos?|pictures?|pics?|images?|selfie)\\b", ""); } else if (w.matches(".*\\b(?:videos?|recording)\\b.*")) { sel += " and media_type=3"; w = w.replaceAll("\\b(?:videos?|recording)\\b", ""); } else if (w.matches(".*\\bpdf\\b.*")) { sel += " and _display_name like ?"; args.add("%.pdf"); w = w.replaceAll("\\bpdf\\b", ""); } else if (w.matches(".*\\b(?:downloads?)\\b.*")) { sel += " and relative_path like ?"; args.add("%download%"); w = w.replaceAll("\\bdownloads?\\b", ""); } else if (w.trim().isEmpty()) return null;
        for (String x : w.trim().split("[^\\p{L}\\p{N}]+")) if (!x.isEmpty()) { sel += " and _display_name like ?"; args.add("%" + x + "%"); }
        try (Cursor q = c.getContentResolver().query(MediaStore.Files.getContentUri("external"), new String[]{"_data"}, sel + " and _size>0", args.toArray(new String[0]), "date_modified desc")) { while (q != null && q.moveToNext()) { File f = new File(q.getString(0)); if (f.isFile() && f.canRead()) return f; } } catch (RuntimeException e) { android.util.Log.w("sarathi", "find", e); } return null;
    }
}
