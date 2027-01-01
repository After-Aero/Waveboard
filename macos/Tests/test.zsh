#!/bin/zsh -ef
cd "${0:A:h:h}"
mkdir -p build/check
rm -f build/check/requested
cat > build/check/adb <<'BASH'
#!/bin/sh
case "$*" in
  'devices -l') printf 'List of devices attached\nNEW123 device usb:def model:Other_Tablet\nCABLED device usb:abc model:Setup_Tablet\n192.168.2.3:38912 device product:Android model:Example_Device\n';;
  '-s NEW123 shell getprop ro.serialno'|'-s 192.168.2.4:38823 shell getprop ro.serialno') echo NEW123;;
  '-s CABLED shell settings get global adb_wifi_enabled') echo 0;;
  '-s CABLED shell settings put global adb_wifi_enabled 1') touch "$(dirname "$0")/requested";;
  '-s NEW123 shell cmd adb is-wifi-supported') echo true;;
  '-s 192.168.2.4:38823 shell settings get global adb_wifi_enabled') echo 1;;
  'connect 192.168.2.4:38823') echo connected;;
  'mdns services') echo "adb-NEW123-test45 _adb-tls-connect._tcp 192.168.2.4:38823"; echo "adb-TEST123-abc123 _adb-tls-connect._tcp 192.168.2.3:38912";;
  '-s 192.168.2.3:38912 shell getprop ro.serialno') echo TEST123;;
  '-s 192.168.2.3:38912 shell settings get global adb_wifi_enabled') echo 1;;
  *) exit 1;;
esac
BASH
cat > build/check/scrcpy <<'BASH'
#!/bin/sh
[ "$*" = "-s 192.168.2.3:38912 --no-audio --no-video --no-window --no-power-on" ] || exit 1
echo '[server] INFO: Device: [Example] Android Example_Device (Android 11)'
echo 'INFO: Device clipboard copied'
exec /bin/sleep 8
BASH
chmod +x build/check/{adb,scrcpy}
sed "s|/usr/bin/dns-sd|/usr/bin/false|;s|/opt/homebrew/bin/adb|$PWD/build/check/adb|;s|/opt/homebrew/bin/scrcpy|$PWD/build/check/scrcpy|" Connection.swift > build/check/Connection.swift
cat Pairing.swift Tests/preview.txt > build/check/Pairing.swift
swiftc -swift-version 5 -module-cache-path "$PWD/.cache" build/check/Connection.swift build/check/Pairing.swift App.swift Sync.swift Tests/main.swift -o build/check/UITest
./build/check/UITest --simulate
