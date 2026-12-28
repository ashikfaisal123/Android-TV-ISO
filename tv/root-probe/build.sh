#!/usr/bin/env bash
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
sdk=${ANDROID_HOME:?Android SDK required}
api="$sdk/platforms/android-35/android.jar"
bt=$(find "$sdk/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
mkdir -p "$out/classes"
javac --release 8 -classpath "$api" -d "$out/classes" "$src/RootProbeActivity.java"
"$bt/d8" --min-api 26 --lib "$api" --output "$out" "$out"/classes/local/minipc/rootprobe/*.class
"$bt/aapt" package -f -M "$src/AndroidManifest.xml" -I "$api" -F "$out/probe.apk"
(cd "$out" && zip -q probe.apk classes.dex)
"$bt/zipalign" -f 4 "$out/probe.apk" "$out/aligned.apk"
# This key is generated afresh for the disposable VM, not a release signer.
keytool -genkeypair -alias probe -keyalg RSA -keystore "$out/key.p12" -storepass testprobe -keypass testprobe -dname CN=DisposableRootProbe -validity 3650 >/dev/null
"$bt/apksigner" sign --ks "$out/key.p12" --ks-pass pass:testprobe --out "$1" "$out/aligned.apk"
"$bt/apksigner" verify "$1"
