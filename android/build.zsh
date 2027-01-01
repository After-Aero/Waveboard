#!/bin/zsh -ef
set -o pipefail
cd "${0:A:h}"
umask 077
sdk=${1:-${ANDROID_HOME:-"$HOME/Library/Android/sdk"}}
bt="$sdk/build-tools/34.0.0"
api="$sdk/platforms/android-30/android.jar"
if [[ ! -f "$api" || ! -x "$bt/apksigner" ]]; then
    echo "Install Android SDK Platform 30 and Build Tools 34.0.0, then set ANDROID_HOME or pass the SDK directory." >&2
    exit 1
fi
JAVA_HOME=$(/usr/libexec/java_home -v 17)
export JAVA_HOME
export PATH="$JAVA_HOME/bin:$PATH"
out=$(mktemp -d "${TMPDIR:-/tmp}/waveboard-wake.XXXXXXXX")
trap 'rm -rf -- "$out"' EXIT
mkdir -p "$out/"{classes,dex,gen,tests}
javac --release 8 -d "$out/tests" src/WakeGate.java src/WifiPolicy.java tests/*.java
for t in WifiPolicyTest WakeGateTest; do java -ea -cp "$out/tests" local.waveboard.wake.$t; done
"$bt/aapt2" compile --dir res -o "$out/res.zip"
"$bt/aapt2" link -I "$api" -o "$out/unsigned.apk" --manifest AndroidManifest.xml --java "$out/gen" "$out/res.zip"
javac -source 8 -target 8 -bootclasspath "$bt/core-lambda-stubs.jar:$api" -d "$out/classes" src/*.java "$out/gen/local/waveboard/wake/R.java"
"$bt/d8" --min-api 30 --lib "$api" --output "$out/dex" "$out"/classes/local/waveboard/wake/*.class
(cd "$out/dex" && zip -q -0 ../unsigned.apk classes.dex)
"$bt/zipalign" -f 4 "$out/unsigned.apk" "$out/aligned.apk"
# Keep the private key and its password outside the working tree.
signingDir="${WAVEBOARD_SIGNING_DIR:-$HOME/Library/Application Support/Waveboard/Signing}"
if [[ "${signingDir:A}/" == "${PWD:h}/"* ]]; then
    echo "Choose a signing directory outside the Waveboard checkout." >&2
    exit 1
fi
mkdir -p "$signingDir"
key="$signingDir/wake-key.p12"
passwordFile="$signingDir/wake-signing.txt"
if [[ ! -e "$key" && ! -e "$passwordFile" ]]; then
    openssl rand -hex 32 > "$passwordFile"
    keytool -genkeypair -keystore "$key" -storetype PKCS12 -keyalg RSA -keysize 3072 -validity 3650 -alias wave -dname "CN=Waveboard Wake local build" -storepass:file "$passwordFile"
elif [[ ! -s "$key" || ! -s "$passwordFile" ]]; then
    echo "Missing signing key or password. Restore the matching files before building." >&2
    exit 1
fi
"$bt/apksigner" sign --ks "$key" --ks-pass "file:$passwordFile" --v4-signing-enabled false --out WaveboardWake.apk "$out/aligned.apk"
"$bt/apksigner" verify --verbose WaveboardWake.apk
"$bt/aapt2" dump permissions WaveboardWake.apk
