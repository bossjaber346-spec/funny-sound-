set -e
SDK="$ANDROID_HOME"
export PATH="$(ls -d $SDK/build-tools/* | sort -V | tail -1):$PATH"
JAR="$(ls -d $SDK/platforms/android-* | sort -V | tail -1)/android.jar"
P="$HOME/soundboard"
rm -rf "$P"
mkdir -p "$P/src/com/my/sound" "$P/obj" "$P/dex"
cd "$P"
cat > AndroidManifest.xml <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="com.my.sound" android:versionCode="3" android:versionName="3.0">
  <uses-sdk android:minSdkVersion="26" android:targetSdkVersion="28"/>
  <uses-permission android:name="android.permission.INTERNET"/>
  <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW"/>
  <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE"/>
  <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
  <uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS"/>
  <application android:label="Funny Sound" android:theme="@android:style/Theme.DeviceDefault.NoActionBar">
    <activity android:name=".Main" android:exported="true">
      <intent-filter>
        <action android:name="android.intent.action.MAIN"/>
        <category android:name="android.intent.category.LAUNCHER"/>
      </intent-filter>
    </activity>
    <service android:name=".Ball"/>
  </application>
</manifest>
EOF
cat > src/com/my/sound/Main.java <<'EOF'
package com.my.sound;

import android.app.Activity;
import android.content.*;
import android.database.Cursor;
import android.net.Uri;
import android.os.Bundle;
import android.provider.OpenableColumns;
import android.provider.Settings;
import android.graphics.Typeface;
import android.view.View;
import android.widget.*;
import java.io.*;
import java.util.*;

public class Main extends Activity {
    SharedPreferences sp;
    LinearLayout root;
    TextView status;
    int fg;
    boolean askedS, askedO;

    int dp(int v) { return (int) (v * getResources().getDisplayMetrics().density); }

    TextView text(String s, int size, boolean bold) {
        TextView t = new TextView(this);
        t.setText(s); t.setTextSize(size); t.setTextColor(fg);
        if (bold) t.setTypeface(null, Typeface.BOLD);
        t.setPadding(0, dp(8), 0, dp(4));
        root.addView(t);
        return t;
    }

    void addSwitch(String label, final String key, boolean def) {
        Switch s = new Switch(this);
        s.setText(label); s.setTextColor(fg); s.setTextSize(16);
        s.setPadding(0, dp(10), 0, dp(10));
        s.setChecked(sp.getBoolean(key, def));
        s.setOnCheckedChangeListener((v, c) -> {
            sp.edit().putBoolean(key, c).apply();
            if (key.equals("dark")) recreate();
            else if (key.equals("ball_on") && c) startBall();
        });
        root.addView(s);
    }

