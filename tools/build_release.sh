#!/usr/bin/env bash
# Buduje APK, program na Windows i paczke aktualizacji do katalogu build/.
# Uzycie: tools/build_release.sh <numer_wersji>
# Zmienne: GODOT, ANDROID_HOME, JAVA_HOME oraz KEYSTORE_FILE i KEYSTORE_PASSWORD (bez nich powstaje wersja testowa).
set -euo pipefail
cd "$(dirname "$0")/.."
BUILD="$1"
GODOT="${GODOT:-godot}"
REPO_URL="https://github.com/Olotosik/FiberGrid"
mkdir -p build
WORK="$(mktemp -d)"
cp export_presets.cfg data/version.json "$WORK/"
restore() { cp "$WORK/export_presets.cfg" export_presets.cfg; cp "$WORK/version.json" data/version.json; rm -rf "$WORK"; }
trap restore EXIT

printf '{"build": %d}\n' "$BUILD" > data/version.json
sed -i "s/^version\/code=.*/version\/code=$BUILD/" export_presets.cfg
APK="FiberGrid.apk"
if [ -z "${KEYSTORE_FILE:-}" ]; then
  APK="FiberGrid-test.apk"
  sed -i 's/^package\/unique_name=.*/package\/unique_name="pl.fibergrid.game.test"/; s/^package\/name=.*/package\/name="FiberGrid Test"/' export_presets.cfg
  KEYSTORE_FILE="$WORK/test.keystore"
  KEYSTORE_PASSWORD="fibergrid-test"
  keytool -genkeypair -keystore "$KEYSTORE_FILE" -storepass "$KEYSTORE_PASSWORD" -alias fibergrid \
    -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=FiberGrid Test" -storetype PKCS12
fi
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KEYSTORE_FILE"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="fibergrid"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$KEYSTORE_PASSWORD"

CONF="${XDG_CONFIG_HOME:-$HOME/.config}/godot"
mkdir -p "$CONF"
VER="$("$GODOT" --version | cut -d. -f1-2)"
cat > "$CONF/editor_settings-$VER.tres" <<EOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$JAVA_HOME"
export/android/android_sdk_path = "$ANDROID_HOME"
EOF

"$GODOT" --headless --path . --import
"$GODOT" --headless --path . --export-release "Android" "build/$APK"
"$GODOT" --headless --path . --export-pack "Android" "build/game.pck"
"$GODOT" --headless --path . --export-release "Windows" "build/FiberGrid.exe"
test -s build/FiberGrid.exe && test -s "build/$APK" && test -s build/game.pck

SHA="$(sha256sum build/game.pck | cut -d' ' -f1)"
SIZE="$(stat -c %s build/game.pck)"
MIN_APK="$(python3 -c 'import json;print(json.load(open("release.json"))["min_apk"])')"
cat > build/manifest.json <<EOF
{"build": $BUILD, "engine": "$VER", "min_apk": $MIN_APK, "apk_build": $BUILD,
 "pck_url": "$REPO_URL/releases/download/v$BUILD/game.pck", "sha256": "$SHA", "size": $SIZE}
EOF
cat build/manifest.json
