package sarathi.phone;

import android.app.*;
import android.content.*;
import android.os.Bundle;
import android.service.notification.*;
import java.util.*;

/** Your notifications, read only when you ask. Nothing is kept. */
public class Notes extends NotificationListenerService {
    static volatile Notes it; @Override public void onListenerConnected() { it = this; } @Override public void onListenerDisconnected() { it = null; }
    static final String OFF = "On the phone, open Sarathi, Set up, and switch on Notifications first.";
    private static String s(Bundle b, String k) { CharSequence c = b.getCharSequence(k); return c == null ? "" : c.toString().trim(); }
    private String app(StatusBarNotification n) { try { return getPackageManager().getApplicationLabel(getPackageManager().getApplicationInfo(n.getPackageName(), 0)).toString(); } catch (Exception e) { return ""; } }
    static String read(String from) {
        Notes me = it; if (me == null) return OFF; StringBuilder o = new StringBuilder(); int k = 0; Set<String> seen = new HashSet<>(); String want = from.toLowerCase(Locale.ROOT);
        try { for (StatusBarNotification n : me.getActiveNotifications()) { Notification x = n.getNotification(); if (n.isOngoing() || n.getPackageName().equals(me.getPackageName()) || n.getPackageName().matches("android|com\\.android\\.systemui") || (x.flags & Notification.FLAG_GROUP_SUMMARY) != 0) continue; String who = s(x.extras, Notification.EXTRA_TITLE), what = s(x.extras, Notification.EXTRA_BIG_TEXT), app = me.app(n); if (what.isEmpty()) what = s(x.extras, Notification.EXTRA_TEXT); if (who.isEmpty() && what.isEmpty() || !want.isEmpty() && !(who + " " + app).toLowerCase(Locale.ROOT).contains(want)) continue;
            String l = app + ", " + who + ": " + Link.cut(what, 220); if (seen.add(l)) { if (++k > 8) break; o.append(o.length() > 0 ? "\n" : "").append(l); } } } catch (SecurityException e) { return OFF; }
        return o.length() > 0 ? o.toString() : want.isEmpty() ? "No new notifications." : "Nothing new from " + from + ".";
    }
    private static Notification.Action box(Notification n) { if (n.actions != null) for (Notification.Action a : n.actions) if (a.getRemoteInputs() != null) for (RemoteInput r : a.getRemoteInputs()) if (r.getAllowFreeFormInput()) return a; return null; }
    /** The newest message that can be answered, from this person if a name is given. */
    static StatusBarNotification waiting(String who) { Notes me = it; if (me == null) return null; StatusBarNotification best = null; try { for (StatusBarNotification n : me.getActiveNotifications()) if (box(n.getNotification()) != null && (who.isEmpty() || s(n.getNotification().extras, Notification.EXTRA_TITLE).toLowerCase(Locale.ROOT).contains(who.toLowerCase(Locale.ROOT))) && (best == null || n.getPostTime() > best.getPostTime())) best = n; } catch (SecurityException e) { } return best; }
    static String name(StatusBarNotification n) { String t = s(n.getNotification().extras, Notification.EXTRA_TITLE); Notes me = it; return me == null ? t : t + " on " + me.app(n); }
    static String reply(StatusBarNotification n, String text) { Notification.Action a = box(n.getNotification()); if (a == null || it == null) return "That message can't be answered from here any more."; Bundle b = new Bundle(); for (RemoteInput r : a.getRemoteInputs()) b.putCharSequence(r.getResultKey(), text); Intent i = new Intent(); RemoteInput.addResultsToIntent(a.getRemoteInputs(), i, b); try { a.actionIntent.send(it, 0, i); return "Sent to " + name(n) + "."; } catch (PendingIntent.CanceledException e) { return "That message can't be answered from here any more."; } }
}