    void addSeek(final String label, final String key, final int min, int max, int def, final String unit) {
        final TextView t = text("", 16, false);
        int cur = sp.getInt(key, def);
        t.setText(label + ": " + cur + unit);
        SeekBar sb = new SeekBar(this);
        sb.setMax(max - min);
        sb.setProgress(cur - min);
        sb.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            public void onProgressChanged(SeekBar s, int p, boolean u) { t.setText(label + ": " + (p + min) + unit); }
            public void onStartTrackingTouch(SeekBar s) {}
            public void onStopTrackingTouch(SeekBar s) { sp.edit().putInt(key, s.getProgress() + min).apply(); }
        });
        root.addView(sb);
    }

    void addButton(String label, View.OnClickListener l) {
        Button b = new Button(this);
        b.setText(label);
        b.setOnClickListener(l);
        root.addView(b);
    }

    @Override
    protected void onCreate(Bundle b) {
        super.onCreate(b);
        sp = getSharedPreferences("s", 0);
        boolean d = sp.getBoolean("dark", true);
        fg = d ? 0xFFFFFFFF : 0xFF111111;
        ScrollView sv = new ScrollView(this);
        sv.setBackgroundColor(d ? 0xFF121212 : 0xFFF5F5F5);
        root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(16), dp(40), dp(16), dp(32));
        sv.addView(root);
        setContentView(sv);

        text("\uD83D\uDD0A Funny Sound", 26, true);
        status = text("", 14, false);
        addButton("Fix permissions", v -> { askedS = false; askedO = false; onResume(); });

        text("Ball", 20, true);
        addSwitch("Show floating ball", "ball_on", true);
        addSeek("Ball size", "size", 40, 120, 56, " dp");
        addSeek("Ball opacity", "alpha", 20, 100, 80, " %");
        addSwitch("Snap ball to screen edge", "snap", true);

        text("Panel", 20, true);
        addSeek("Panel height", "panelH", 30, 90, 50, " %");
        addSwitch("Dark mode", "dark", true);

        text("Sound", 20, true);
        addSwitch("Auto loudspeaker when playing (so the mic picks it up)", "autospk", true);
        addSwitch("Set phone media volume to max when playing", "maxvol", false);
        addSeek("Sound volume", "vol", 10, 100, 100, " %");
        addSeek("Loudness boost (may distort)", "boost", 0, 10, 0, "");

        text("Add sounds", 20, true);
        addButton("Add sounds from phone", v -> {
            Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT);
            i.setType("audio/*");
            i.addCategory(Intent.CATEGORY_OPENABLE);
            i.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
            startActivityForResult(i, 7);
        });
        text("Online: open the panel, tap \uD83C\uDF10 Online, type a word and press Search. "
                + "Tap a result to play it, long-press to save it to My sounds. "
                + "(Free CC-licensed sounds, needs internet.)", 14, false);
        text("Or copy MP3 files into the folder: Music/FunnySounds (Music and Download folders are also scanned).\n"
                + "In the panel, long-press a sound to add or remove a star \u2605 (favorites).", 14, false);

        text("Tips for calls", 20, true);
        text("1. Turn on the loudspeaker in the call app.\n"
                + "2. Raise the phone volume and keep the mic close to the speaker.\n"
                + "3. Do not use headphones, the mic cannot hear them.\n"
                + "4. Some apps cancel echo and may cut the sound a little.", 14, false);

        addButton("Reset all settings", v -> { sp.edit().clear().apply(); recreate(); });
    }

    void startBall() {
        if (Settings.canDrawOverlays(this) && sp.getBoolean("ball_on", true))
            startForegroundService(new Intent(this, Ball.class));
    }

    @Override
    protected void onResume() {
        super.onResume();
        boolean st = checkSelfPermission("android.permission.READ_EXTERNAL_STORAGE") == 0;
        boolean ov = Settings.canDrawOverlays(this);
        status.setText("Storage: " + (st ? "\u2714" : "\u2718") + "   Overlay: " + (ov ? "\u2714" : "\u2718"));
        if (!st && !askedS) {
            askedS = true;
            requestPermissions(new String[]{"android.permission.READ_EXTERNAL_STORAGE"}, 1);
        } else if (!ov && !askedO) {
            askedO = true;
            Toast.makeText(this, "Allow display over other apps", Toast.LENGTH_LONG).show();
            startActivity(new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:" + getPackageName())));
        } else {
            startBall();
        }
    }

    @Override
    protected void onActivityResult(int req, int res, Intent d) {
        super.onActivityResult(req, res, d);
        if (req != 7 || res != RESULT_OK || d == null) return;
        final List<Uri> us = new ArrayList<>();
        if (d.getClipData() != null) {
            for (int i = 0; i < d.getClipData().getItemCount(); i++) us.add(d.getClipData().getItemAt(i).getUri());
        } else if (d.getData() != null) us.add(d.getData());
        new Thread(() -> {
            int ok = 0;
            File dir = new File(getExternalFilesDir(null), "sounds");
            dir.mkdirs();
            for (Uri u : us) {
                try {
                    String name = "sound" + System.currentTimeMillis() + ".mp3";
                    Cursor c = getContentResolver().query(u, null, null, null, null);
                    if (c != null) {
                        if (c.moveToFirst()) {
                            int ix = c.getColumnIndex(OpenableColumns.DISPLAY_NAME);
                            if (ix >= 0) name = c.getString(ix);
                        }
                        c.close();
                    }
                    InputStream in = getContentResolver().openInputStream(u);
                    FileOutputStream out = new FileOutputStream(new File(dir, name.replace("/", "_")));
                    byte[] buf = new byte[8192];
                    int n;
                    while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                    out.close();
                    in.close();
                    ok++;
                } catch (Exception e) {}
            }
            final int k = ok;
            runOnUiThread(() -> Toast.makeText(this, k + " sound(s) added", Toast.LENGTH_LONG).show());
        }).start();
    }
}
EOF
cat > src/com/my/sound/Ball.java <<'EOF'
package com.my.sound;

