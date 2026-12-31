package com.hgsoft.higraosg;

import android.app.AlarmManager;
import android.app.Application;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Build;

/**
 * HigraOSg 기기 알림 (v1.4.0g, v1.5.0g). GDScript가 JavaClassWrapper로 정적 메서드를 부른다.
 * 앱이 꺼져 있어도 AlarmManager가 HgNotify(BroadcastReceiver, 매니페스트에 등록)를 깨워 알림을 띄운다.
 * Godot 4.3에는 Context를 넘기는 길이 없어 ActivityThread.currentApplication()으로 얻는다.
 *
 * v1.5.0g: 예약을 SharedPreferences에 적어 두고 휴대폰을 다시 켜면(HgBoot) 다시 예약한다.
 * 알림 단추: 알람은 "5분 뒤에"(여기서 다시 예약), 할 일은 "끝냈어"(적어 두면 앱이 다음에 켜질 때 끝냄 표시).
 */
public class HgNotify extends BroadcastReceiver {
    static final String CHANNEL = "higraosg";
    static final String ACTION = "com.hgsoft.higraosg.NOTIFY";
    static final String ACT_SNOOZE = "com.hgsoft.higraosg.SNOOZE";
    static final String ACT_DONE = "com.hgsoft.higraosg.DONE";
    static final String PREFS = "hgnotify";
    static final char SEP = '\u001f';

    static Context ctx() {
        try {
            Object app = Class.forName("android.app.ActivityThread").getMethod("currentApplication").invoke(null);
            return (Application) app;
        } catch (Throwable t) {
            return null;
        }
    }

    static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    static void channel(Context c) {
        if (Build.VERSION.SDK_INT >= 26) {
            NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
            if (nm.getNotificationChannel(CHANNEL) == null) {
                NotificationChannel ch = new NotificationChannel(CHANNEL, "HigraOSg", NotificationManager.IMPORTANCE_HIGH);
                nm.createNotificationChannel(ch);
            }
        }
    }

