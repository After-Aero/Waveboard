package local.waveboard.wake;

import android.app.*;
import android.content.*;
import android.database.ContentObserver;
import android.net.*;
import android.os.*;
import android.provider.Settings;

public final class WakeService extends Service {
    private static final String CHANNEL = "reconnect";
    private static final String STOP = "local.waveboard.wake.STOP";
    static volatile boolean running;
    static volatile String status = "Stopped";
    private final Handler main = new Handler(Looper.getMainLooper());
    private final WakeGate gate = new WakeGate();
    private ConnectivityManager connections;
    private PowerManager power;
    private KeyguardManager keyguard;
    private NotificationManager notifications;
    private boolean registered;
    private boolean waitingForChange;
    private long dueAt;
    private int wakeCount, mismatches, requests;
    private final Runnable check = () -> {
        dueAt = 0;
        evaluate();
    };

    private final BroadcastReceiver screen = new BroadcastReceiver() {
        public void onReceive(Context c, Intent i) {
            if (Intent.ACTION_SCREEN_OFF.equals(i.getAction())) {
                gate.sleep(SystemClock.elapsedRealtime());
                main.removeCallbacks(check);
                dueAt = 0;
                return;
            }
            if (Intent.ACTION_SCREEN_ON.equals(i.getAction())) wakeCount++;
            gate.wake();
            settle();
        }
    };
    private final ConnectivityManager.NetworkCallback networks = new ConnectivityManager.NetworkCallback() {
        public void onAvailable(Network n) { settle(); }
        public void onCapabilitiesChanged(Network n, NetworkCapabilities caps) { plan(); }
        public void onLost(Network n) { plan(); }
        public void onLinkPropertiesChanged(Network n, LinkProperties lp) { plan(); }
    };
    private final ContentObserver observer = new ContentObserver(main) {
        public void onChange(boolean self) {
            if (!running) return;
            boolean on = ApprovedWifi.debugging(WakeService.this);
            gate.changed(on, power.isInteractive(), SystemClock.elapsedRealtime());
            if (on) waitingForChange = false;
            plan();
        }
    };

    private Notification notification(String text) {
        int flags = PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT;
        PendingIntent open = PendingIntent.getActivity(this, 1, new Intent(this,Setup.class), flags);
        Intent halt = new Intent(this, WakeService.class).setAction(STOP);
        PendingIntent stop = PendingIntent.getService(this, 2, halt, flags);
        return new Notification.Builder(this, CHANNEL).setSmallIcon(R.drawable.status)
            .setContentTitle("Waveboard Wake").setContentText(text)
            .setContentIntent(open).setOngoing(true).setOnlyAlertOnce(true)
            .addAction(new Notification.Action.Builder(null, "Stop", stop).build()).build();
    }
    private void update(String next) {
        if (next.equals(status)) return;
        status = next;
        notifications.notify(1,notification(next));
    }
    private void plan() { schedule(1600L); }
    private void settle() {
        gate.settle(SystemClock.elapsedRealtime());
        plan();
    }
    private void schedule(long delay) {
        if (delay <= 0 || !running || !power.isInteractive()) return;
        long when = SystemClock.uptimeMillis() + delay;
        // A stream of capabilities changes must not postpone an earlier check.
        if (dueAt != 0 && dueAt <= when) return;
        main.removeCallbacks(check);
        dueAt = when;
        main.postAtTime(check, when);
    }
    private void waitForMatch(ApprovedWifi now) {
        long delay = gate.nextCheck(SystemClock.elapsedRealtime());
        if (now == null) {
            update("Waiting for approved Wi-Fi");
        } else {
            mismatches++;
            boolean sameName = now.name.equals(ApprovedWifi.prefs(this).getString("name", null));
            if (!sameName) update("Paused on another network");
            else update(delay > 0 ? "Waiting for approved access point" : "Different access point");
        }
        schedule(delay);
    }
    private void evaluate() {
        if (!running || !power.isInteractive() || keyguard.isDeviceLocked()) return;
        if (!ApprovedWifi.allowedToWrite(this)) { update("Setup permission needed"); return; }
        ApprovedWifi network = ApprovedWifi.current(this);
        if (network == null || !network.matches(this)) { waitForMatch(network); return; }
        if (!ApprovedWifi.usbDebug(this)) { update("Debugging is off"); return; }
        boolean on = ApprovedWifi.debugging(this);
        if (on) {
            gate.changed(true,true,SystemClock.elapsedRealtime());
            update("Wireless debugging is on");
            return;
        }
        if (!gate.waiting()) {
            update(waitingForChange ? "Check Android’s network prompt" : "Ready for the next wake");
            return;
        }
        // Do not spend the one request per wake until both checks agree.
        ApprovedWifi fresh = ApprovedWifi.current(this);
        if (fresh == null || !fresh.matches(this)) { waitForMatch(fresh); return; }
        if (!gate.shouldRequest(power.isInteractive(), !keyguard.isDeviceLocked(),
                true, ApprovedWifi.usbDebug(this), ApprovedWifi.debugging(this))) return;
        try {
            requests++;
            waitingForChange = Settings.Global.putInt(getContentResolver(),ApprovedWifi.SETTING,1);
            update(waitingForChange ? "Requested wireless debugging" : "Android blocked the request");
        } catch (SecurityException ex) { update("Android blocked the request"); }
    }

