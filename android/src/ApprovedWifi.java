package local.waveboard.wake;

import android.content.Context;
import android.content.SharedPreferences;
import android.net.wifi.WifiInfo;
import android.net.wifi.WifiManager;
import android.net.ConnectivityManager;
import android.net.Network;
import android.net.NetworkCapabilities;
import android.provider.Settings;
import java.util.Locale;

final class ApprovedWifi {
    static final String SETTING = "adb_wifi_enabled";
    static SharedPreferences prefs(Context context) {
        return context.getSharedPreferences("access_point", Context.MODE_PRIVATE);
    }
    static boolean debugging(Context c) {
        return Settings.Global.getInt(c.getContentResolver(), SETTING, 0) == 1;
    }
    static boolean usbDebug(Context c) {
        return Settings.Global.getInt(c.getContentResolver(), Settings.Global.ADB_ENABLED, 0) == 1;
    }
    static boolean allowedToWrite(Context c) {
        return c.checkSelfPermission("android.permission.WRITE_SECURE_SETTINGS") == 0;
    }
    static boolean wifiUp(Context c) {
        ConnectivityManager cm = c.getSystemService(ConnectivityManager.class);
        for (Network n: cm.getAllNetworks()) {
            NetworkCapabilities caps = cm.getNetworkCapabilities(n);
            if (caps != null && caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)
                 && caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_VPN)) return true;
        }
        return false;
    }

    final String name, id;
    ApprovedWifi(String name, String id) {
        this.name = name;
        this.id = id;
    }
    static ApprovedWifi current(Context context) {
        if (context.checkSelfPermission(android.Manifest.permission.ACCESS_FINE_LOCATION) != 0) return null;
        try {
            if (!wifiUp(context)) return null;
            WifiInfo info = context.getApplicationContext().getSystemService(WifiManager.class).getConnectionInfo();
            if (info == null) return null;
            String name = info.getSSID(), id = info.getBSSID();
            if (!WifiPolicy.valid(name, id)) return null;
            return new ApprovedWifi(name, id.toLowerCase(Locale.ROOT));
        } catch (SecurityException ex) { return null; }
    }
    boolean matches(Context c) {
        SharedPreferences p = prefs(c);
        return WifiPolicy.permitted(name,id,p.getString("name",null),p.getString("id",null));
    }
    void save(Context c) {
        prefs(c).edit().putString("name", name).putString("id", id).apply();
    }
    String display() {
        return name.replace("\"","") + "   ·   " + id.substring(12).toUpperCase(Locale.ROOT);
    }
}
