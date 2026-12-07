#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
FLUTTER_DIR="$ROOT/flutter_ui"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

flutter create --platforms=android --org com.alphavpn --project-name app "$TMP/app"
mkdir -p "$FLUTTER_DIR/android"
cp -a "$TMP/app/android/." "$FLUTTER_DIR/android/"
KOTLIN="$FLUTTER_DIR/android/app/src/main/kotlin/com/alphavpn/app"
mkdir -p "$KOTLIN"
for f in Api.kt GuestIdentity.kt CrashLog.kt XrayConfig.kt XrayCore.kt AlphaVpnService.kt; do
  cp "$ROOT/app/src/main/java/com/alphavpn/app/$f" "$KOTLIN/$f"
done
cp "$ROOT/flutter_native/MainActivity.kt" "$KOTLIN/MainActivity.kt"
cp "$ROOT/flutter_native/NativeApi.kt" "$KOTLIN/NativeApi.kt"
mkdir -p "$FLUTTER_DIR/android/app/libs"
cp "$ROOT/app/libs/hev-socks5-tunnel.aar" "$FLUTTER_DIR/android/app/libs/"
cp "$ROOT/app/libs/libv2ray.aar" "$FLUTTER_DIR/android/app/libs/"

python3 - "$FLUTTER_DIR/android/app/src/main/AndroidManifest.xml" "$FLUTTER_DIR/android/app/build.gradle" <<'PY'
import sys
from pathlib import Path
manifest = Path(sys.argv[1])
s = manifest.read_text()
if 'com.alphavpn.app.AlphaVpnService' not in s:
    s = s.replace('</application>', '''<service
            android:name="com.alphavpn.app.AlphaVpnService"
            android:exported="false"
            android:permission="android.permission.BIND_VPN_SERVICE">
            <intent-filter><action android:name="android.net.VpnService" /></intent-filter>
        </service>
    </application>''')
s = s.replace('android:label="app"', 'android:label="ALPHAVPN TEST"')
manifest.write_text(s)

gradle = Path(sys.argv[2])
g = gradle.read_text()
g = g.replace('namespace "com.example.app"', 'namespace "com.alphavpn.app"')
g = g.replace('namespace = "com.example.app"', 'namespace = "com.alphavpn.app"')
g = g.replace('applicationId "com.example.app"', 'applicationId "com.alphavpn.app"')
g = g.replace('applicationId = "com.example.app"', 'applicationId = "com.alphavpn.app"')
g = g.replace('versionCode flutter.versionCode', 'versionCode 10').replace('versionCode = flutter.versionCode', 'versionCode = 10')
g = g.replace('versionName flutter.versionName', 'versionName "2.0.8"').replace('versionName = flutter.versionName', 'versionName = "2.0.8"')
g = g.replace('minSdk flutter.minSdkVersion', 'minSdk 29').replace('minSdk = flutter.minSdkVersion', 'minSdk = 29')
if 'applicationIdSuffix ".test"' not in g:
    g = g.replace('buildTypes {', 'buildTypes {\n        debug { applicationIdSuffix ".test" }', 1)
if 'buildConfigField "String", "BASE_URL"' not in g:
    g = g.replace('defaultConfig {', '''defaultConfig {
        buildConfigField "String", "BASE_URL", "\\"https://alphavpnshop.ru\\""
        buildConfigField "boolean", "GUEST_TRIAL_ENABLED", "true"''', 1)
if 'buildFeatures {' not in g:
    g = g.replace('\nflutter {', '\n    buildFeatures { buildConfig true }\n}\n\nflutter {', 1)
if 'fileTree(dir: "libs"' not in g:
    g = g.replace('dependencies {', 'dependencies {\n    implementation fileTree(dir: "libs", include: ["*.aar"])', 1)
gradle.write_text(g)
PY

cd "$FLUTTER_DIR"
flutter pub get
flutter analyze
flutter build apk --debug