import android.app.*;
import android.content.*;
import android.graphics.PixelFormat;
import android.graphics.drawable.GradientDrawable;
import android.media.*;
import android.media.audiofx.LoudnessEnhancer;
import android.os.*;
import android.text.*;
import android.util.TypedValue;
import android.view.*;
import android.widget.*;
import java.io.*;
import java.net.*;
import org.json.*;
import java.util.*;

public class Ball extends Service {
    static class Snd { String name, url, id; File file; int synth = -1; }

    WindowManager wm;
    View ball, panel;
    SharedPreferences sp;
    MediaPlayer player;
    AudioTrack track;
    LoudnessEnhancer le;
    List<Snd> all = new ArrayList<>(), shown = new ArrayList<>();
    ArrayAdapter<Snd> adapter;
    EditText search;
    TextView status, tabMy, tabOn;
    boolean online = false;
    Handler h = new Handler(Looper.getMainLooper());
    int fg, bx = 0, by = 300;
    SharedPreferences.OnSharedPreferenceChangeListener lis;

    public IBinder onBind(Intent i) { return null; }

    int dp(int v) { return (int) (v * getResources().getDisplayMetrics().density); }
    int sw() { return getResources().getDisplayMetrics().widthPixels; }
    int sh() { return getResources().getDisplayMetrics().heightPixels; }
    boolean dark() { return sp.getBoolean("dark", true); }

    @Override
    public void onCreate() {
        super.onCreate();
        sp = getSharedPreferences("s", 0);
        NotificationManager nm = getSystemService(NotificationManager.class);
        nm.createNotificationChannel(new NotificationChannel("s", "Sound", NotificationManager.IMPORTANCE_LOW));
        startForeground(1, new Notification.Builder(this, "s")
                .setSmallIcon(android.R.drawable.ic_media_play)
                .setContentTitle("Funny Sound is running").build());
        wm = (WindowManager) getSystemService(WINDOW_SERVICE);
        lis = (p, k) -> {
            if (!sp.getBoolean("ball_on", true)) { stopSelf(); return; }
            if ("fav".equals(k)) return;
            removeAll();
            showBall();
        };
        sp.registerOnSharedPreferenceChangeListener(lis);
        showBall();
    }

    @Override
    public int onStartCommand(Intent i, int f, int id) { return START_STICKY; }

    WindowManager.LayoutParams lp(int w, int h, int flags) {
        WindowManager.LayoutParams p = new WindowManager.LayoutParams(w, h, 2038, flags, PixelFormat.TRANSLUCENT);
        p.gravity = Gravity.TOP | Gravity.LEFT;
        return p;
    }

    void showBall() {
        final int sizeDp = sp.getInt("size", 56);
        final int size = dp(sizeDp);
        TextView t = new TextView(this);
        t.setText("\uD83D\uDD0A");
        t.setTextSize(TypedValue.COMPLEX_UNIT_DIP, sizeDp * 0.5f);
        t.setGravity(Gravity.CENTER);
        GradientDrawable g = new GradientDrawable();
        g.setShape(GradientDrawable.OVAL);
        g.setColor(dark() ? 0xFF222222 : 0xFFFFFFFF);
        g.setStroke(dp(2), 0xFFFF9800);
        t.setBackground(g);
        t.setAlpha(sp.getInt("alpha", 80) / 100f);
        final WindowManager.LayoutParams p = lp(size, size, 8);
        p.x = bx; p.y = by;
        t.setOnTouchListener(new View.OnTouchListener() {
            float sx, sy; int ox, oy; boolean moved;
            public boolean onTouch(View v, MotionEvent e) {
                int a = e.getAction();
                if (a == MotionEvent.ACTION_DOWN) {
                    sx = e.getRawX(); sy = e.getRawY(); ox = p.x; oy = p.y; moved = false;
                } else if (a == MotionEvent.ACTION_MOVE) {
                    float dx = e.getRawX() - sx, dy = e.getRawY() - sy;
                    if (Math.abs(dx) + Math.abs(dy) > 20) moved = true;
                    p.x = ox + (int) dx; p.y = oy + (int) dy;
                    wm.updateViewLayout(v, p);
                } else if (a == MotionEvent.ACTION_UP) {
                    if (!moved) { togglePanel(); }
                    else {
                        if (sp.getBoolean("snap", true)) {
                            p.x = (p.x + size / 2 < sw() / 2) ? 0 : sw() - size;
                            wm.updateViewLayout(v, p);
                        }
                        bx = p.x; by = p.y;
                    }
                }
                return true;
            }
        });
        ball = t;
        wm.addView(ball, p);
    }

