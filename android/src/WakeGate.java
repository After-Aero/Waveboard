package local.waveboard.wake;

// Requests only on startup and after wake. No wake locks or power changes.
// A deliberate switch-off while awake suppresses future retries until re-enabled.
final class WakeGate {
    private boolean armed = true;
    private boolean pending = true;
    private boolean asleep;
    private boolean seenOn;
    private long offAt = -1;

    private long settleUntil;
    private static final long SETTLE_MS = 60_000L;

    // A band switch often keeps the same Android Network, so onAvailable alone
    // can miss it. Check only for a bounded time after a wake or Wi-Fi return.
    void settle(long now) { settleUntil = now + SETTLE_MS; }
    boolean waiting() { return !asleep && pending; }
    long nextCheck(long now) {
        if (!waiting() || now >= settleUntil) return 0L;
        long remaining = settleUntil - now;
        return Math.min(remaining, remaining >= 45_000L ? 2000L : 5000L);
    }

    void sleep(long now) {
        if (asleep) return;
        asleep = true;
        settleUntil = 0;
        pending = false;
        // Allow for Android sending the Wi-Fi loss notification before SCREEN_OFF.
        if (offAt >= 0 && now - offAt > 2500) armed = false;
    }

    void wake() {
        if (!asleep) return;
        asleep = false;
        pending = armed;
        offAt = -1;
        seenOn = false;
    }

    void changed(boolean enabled, boolean interactive, long now) {
        if (enabled) {
            armed = true;
            offAt = -1;
            seenOn = true;
            if (interactive && !asleep) pending = false;
        } else if (seenOn && !asleep && interactive && offAt < 0) {
            offAt = now;
        }
    }

    void retry() {
        armed = true;
        pending = true;
        offAt = -1;
    }

    boolean shouldRequest(boolean interactive, boolean unlocked, boolean connected,
                          boolean usbDebugOn, boolean wirelessOn) {
        if (!pending || asleep || !interactive || !unlocked || !connected || !usbDebugOn) return false;
        pending = false;
        return !wirelessOn;
    }
}
