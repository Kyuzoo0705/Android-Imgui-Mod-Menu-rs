#!/usr/bin/env bash
# Packages the Rust .so into a minimal demo APK using only Android SDK tools.
set -euo pipefail

SO=${1:?usage: build-apk.sh <libmenu.so> [out.apk]}
ROOT=$(cd "$(dirname "$0")" && pwd)
OUT=$(realpath -m "${2:-$ROOT/../menu-demo.apk}")
SO=$(realpath "$SO")
SDK=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
[ -n "$SDK" ] || { echo "ANDROID_HOME/ANDROID_SDK_ROOT is not set" >&2; exit 1; }

BT=$(ls -d "$SDK"/build-tools/*/ | sort -V | tail -1)
BT=${BT%/}
JAR=$(ls -d "$SDK"/platforms/android-*/android.jar | sort -V | tail -1)
API=$(basename "$(dirname "$JAR")" | sed 's/^android-//')

cd "$ROOT"
rm -rf build
mkdir -p build/classes build/lib/arm64-v8a

javac -Xlint:-options -classpath "$JAR" -source 8 -target 8 \
    -d build/classes app/src/main/java/com/klarex/menudemo/MainActivity.java
jar cf build/classes.jar -C build/classes .
"$BT/d8" --lib "$JAR" --min-api 21 --output build build/classes.jar
cp "$SO" build/lib/arm64-v8a/libmenu.so

"$BT/aapt2" link -o build/base.apk --manifest AndroidManifest.xml -I "$JAR" \
    --min-sdk-version 21 --target-sdk-version "$API" \
    --version-code 1 --version-name 1.0
(cd build && zip -q base.apk classes.dex lib/arm64-v8a/libmenu.so)
"$BT/zipalign" -f 4 build/base.apk build/aligned.apk

[ -f build/debug.keystore ] || keytool -genkeypair -keystore build/debug.keystore \
    -storepass android -keypass android -alias androiddebugkey \
    -dname "CN=Android Debug,O=Android,C=US" -keyalg RSA -keysize 2048 -validity 10000

"$BT/apksigner" sign --ks build/debug.keystore --ks-pass pass:android \
    --key-pass pass:android --out "$OUT" build/aligned.apk
"$BT/apksigner" verify "$OUT"

echo "APK: $OUT ($(du -h "$OUT" | cut -f1))"