    void removePanel() {
        if (panel != null) { try { wm.removeView(panel); } catch (Exception e) {} panel = null; }
    }

    void removeAll() {
        removePanel();
        if (ball != null) { try { wm.removeView(ball); } catch (Exception e) {} ball = null; }
    }

    TextView btn(String s, Runnable r) {
        TextView t = new TextView(this);
        t.setText(s); t.setTextSize(18); t.setTextColor(fg);
        t.setPadding(dp(12), dp(10), dp(12), dp(10));
        t.setOnClickListener(v -> r.run());
        return t;
    }

    void togglePanel() {
        if (panel != null) { removePanel(); return; }
        boolean d = dark();
        fg = d ? 0xFFFFFFFF : 0xFF111111;
        online = false;
        loadSounds();

        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        GradientDrawable bg = new GradientDrawable();
        bg.setCornerRadius(dp(16));
        bg.setColor(d ? 0xF2202020 : 0xF2FFFFFF);
        bg.setStroke(dp(2), 0xFFFF9800);
        box.setBackground(bg);
        box.setPadding(dp(8), dp(4), dp(8), dp(4));

        LinearLayout head = new LinearLayout(this);
        head.setGravity(Gravity.CENTER_VERTICAL);
        TextView title = new TextView(this);
        title.setText("\uD83D\uDD0A Funny Sound");
        title.setTextColor(fg); title.setTextSize(16);
        head.addView(title, new LinearLayout.LayoutParams(0, -2, 1));
        head.addView(btn("\u2699", () -> {
            Intent i = new Intent(this, Main.class);
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            startActivity(i);
            removePanel();
        }));
        head.addView(btn("\u2715", () -> removePanel()));
        box.addView(head);

        LinearLayout tabs = new LinearLayout(this);
        tabMy = btn("", () -> { online = false; refreshTabs(); filter(search.getText().toString()); });
        tabOn = btn("", () -> { online = true; refreshTabs(); shown.clear(); adapter.notifyDataSetChanged(); status.setText("Type a word and press Search"); });
        tabs.addView(tabMy, new LinearLayout.LayoutParams(0, -2, 1));
        tabs.addView(tabOn, new LinearLayout.LayoutParams(0, -2, 1));
        box.addView(tabs);

        LinearLayout srow = new LinearLayout(this);
        srow.setGravity(Gravity.CENTER_VERTICAL);
        search = new EditText(this);
        search.setHint("Search sound...");
        search.setSingleLine();
        search.setImeOptions(android.view.inputmethod.EditorInfo.IME_ACTION_SEARCH);
        search.setTextColor(fg);
        search.setHintTextColor(0xFF999999);
        search.setOnEditorActionListener((v, a, e) -> { onlineSearch(search.getText().toString().trim()); return true; });
        srow.addView(search, new LinearLayout.LayoutParams(0, -2, 1));
        srow.addView(btn("\uD83D\uDD0D Search", () -> onlineSearch(search.getText().toString().trim())));
        box.addView(srow);

        status = new TextView(this);
        status.setTextColor(0xFF999999); status.setTextSize(12);
        box.addView(status);

        ListView list = new ListView(this);
        adapter = new ArrayAdapter<Snd>(this, android.R.layout.simple_list_item_1, shown) {
            @Override
            public View getView(int i, View v, ViewGroup g) {
                TextView tv = (TextView) super.getView(i, v, g);
                Snd s = getItem(i);
                tv.setText((s.url == null && isFav(s) ? "\u2605 " : "") + s.name);
                tv.setTextColor(fg);
                return tv;
            }
        };
        list.setAdapter(adapter);
        list.setOnItemClickListener((a, v, i, id) -> {
            Snd s = shown.get(i);
            if (s.url != null) fetch(s, false); else play(s);
        });
        list.setOnItemLongClickListener((a, v, i, id) -> {
            Snd s = shown.get(i);
            if (s.url != null) fetch(s, true);
            else { toggleFav(s); filter(search.getText().toString()); }
            return true;
        });
        search.addTextChangedListener(new TextWatcher() {
            public void beforeTextChanged(CharSequence s, int a, int b, int c) {}
            public void afterTextChanged(Editable s) {}
            public void onTextChanged(CharSequence s, int a, int b, int c) { if (!online) filter(s.toString()); }
        });
        refreshTabs();
        filter("");
        box.addView(list, new LinearLayout.LayoutParams(-1, 0, 1));

        LinearLayout foot = new LinearLayout(this);
        foot.addView(btn("\u25A0 Stop", () -> stopSound()), new LinearLayout.LayoutParams(0, -2, 1));
        foot.addView(btn("Close app", () -> stopSelf()), new LinearLayout.LayoutParams(0, -2, 1));
        box.addView(foot);

        int w = (int) (sw() * 0.9f), hh = (int) (sh() * sp.getInt("panelH", 50) / 100f);
        WindowManager.LayoutParams p = lp(w, hh, 32);
        p.x = (sw() - w) / 2; p.y = dp(48);
        p.softInputMode = WindowManager.LayoutParams.SOFT_INPUT_ADJUST_PAN;
        panel = box;
        wm.addView(panel, p);
    }

