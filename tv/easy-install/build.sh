#!/usr/bin/env bash
set -euo pipefail
src=$(cd "$(dirname "$0")" && pwd)
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
sdk=${ANDROID_HOME:?Android SDK required}
api="$sdk/platforms/android-35/android.jar"
bt=$(find "$sdk/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)
mkdir -p "$out/classes"
javac --release 8 -classpath "$api" -d "$out/classes" "$src"/*.java
"$bt/d8" --min-api 26 --lib "$api" --output "$out" "$out"/classes/org/androidtv/ssdsetup/*.class
"$bt/aapt" package -f -S "$src/res" -M "$src/AndroidManifest.xml" -I "$api" -F "$out/ui.apk"
(cd "$out" && zip -q ui.apk classes.dex)
"$bt/zipalign" -f 4 "$out/ui.apk" "$out/aligned.apk"
# A fresh key is sufficient for this temporary USB-only application.
keytool -genkeypair -alias installer -keyalg RSA -keystore "$out/key.p12" -storepass installer -keypass installer -dname CN=Installer -validity 3650 >/dev/null
"$bt/apksigner" sign --ks "$out/key.p12" --ks-pass pass:installer --out "$1" "$out/aligned.apk"