    public int onStartCommand(Intent intent, int flags, int id) {
        if (intent != null && STOP.equals(intent.getAction())) {
            stopSelf(); return START_NOT_STICKY;
        }
        if (!ApprovedWifi.allowedToWrite(this) || !ApprovedWifi.prefs(this).contains("id") ||
            checkSelfPermission(android.Manifest.permission.ACCESS_FINE_LOCATION) != 0) {
            stopSelf(); return START_NOT_STICKY;
        }
        if (!registered) {
            notifications = getSystemService(NotificationManager.class);
            notifications.createNotificationChannel(new NotificationChannel(CHANNEL,
                "Wake reconnect", NotificationManager.IMPORTANCE_LOW));
            power = getSystemService(PowerManager.class);
            keyguard = getSystemService(KeyguardManager.class);
            connections = getSystemService(ConnectivityManager.class);
            status = "Checking approved Wi-Fi";
            startForeground(1, notification(status));
            running = true;
            IntentFilter f = new IntentFilter(Intent.ACTION_SCREEN_ON);
            f.addAction(Intent.ACTION_SCREEN_OFF);
            f.addAction(Intent.ACTION_USER_PRESENT);
            registerReceiver(screen,f);
            getContentResolver().registerContentObserver(Settings.Global.getUriFor(ApprovedWifi.SETTING),false,observer);
            NetworkRequest req = new NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_WIFI).build();
            connections.registerNetworkCallback(req, networks, main);
            registered = true;
            if (!power.isInteractive()) gate.sleep(SystemClock.elapsedRealtime());
        }
        if (intent != null) gate.retry();
        settle();
        return START_STICKY;
    }
    // Android service diagnostics intentionally contain no network identifiers.
    @Override protected void dump(java.io.FileDescriptor fd, java.io.PrintWriter out, String[] args) {
        out.println("Waveboard Wake: " + status);
        out.println("wakeCount=" + wakeCount + " mismatchedChecks=" + mismatches +
            " requests=" + requests + " pending=" + gate.waiting());
    }
    public void onDestroy() {
        running = false;
        status = "Stopped";
        main.removeCallbacksAndMessages(null);
        if (registered) {
            unregisterReceiver(screen);
            connections.unregisterNetworkCallback(networks);
            getContentResolver().unregisterContentObserver(observer);
            registered = false;
        }
        stopForeground(true);
        super.onDestroy();
    }
    public IBinder onBind(Intent intent) { return null; }
}