    void refreshTabs() {
        tabMy.setText((online ? "" : "\u25CF ") + "\uD83D\uDCC1 My sounds");
        tabOn.setText((online ? "\u25CF " : "") + "\uD83C\uDF10 Online");
    }

    void say(String t) { if (panel != null && status != null) status.setText(t); }

    void onlineSearch(final String q) {
        if (q.isEmpty()) { say("Type something to search"); return; }
        online = true; refreshTabs();
        say("Searching...");
        new Thread(() -> {
            try {
                URL u = new URL("https://api.openverse.org/v1/audio/?page_size=20&q=" + URLEncoder.encode(q, "UTF-8"));
                HttpURLConnection c = (HttpURLConnection) u.openConnection();
                c.setConnectTimeout(15000); c.setReadTimeout(20000);
                c.setRequestProperty("User-Agent", "FunnySound/2.0");
                int code = c.getResponseCode();
                if (code == 429) { h.post(() -> say("Too many searches, wait a minute and try again")); return; }
                if (code != 200) { h.post(() -> say("Server error " + code)); return; }
                BufferedReader r = new BufferedReader(new InputStreamReader(c.getInputStream(), "UTF-8"));
                StringBuilder sb = new StringBuilder();
                String ln;
                while ((ln = r.readLine()) != null) sb.append(ln);
                r.close();
                JSONArray arr = new JSONObject(sb.toString()).getJSONArray("results");
                final List<Snd> res = new ArrayList<>();
                for (int i = 0; i < arr.length(); i++) {
                    JSONObject o = arr.getJSONObject(i);
                    String url = o.optString("url", "");
                    if (url.isEmpty() || url.equals("null")) continue;
                    Snd s = new Snd();
                    s.url = url;
                    s.id = o.optString("id", "x" + i);
                    int secs = o.optInt("duration", 0) / 1000;
                    s.name = o.optString("title", "sound") + (secs > 0 ? " (" + secs + "s)" : "");
                    res.add(s);
                }
                h.post(() -> {
                    if (panel == null || !online) return;
                    shown.clear(); shown.addAll(res);
                    adapter.notifyDataSetChanged();
                    say(res.isEmpty() ? "No results. Try another word (English works best)" :
                            res.size() + " results. Tap = play, long-press = save to My sounds");
                });
            } catch (Exception e) {
                h.post(() -> say("No internet or search failed"));
            }
        }).start();
    }

