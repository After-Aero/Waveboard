<img src="docs/waveboard.png" width="96" height="96" align="right" alt="">

# Waveboard

Copy text on Android, then press **⌘V** on your Mac. Waveboard runs in the macOS menu bar and receives text over your local Wi-Fi. You can save several devices and choose one clipboard source at a time.

| App | When to use it |
| --- | --- |
| [Waveboard for macOS](macos/) | Start here. The Mac app handles pairing and clipboard transfers. |
| [Waveboard Wake for Android](android/) | Optional. If sleep turns off wireless debugging, this helper can request it again after unlock on one approved access point. |

## Before you connect

**Use your own Mac on a private network you trust.** Waveboard uses [Android Debug Bridge](https://developer.android.com/tools/adb) (ADB). Authorizing a computer gives it access to a device shell and the ability to install apps. This access extends beyond clipboard sharing.

While connected, text copied in **any** Android app can replace the Mac clipboard, including passwords and sign-in codes. Pause syncing before copying anything sensitive. Check what you are pasting, especially in a terminal.

## Get started

You need an Apple silicon Mac with macOS 13 or later, Xcode Command Line Tools, Homebrew, a USB data cable and an Android 11 or later device that supports wireless debugging. Device firmware and network settings can affect pairing.

1. Install the two Mac dependencies and build the app from this checkout.

   ```sh
   brew install --cask android-platform-tools
   brew install scrcpy
   ./macos/build.zsh
   open macos/build/Waveboard.app
   ```

2. Join the same trusted Wi-Fi on both devices. Turn on USB debugging in Android's developer options. Connect the cable, unlock Android and approve your own Mac.
3. Click the clipboard in the menu bar, choose **Pair This Device…**, select your device and click **Pair**. Check Android for a wireless debugging prompt. Approve only the intended private network.
4. Wait for the green dot, unplug the cable, then copy a short sentence on Android. Paste into a text editor on your Mac to check the connection.

If the light stays gray, see the [connection guide](macos/README.md#troubleshooting). Try the Mac app on its own before considering the Android helper.

## Scope and privacy

- Transfers are one way, from Android to macOS, and carry plain text. Images, files and reverse sync are unsupported.
- [scrcpy](https://github.com/Genymobile/scrcpy/blob/v5.2/doc/control.md#copy-paste) runs without video, audio or a mirror window. Waveboard has no cloud service or clipboard history. Other clipboard managers and operating system features can still retain or share copied text.
- The Mac stores the selected device and saved device names and serials in local preferences. The optional helper stores its approved network name and access point ID in private app preferences.
- **Pause Syncing** and **Quit Waveboard** stop transfers. Android keeps its debugging authorizations separately. To remove access, stop the optional helper, turn off wireless debugging, forget the paired computer and revoke USB debugging authorizations on Android as needed.
- The optional helper requires a broad Android permission. Read [what it can change and how to remove it](android/README.md) before granting access.

When reporting an issue, describe the menu status and steps to reproduce it. Keep clipboard contents, device serials, Wi-Fi names, access point IDs, pairing codes and raw logs out of public issues.
