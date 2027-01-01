# Waveboard Wake

This optional Android helper is for devices that switch off wireless debugging during sleep. Try [Waveboard on the Mac](../README.md#get-started) first. If wireless debugging stays on and your clipboard reconnects, you can skip this app.

## What you are authorizing

**Review the code before granting access.** Android's [WRITE_SECURE_SETTINGS](https://developer.android.com/reference/android/Manifest.permission#WRITE_SECURE_SETTINGS) permission is powerful. It can change system settings beyond those needed for this app. The helper uses it in [WakeService.java](src/WakeService.java) to request one change, turning on `adb_wifi_enabled`. Wireless debugging gives authorized computers shell access to the device.

- The helper checks for an awake, unlocked device with USB debugging enabled. It compares both the Wi-Fi network name (SSID) and the access point ID (BSSID) with your one saved approval before requesting wireless debugging.
- These identifiers can be imitated. They are an extra filter on requests from this helper. Android manages network approval and computer authorization. The helper does not turn off debugging that is already on or block connections from other authorized computers.
- On Android 11, the app needs Location permission and the Location switch on to read those Wi-Fi identifiers. It stores them in private app preferences with backup disabled. It requests no coordinates, clipboard access, Internet permission or wake lock.
- A foreground notification provides a **Stop** action. The service listens for wake and network events. It checks for a delayed switch between Wi-Fi bands for up to one minute after wake or Wi-Fi return. It does not keep Wi-Fi awake.

## Build and install

Use a Mac with JDK 17, Android SDK Platform 30 and Android SDK Build Tools 34.0.0. The helper targets Android 11. Newer versions and vendor restrictions may change its behavior.

From this directory, run the build. It uses `ANDROID_HOME` or `~/Library/Android/sdk`. You can also pass the path to your SDK as the first argument.

```sh
./build.zsh
```

The script runs the Wi-Fi and wake tests, builds `WaveboardWake.apk`, signs it locally, verifies its signature and lists the requested permissions. It never installs an app or grants permissions on its own.

Your private signing key and password default to `~/Library/Application Support/Waveboard/Signing`. Keep both files private and back them up securely for updates. To use another private directory outside the checkout, set `WAVEBOARD_SIGNING_DIR`. Android requires the original key for an in-place update.

To install your own build, connect the intended device over an authorized USB cable. Replace `SERIAL` below with its USB serial from `adb devices -l`. Keep the device listing private. If installation fails, resolve that before granting any permission.

```sh
adb -s SERIAL install WaveboardWake.apk &&
  adb -s SERIAL shell pm grant local.waveboard.wake android.permission.WRITE_SECURE_SETTINGS
```

## Approve one access point

1. Join a private Wi-Fi network you trust. Keep USB debugging on. The cable can be removed after setup.
2. Open **Waveboard Wake**. Tap **Identify this Wi-Fi** and allow Location while using the app. Check the network and access point before choosing **Approve and start**.
3. Check Android for a separate wireless debugging prompt. Wait for the green dot on the Mac before copying. After a reboot, open the helper and tap **Start wake reconnect** if needed.
4. If the device freezes background apps, you may need to exclude just Waveboard Wake from that feature.

**Waiting for approved access point** means the device has joined another radio with the same network name. A mesh node, a different band or a replacement router can have a different BSSID. The helper waits for the saved match. Approving a new access point replaces the old one.

## Stop and remove

**Stop wake reconnect** stops future requests. **Forget approved Wi-Fi** also deletes the saved identifiers. Neither action changes the current Android wireless debugging switch or revokes the Mac's existing authorization.

To revoke the helper's permission or remove it, stop wake reconnect first, then use the corresponding command on an authorized USB connection.

```sh
adb -s SERIAL shell pm revoke local.waveboard.wake android.permission.WRITE_SECURE_SETTINGS
adb -s SERIAL uninstall local.waveboard.wake
```

To stop debugging access, use Android's Developer options to turn off wireless debugging and forget the paired computer. Review USB debugging authorizations separately.