    void fetch(final Snd s, final boolean save) {
        say(save ? "Saving..." : "Loading sound...");
        new Thread(() -> {
            try {
                File dir = new File(getCacheDir(), "online");
                dir.mkdirs();
                String ext = ".mp3";
                String lu = s.url.toLowerCase();
                for (String e : new String[]{".ogg", ".wav", ".m4a", ".opus", ".aac", ".mp3"})
                    if (lu.contains(e)) { ext = e; break; }
                File f = new File(dir, s.id.replaceAll("[^A-Za-z0-9_-]", "_") + ext);
                if (!f.exists() || f.length() == 0) {
                    HttpURLConnection c = (HttpURLConnection) new URL(s.url).openConnection();
                    c.setConnectTimeout(15000); c.setReadTimeout(30000);
                    c.setRequestProperty("User-Agent", "FunnySound/2.0");
                    if (c.getResponseCode() != 200) throw new IOException("http");
                    File tmp = new File(dir, "tmp.part");
                    InputStream in = c.getInputStream();
                    FileOutputStream out = new FileOutputStream(tmp);
                    byte[] buf = new byte[8192];
                    int n;
                    while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                    out.close(); in.close();
                    tmp.renameTo(f);
                }
                final File fin = f;
                final String fext = ext;
                if (save) {
                    File sd = new File(getExternalFilesDir(null), "sounds");
                    sd.mkdirs();
                    String nm = s.name.replaceAll("[^\\p{L}\\p{N} _-]", "").trim();
                    if (nm.isEmpty()) nm = "online";
                    FileInputStream in = new FileInputStream(fin);
                    FileOutputStream out = new FileOutputStream(new File(sd, nm + fext));
                    byte[] buf = new byte[8192];
                    int n;
                    while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                    out.close(); in.close();
                    h.post(() -> say("Saved to My sounds \u2714"));
                } else {
                    h.post(() -> {
                        Snd t = new Snd();
                        t.name = s.name; t.file = fin;
                        say("Playing");
                        play(t);
                    });
                }
            } catch (Exception e) {
                h.post(() -> say("Could not load this sound, try another"));
            }
        }).start();
    }

    boolean isFav(Snd s) { return sp.getStringSet("fav", new HashSet<String>()).contains(s.name); }

    void toggleFav(Snd s) {
        Set<String> f = new HashSet<>(sp.getStringSet("fav", new HashSet<String>()));
        if (!f.remove(s.name)) f.add(s.name);
        sp.edit().putStringSet("fav", f).apply();
    }

    void loadSounds() {
        all.clear();
        File root = Environment.getExternalStorageDirectory();
        File d1 = new File(root, "Music/FunnySounds");
        d1.mkdirs();
        File d2 = new File(getExternalFilesDir(null), "sounds");
        d2.mkdirs();
        for (File dir : new File[]{d1, d2, new File(root, "Music"), new File(root, "Download")}) {
            File[] fs = dir.listFiles();
            if (fs == null) continue;
            for (File f : fs) {
                String n = f.getName(), l = n.toLowerCase();
                if (l.endsWith(".mp3") || l.endsWith(".wav") || l.endsWith(".ogg") || l.endsWith(".m4a")
                        || l.endsWith(".aac") || l.endsWith(".opus") || l.endsWith(".mp4")) {
                    Snd s = new Snd();
                    s.name = n.substring(0, n.lastIndexOf('.'));
                    s.file = f;
                    boolean dup = false;
                    for (Snd x : all) if (x.name.equals(s.name)) dup = true;
                    if (!dup) all.add(s);
                }
            }
        }
        String[] names = {"Airhorn (built-in)", "Boing (built-in)", "Sad trombone (built-in)", "Siren (built-in)"};
        for (int i = 0; i < names.length; i++) {
            Snd s = new Snd();
            s.name = names[i]; s.synth = i;
            all.add(s);
        }
    }

    void filter(String q) {
        shown.clear();
        for (Snd s : all) if (s.name.toLowerCase().contains(q.toLowerCase())) shown.add(s);
        Collections.sort(shown, (a, b) -> {
            int fa = isFav(a) ? 0 : 1, fb = isFav(b) ? 0 : 1;
            if (fa != fb) return fa - fb;
            return a.name.compareToIgnoreCase(b.name);
        });
        adapter.notifyDataSetChanged();
        say(shown.size() + " sounds on your phone");
    }

    AudioAttributes attrs() {
        return new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build();
    }

    void stopSound() {
        if (le != null) { try { le.release(); } catch (Exception e) {} le = null; }
        if (player != null) { try { player.release(); } catch (Exception e) {} player = null; }
        if (track != null) { try { track.release(); } catch (Exception e) {} track = null; }
    }