    static PendingIntent self(Context c, String action, int id, String title, String body, String kind, int code) {
        Intent i = new Intent(c, HgNotify.class);
        i.setAction(action);
        i.putExtra("id", id);
        i.putExtra("title", title);
        i.putExtra("body", body);
        i.putExtra("kind", kind);
        return PendingIntent.getBroadcast(c, code, i, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
    }

    static void post(Context c, int id, String title, String body, String kind) {
        channel(c);
        Notification.Builder b = Build.VERSION.SDK_INT >= 26 ? new Notification.Builder(c, CHANNEL) : new Notification.Builder(c);
        b.setSmallIcon(c.getApplicationInfo().icon).setContentTitle(title).setContentText(body).setAutoCancel(true)
            .setStyle(new Notification.BigTextStyle().bigText(body));
        Intent open = c.getPackageManager().getLaunchIntentForPackage(c.getPackageName());
        if (open != null) {
            b.setContentIntent(PendingIntent.getActivity(c, id, open, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT));
        }
        String ko = c.getResources().getConfiguration().locale.getLanguage();
        if ("alarm".equals(kind) || "timer".equals(kind)) {
            b.addAction(new Notification.Action.Builder(0, label(ko, "snooze"), self(c, ACT_SNOOZE, id, title, body, kind, id + 100000)).build());
        } else if ("todo".equals(kind)) {
            b.addAction(new Notification.Action.Builder(0, label(ko, "done"), self(c, ACT_DONE, id, title, body, kind, id + 200000)).build());
        }
        ((NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE)).notify(id, b.build());
    }

    static String label(String lang, String what) {
        boolean snooze = "snooze".equals(what);
        if ("ko".equals(lang)) return snooze ? "5분 뒤에" : "끝냈어";
        if ("ja".equals(lang)) return snooze ? "5分後に" : "完了";
        if ("zh".equals(lang)) return snooze ? "5 分钟后" : "完成";
        return snooze ? "In 5 min" : "Done";
    }

    static boolean arm(Context c, int id, long atMillis, String title, String body, String kind) {
        AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
        PendingIntent p = self(c, ACTION, id, title, body, kind, id);
        boolean exact = Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms();
        if (exact && Build.VERSION.SDK_INT >= 23) {
            am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, p);
        } else if (Build.VERSION.SDK_INT >= 23) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, p);
        } else {
            am.set(AlarmManager.RTC_WAKEUP, atMillis, p);
        }
        return true;
    }

    static void remember(Context c, int id, long atMillis, String title, String body, String kind) {
        prefs(c).edit().putString("s" + id, atMillis + "" + SEP + title + SEP + body + SEP + kind).apply();
    }

    /** 바로 알림. 되면 true */
    public static boolean show(int id, String title, String body) {
        Context c = ctx();
        if (c == null) return false;
        try {
            post(c, id, title, body, "");
            return true;
        } catch (Throwable t) {
            return false;
        }
    }

    /** atMillis(유닉스 밀리초)에 알림 예약. 같은 id면 바꿈 */
    public static boolean schedule(int id, long atMillis, String title, String body) {
        return schedule2(id, atMillis, title, body, "");
    }

    /** kind: "alarm" · "timer" · "todo" · "event" (단추가 달라짐). 다시 켜도 남게 적어 둔다 */
    public static boolean schedule2(int id, long atMillis, String title, String body, String kind) {
        Context c = ctx();
        if (c == null) return false;
        try {
            arm(c, id, atMillis, title, body, kind);
            remember(c, id, atMillis, title, body, kind);
            return true;
        } catch (Throwable t) {
            return false;
        }
    }

    public static boolean cancel(int id) {
        Context c = ctx();
        if (c == null) return false;
        try {
            AlarmManager am = (AlarmManager) c.getSystemService(Context.ALARM_SERVICE);
            am.cancel(self(c, ACTION, id, "", "", "", id));
            prefs(c).edit().remove("s" + id).apply();
            return true;
        } catch (Throwable t) {
            return false;
        }
    }

    /** 정확한 알람을 쓸 수 있는가 (안드로이드 12+는 사용자가 허용해야 함) */
    public static boolean canExact() {
        Context c = ctx();
        if (c == null || Build.VERSION.SDK_INT < 31) return true;
        try {
            return ((AlarmManager) c.getSystemService(Context.ALARM_SERVICE)).canScheduleExactAlarms();
        } catch (Throwable t) {
            return true;
        }
    }

    /** 정확한 알람 허용 화면 열기 */
    public static boolean openExactSettings() {
        Context c = ctx();
        if (c == null || Build.VERSION.SDK_INT < 31) return false;
        try {
            Intent i = new Intent("android.settings.REQUEST_SCHEDULE_EXACT_ALARM", Uri.parse("package:" + c.getPackageName()));
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            c.startActivity(i);
            return true;
        } catch (Throwable t) {
            return false;
        }
    }

    /** 알림에서 "끝냈어"를 누른 할 일 글들 (줄바꿈으로 이음). 읽으면 비운다 */
    public static String takeDone() {
        Context c = ctx();
        if (c == null) return "";
        SharedPreferences p = prefs(c);
        String s = p.getString("done", "");
        p.edit().remove("done").apply();
        return s;
    }

    /** 다시 켠 뒤: 적어 둔 예약 중 아직 안 지난 것을 다시 건다. 건 수 */
    static int rearm(Context c) {
        SharedPreferences p = prefs(c);
        long now = System.currentTimeMillis();
        int n = 0;
        SharedPreferences.Editor ed = p.edit();
        for (java.util.Map.Entry<String, ?> e : p.getAll().entrySet()) {
            if (!e.getKey().startsWith("s")) continue;
            String[] f = String.valueOf(e.getValue()).split(String.valueOf(SEP), -1);
            if (f.length < 4) { ed.remove(e.getKey()); continue; }
            long at = Long.parseLong(f[0]);
            if (at <= now) { ed.remove(e.getKey()); continue; }
            arm(c, Integer.parseInt(e.getKey().substring(1)), at, f[1], f[2], f[3]);
            n++;
        }
        ed.apply();
        return n;
    }

    /** 알림 기능 판 (2 = 다시 켜도 남기·단추) */
    public static int version() {
        return 2;
    }

    @Override
    public void onReceive(Context c, Intent i) {
        String a = i.getAction();
        int id = i.getIntExtra("id", 1);
        String title = i.getStringExtra("title");
        String body = i.getStringExtra("body");
        String kind = i.getStringExtra("kind");
        try {
            NotificationManager nm = (NotificationManager) c.getSystemService(Context.NOTIFICATION_SERVICE);
            if (ACTION.equals(a)) {
                prefs(c).edit().remove("s" + id).apply();
                post(c, id, title, body, kind == null ? "" : kind);
            } else if (ACT_SNOOZE.equals(a)) {
                nm.cancel(id);
                long at = System.currentTimeMillis() + 5 * 60 * 1000L;
                arm(c, id, at, title, body, kind);
                remember(c, id, at, title, body, kind);
            } else if (ACT_DONE.equals(a)) {
                nm.cancel(id);
                SharedPreferences p = prefs(c);
                String old = p.getString("done", "");
                p.edit().putString("done", old.isEmpty() ? body : old + "\n" + body).apply();
            }
        } catch (Throwable t) {
            // 알림을 못 띄우면 조용히 넘어간다
        }
    }

    /** 휴대폰을 다시 켜면 (BOOT_COMPLETED) 예약을 다시 건다. 매니페스트에 따로 등록 (내보냄, 시스템이 부름) */
    public static class Boot extends BroadcastReceiver {
        @Override
        public void onReceive(Context c, Intent i) {
            String a = i.getAction();
            if (!Intent.ACTION_BOOT_COMPLETED.equals(a) && !"android.intent.action.MY_PACKAGE_REPLACED".equals(a)) return;
            try {
                rearm(c);
            } catch (Throwable t) {
                // 넘어간다
            }
        }
    }
}
