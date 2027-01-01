# Waveboard for macOS

Follow the [setup guide](../README.md#get-started) for first use. The clipboard icon is in the menu bar. Click it to see connection status and the time of the last successful copy in this session.

| Indicator | Meaning |
| --- | --- |
| Green | Connected over Wi-Fi |
| Orange | Looking for the selected device |
| Gray | No device paired, waiting for Wi-Fi or paused |
| Red | Sync failed. Open the menu for details. |

## Controls

- **Pause Syncing** stops the current scrcpy session. **Resume Syncing** starts a new one. Pausing leaves the current Mac clipboard intact.
- **Reconnect** checks again for the selected device. Automatic reconnect and charging over USB leave the wireless debugging switch alone.
- **Pair This Device…** checks an authorized USB device. Pressing **Pair** can request wireless debugging over USB. Android controls network approval. Waveboard saves the device after verifying the Wi-Fi connection.
- Open the submenu named after your device to switch between saved sources. Pairing or selecting a device starts sync for that source.
- **Launch at Login** is off by default. A dash indicates that macOS requires approval in System Settings. Move the built app to a stable location such as your Applications folder before enabling this.
- **Quit Waveboard** ends the session. The shared ADB server and Android authorizations are managed separately.

## Troubleshooting

**No USB device appears.** Use a data cable, unlock the device and check the USB debugging prompt. Click **Refresh** in the pairing panel. Some devices also require enabling wireless debugging manually in Developer options.

**Waiting for Wi-Fi.** Keep both devices on the same trusted network. Guest isolation and blocked Bonjour or mDNS discovery can prevent reconnection. Allow local network access if macOS asks. Check Android's wireless debugging switch, then choose **Reconnect**. If the switch is off, enable it manually or use the cable and **Pair This Device…** again.

**Connected, but a passage is incomplete.** Try copying a fresh, short selection after the dot turns green. The [scrcpy 5.2 message writer](https://github.com/Genymobile/scrcpy/blob/v5.2/server/src/main/java/com/genymobile/scrcpy/control/DeviceMessageWriter.java) limits a transfer to 262,139 UTF-8 bytes. Split long passages and check the last line after pasting.

## Build and test

The Swift and AppKit app targets arm64 macOS 13 or later. It expects Homebrew's `adb` and `scrcpy` under `/opt/homebrew/bin`. From this folder, run the following in a logged-in macOS session.

```sh
./build.zsh
./Tests/test.zsh
```

The build produces an ad hoc signed `build/Waveboard.app`. The tests use simulated devices and transfer events, check discovery and pairing, and exercise the menu and reconnect behavior. They do not enable a login item or require a connected phone.