    void play(Snd s) {
        stopSound();
        AudioManager am = (AudioManager) getSystemService(AUDIO_SERVICE);
        if (sp.getBoolean("autospk", true)) am.setSpeakerphoneOn(true);
        if (sp.getBoolean("maxvol", false))
            am.setStreamVolume(AudioManager.STREAM_MUSIC, am.getStreamMaxVolume(AudioManager.STREAM_MUSIC), 0);
        float vol = sp.getInt("vol", 100) / 100f;
        try {
            if (s.file == null) { playSynth(s.synth, vol); return; }
            player = new MediaPlayer();
            player.setAudioAttributes(attrs());
            player.setDataSource(s.file.getAbsolutePath());
            player.prepare();
            player.setVolume(vol, vol);
            int b = sp.getInt("boost", 0);
            if (b > 0) {
                try {
                    le = new LoudnessEnhancer(player.getAudioSessionId());
                    le.setTargetGain(b * 300);
                    le.setEnabled(true);
                } catch (Exception e) {}
            }
            player.start();
        } catch (Exception e) {
            Toast.makeText(this, "Cannot play this file", Toast.LENGTH_SHORT).show();
        }
    }

    void playSynth(int id, float vol) {
        short[] pcm = gen(id);
        track = new AudioTrack.Builder().setAudioAttributes(attrs())
                .setAudioFormat(new AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(22050).setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build())
                .setBufferSizeInBytes(pcm.length * 2).setTransferMode(AudioTrack.MODE_STATIC).build();
        track.write(pcm, 0, pcm.length);
        track.setVolume(vol);
        track.play();
    }

    short[] gen(int id) {
        int sr = 22050;
        double dur = id == 0 ? 0.9 : id == 1 ? 0.7 : id == 2 ? 1.95 : 1.4;
        int n = (int) (dur * sr);
        short[] o = new short[n];
        double ph = 0;
        double[] nf = {392, 370, 349, 330}, nd = {0.35, 0.35, 0.35, 0.9};
        for (int i = 0; i < n; i++) {
            double t = (double) i / sr, v = 0;
            double env = Math.min(1, t * 60) * Math.min(1, (dur - t) * 12);
            if (id == 0) {
                for (double f : new double[]{440, 554, 659}) v += Math.signum(Math.sin(2 * Math.PI * f * t));
                v = v / 3 * 0.6;
            } else if (id == 1) {
                double f = 300 + 200 * Math.exp(-2 * t) + 120 * Math.sin(2 * Math.PI * 14 * t) * Math.exp(-3 * t);
                ph += 2 * Math.PI * f / sr;
                v = Math.sin(ph);
                env *= Math.exp(-2.5 * t);
            } else if (id == 2) {
                double s = 0; int k = 0;
                while (k < 3 && t >= s + nd[k]) { s += nd[k]; k++; }
                double lt = t - s;
                double f = nf[k] * (k == 3 ? 1 - 0.08 * (lt / 0.9) + 0.01 * Math.sin(2 * Math.PI * 6 * t) : 1);
                ph += 2 * Math.PI * f / sr;
                v = 0.6 * Math.sin(ph) + 0.25 * Math.sin(2 * ph) + 0.15 * Math.sin(3 * ph);
                env *= Math.min(1, lt * 40) * Math.min(1, (nd[k] - lt) * 40);
            } else {
                double f = 700 + 400 * Math.sin(2 * Math.PI * 1.3 * t);
                ph += 2 * Math.PI * f / sr;
                v = Math.sin(ph) * 0.6;
            }
            o[i] = (short) (v * env * 28000);
        }
        return o;
    }

    @Override
    public void onDestroy() {
        sp.unregisterOnSharedPreferenceChangeListener(lis);
        stopSound();
        removeAll();
        super.onDestroy();
    }
}
EOF
aapt2 link -o base.apk -I "$JAR" --manifest AndroidManifest.xml
javac --release 8 -classpath "$JAR" -d obj src/com/my/sound/*.java
d8 --min-api 26 --lib "$JAR" --output dex $(find obj -name '*.class')
(cd dex && zip -q ../base.apk classes.dex)
KEY="$HOME/soundboard.keystore"
[ -f "$KEY" ] || keytool -genkeypair -keystore "$KEY" -alias k -keyalg RSA -keysize 2048 -validity 10000 -storepass 123456 -keypass 123456 -dname "CN=Me"
apksigner sign --ks "$KEY" --ks-pass pass:123456 --key-pass pass:123456 --out FunnySound.apk base.apk
cp FunnySound.apk "$GITHUB_WORKSPACE/"
