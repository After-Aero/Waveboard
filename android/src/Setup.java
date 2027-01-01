package local.waveboard.wake;

import android.app.*;
import android.content.*;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.location.LocationManager;
import android.os.*;
import android.provider.Settings;
import android.view.*;
import android.widget.*;
import static android.Manifest.permission.*;

public final class Setup extends Activity {
    private final Handler ui = new Handler(Looper.getMainLooper());
    private LinearLayout body;
    private TextView state, detail, saved;
    private Button start, stop, forget;
    private final Runnable tick = new Runnable() {
        public void run() { refresh(); ui.postDelayed(this, 2200); }
    };

    private int dp(int value) { return Math.round(value * getResources().getDisplayMetrics().density); }
    private LinearLayout.LayoutParams row(int margin) {
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1,-2);
        p.topMargin = dp(margin); return p;
    }
    private TextView label(String value, int size, int margin, boolean bold) {
        TextView t = new TextView(this);
        t.setText(value); t.setTextColor(Color.BLACK); t.setTextSize(size);
        if (bold) t.setTypeface(Typeface.DEFAULT_BOLD);
        t.setLineSpacing(dp(2),1);
        body.addView(t,row(margin)); return t;
    }
    private Button button(String text, boolean primary, View.OnClickListener action) {
        Button b = new Button(this);
        b.setAllCaps(false);
        b.setText(text); b.setTextSize(17); b.setMinHeight(dp(54));
        b.setTextColor(primary?Color.WHITE:Color.BLACK);
        b.setTypeface(Typeface.DEFAULT_BOLD);
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(primary?Color.BLACK:Color.WHITE); bg.setStroke(dp(1),Color.BLACK); bg.setCornerRadius(dp(7));
        b.setBackground(bg); b.setOnClickListener(action);
        body.addView(b,row(14)); return b;
    }
    private void line() {
        View divider = new View(this); divider.setBackgroundColor(Color.BLACK);
        LinearLayout.LayoutParams p = row(24); p.height = dp(1);
        body.addView(divider,p);
    }

    public void onCreate(Bundle b) {
        super.onCreate(b);
        ScrollView scroll = new ScrollView(this);
        scroll.setBackgroundColor(Color.WHITE);
        body = new LinearLayout(this);
        body.setOrientation(LinearLayout.VERTICAL);
        int pad = Math.max(dp(24),(getResources().getDisplayMetrics().widthPixels-dp(510))/2);
        body.setPadding(pad,dp(34),pad,dp(36));
        scroll.addView(body,new ScrollView.LayoutParams(-1,-2));
        setContentView(scroll);
        label("Waveboard Wake",29,0,true);
        label("Let Wi-Fi sleep. Restore wireless debugging after you wake and unlock your device on one approved access point.",17,10,false);
        line();
        state = label("",21,20,true);
        saved = label("",16,6,false);
        detail = label("",16,10,false);
        start = button("Choose Wi-Fi",true,v->choose());
        stop = button("Stop wake reconnect",false,v->{
            stopService(new Intent(this, WakeService.class)); ui.postDelayed(this::refresh,200);
        });
        forget = button("Forget approved Wi-Fi",false,v->{
            stopService(new Intent(this, WakeService.class));
            ApprovedWifi.prefs(this).edit().clear().apply();
            ui.postDelayed(this::refresh,200);
        });
        line();
        label("Privacy and control",18,20,true);
        label("Android requires Location permission to read the Wi-Fi name and access point ID. This app checks them locally. It never requests coordinates, reads your clipboard, or accesses the internet.",15,8,false);
        label("Only approve a private network you trust. Wireless debugging lets authorized computers control this device. Stop prevents future requests. It leaves the current Android debugging setting unchanged.",15,10,false);
    }

    private boolean locationGranted() { return checkSelfPermission(ACCESS_FINE_LOCATION)==0; }
    private boolean locationOn() { return getSystemService(LocationManager.class).isLocationEnabled(); }
    private void refresh() {
        SharedPreferences p = ApprovedWifi.prefs(this);
        boolean active = WakeService.running, known = p.contains("id");
        state.setText(active ? WakeService.status : (known ? "Wake reconnect is off" : "Choose one trusted network"));
        saved.setVisibility(known?View.VISIBLE:View.GONE);
        if (known) saved.setText("Approved   " + new ApprovedWifi(p.getString("name",""),p.getString("id","")).display());
        boolean granted = ApprovedWifi.allowedToWrite(this);
        start.setVisibility(granted?View.VISIBLE:View.GONE);
        stop.setVisibility(active?View.VISIBLE:View.GONE);
        forget.setVisibility(known?View.VISIBLE:View.GONE);
        if (!granted) {
            detail.setText("Connect USB to your Mac to grant the secure settings permission. This lets Waveboard Wake request wireless debugging."); return;
        }
        if (!locationGranted()) {
            detail.setText("Allow Location while using the app to identify your Wi-Fi. You will confirm the network before anything starts.");
            start.setText("Identify this Wi-Fi"); return;
        }
        if (!locationOn()) {
            detail.setText("Android hides the Wi-Fi ID while Location is off. Reconnect will stay paused.");
            start.setText("Open Location settings"); return;
        }
        ApprovedWifi now = ApprovedWifi.current(this);
        if (now == null) {
            detail.setText("Waiting for a Wi-Fi connection with a readable access point ID.");
            start.setVisibility(View.GONE); return;
        }
        boolean same = now.matches(this);
        detail.setText(same ? (active ? "You can leave this app. A notification shows when wake reconnect is active." :
            "Reconnect only on the approved Wi-Fi.") : "Current Wi-Fi   " + now.display() +
            (known ? "\nThis access point is not approved." : "\nThe final digits identify this access point."));
        start.setText(same ? (active ? "Retry connection" : "Start wake reconnect") :
            (known ? "Replace approved Wi-Fi…" : "Approve this Wi-Fi…"));
    }

    private void activate(ApprovedWifi selected) {
        ApprovedWifi fresh = ApprovedWifi.current(this);
        if (fresh == null || !fresh.id.equals(selected.id) || !fresh.name.equals(selected.name)) {
            Toast.makeText(this,"Wi-Fi changed. Check the network and try again.",Toast.LENGTH_LONG).show();
            refresh(); return;
        }
        fresh.save(this);
        startForegroundService(new Intent(this, WakeService.class));
        ui.postDelayed(this::refresh,300);
    }
    private void choose() {
        if (!locationGranted()) {
            requestPermissions(new String[]{ACCESS_COARSE_LOCATION, ACCESS_FINE_LOCATION}, 1); return;
        }
        if (!locationOn()) {
            try { startActivity(new Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS)); }
            catch (ActivityNotFoundException e) { Toast.makeText(this,"Open Android Location settings.",Toast.LENGTH_LONG).show(); }
            return;
        }
        ApprovedWifi now = ApprovedWifi.current(this);
        if (now == null) { refresh(); return; }
        if (now.matches(this)) { activate(now); return; }
        new AlertDialog.Builder(this).setTitle("Approve this access point?")
            .setMessage(now.display()+"\n\nWake reconnect will run only here. Approving replaces any previous access point. Android still controls which computers can connect.")
            .setNegativeButton("Cancel",null).setPositiveButton("Approve and start",(d,w)->activate(now)).show();
    }
    public void onRequestPermissionsResult(int code,String[] permissions,int[] results) {
        super.onRequestPermissionsResult(code,permissions,results);
        refresh();
        if (code==1 && locationGranted() && locationOn()) choose();
    }
    protected void onResume() { super.onResume(); tick.run(); }
    protected void onPause() { ui.removeCallbacks(tick); super.onPause(); }
}
