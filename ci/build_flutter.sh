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
for f in Api.kt GuestIdentity.kt CrashLog.kt XrayConfig.kt XrayCore.kt AlphaVpnService.kt QuestReminder.kt; do
  cp "$ROOT/app/src/main/java/com/alphavpn/app/$f" "$KOTLIN/$f"
done
cp "$ROOT/flutter_native/MainActivity.kt" "$KOTLIN/MainActivity.kt"
cp "$ROOT/flutter_native/NativeApi.kt" "$KOTLIN/NativeApi.kt"
cp "$ROOT/flutter_native/AutoConnectReceiver.kt" "$KOTLIN/AutoConnectReceiver.kt"
cp "$ROOT/flutter_native/TokenStore.kt" "$KOTLIN/TokenStore.kt"
cp "$ROOT/flutter_native/VpnTileService.kt" "$KOTLIN/VpnTileService.kt"
cp "$ROOT/flutter_native/VpnWidget.kt" "$KOTLIN/VpnWidget.kt"
cp "$ROOT/flutter_native/UpdateInstaller.kt" "$KOTLIN/UpdateInstaller.kt"
cp "$ROOT/flutter_native/SplitTunnel.kt" "$KOTLIN/SplitTunnel.kt"
cp "$ROOT/flutter_native/InstallResultReceiver.kt" "$KOTLIN/InstallResultReceiver.kt"
mkdir -p "$FLUTTER_DIR/android/app/libs"
cp "$ROOT/app/libs/hev-socks5-tunnel.aar" "$FLUTTER_DIR/android/app/libs/"
cp "$ROOT/app/libs/libv2ray.aar" "$FLUTTER_DIR/android/app/libs/"

python3 - "$FLUTTER_DIR/android/app/src/main/AndroidManifest.xml" "$FLUTTER_DIR/android/app" <<'PY'
import os, re, sys
from pathlib import Path
manifest = Path(sys.argv[1])
s = manifest.read_text()
for permission in (
    "android.permission.INTERNET",
    "android.permission.FOREGROUND_SERVICE",
    "android.permission.FOREGROUND_SERVICE_SYSTEM_EXEMPTED",
    "android.permission.POST_NOTIFICATIONS",
    "android.permission.RECEIVE_BOOT_COMPLETED",
    "android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS",
    "android.permission.REQUEST_INSTALL_PACKAGES",
):
    if permission not in s:
        s = s.replace("<application", f'<uses-permission android:name="{permission}" />\n    <application', 1)
if 'com.alphavpn.app.AlphaVpnService' not in s:
    s = s.replace('</application>', '''<service
            android:name="com.alphavpn.app.AlphaVpnService"
            android:exported="true"
            android:foregroundServiceType="systemExempted"
            android:permission="android.permission.BIND_VPN_SERVICE">
            <intent-filter><action android:name="android.net.VpnService" /></intent-filter>
        </service>
    </application>''')
if 'com.alphavpn.app.InstallResultReceiver' not in s:
    s = s.replace('</application>', '''<receiver
            android:name="com.alphavpn.app.InstallResultReceiver"
            android:exported="false">
            <intent-filter>
                <action android:name="com.alphavpn.app.INSTALL_RESULT" />
            </intent-filter>
        </receiver>
    </application>''')
if 'com.alphavpn.app.QuestReminderReceiver' not in s:
    s = s.replace('</application>', '''<receiver
            android:name="com.alphavpn.app.QuestReminderReceiver"
            android:exported="false" />
    </application>''')
if 'com.alphavpn.app.VpnWidget' not in s:
    s = s.replace('</application>', '''<receiver
            android:name="com.alphavpn.app.VpnWidget"
            android:exported="true">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE" />
                <action android:name="com.alphavpn.app.WIDGET_TOGGLE" />
                <action android:name="com.alphavpn.app.WIDGET_REFRESH" />
            </intent-filter>
            <meta-data
                android:name="android.appwidget.provider"
                android:resource="@xml/vpn_widget_info" />
        </receiver>
    </application>''')
if 'com.alphavpn.app.VpnTileService' not in s:
    s = s.replace('</application>', '''<service
            android:name="com.alphavpn.app.VpnTileService"
            android:exported="true"
            android:icon="@drawable/ic_stat_alphavpn"
            android:label="AlphaVPN"
            android:permission="android.permission.BIND_QUICK_SETTINGS_TILE">
            <intent-filter>
                <action android:name="android.service.quicksettings.action.QS_TILE" />
            </intent-filter>
        </service>
    </application>''')
if 'com.alphavpn.app.AutoConnectReceiver' not in s:
    s = s.replace('</application>', '''<receiver
            android:name="com.alphavpn.app.AutoConnectReceiver"
            android:exported="true"
            android:enabled="true">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED" />
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />
            </intent-filter>
        </receiver>
    </application>''')
app_label = "ALPHAVPN" if os.environ.get("ALPHAVPN_BUILD_MODE") == "release" else "ALPHAVPN TEST"
s = s.replace('android:label="app"', f'android:label="{app_label}"')
# Carry the project's custom AlphaVPN shield into the generated Flutter host.
icon_source = Path(os.environ["GITHUB_WORKSPACE"]) / "app/src/main/res/drawable/ic_launcher.xml"
icon_target = Path(sys.argv[2]) / "src/main/res/drawable/ic_launcher.xml"
if not icon_source.is_file():
    raise SystemExit("Custom AlphaVPN launcher icon is missing")
icon_target.parent.mkdir(parents=True, exist_ok=True)
icon_target.write_text(icon_source.read_text())
for widget_res, widget_dir in (("layout/widget_vpn.xml", "layout"), ("xml/vpn_widget_info.xml", "xml")):
    source = Path(os.environ["GITHUB_WORKSPACE"]) / "app/src/main/res" / widget_res
    if not source.is_file():
        raise SystemExit("Widget resource is missing: " + widget_res)
    target = Path(sys.argv[2]) / "src/main/res" / widget_dir / Path(widget_res).name
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(source.read_text())
status_icon_source = Path(os.environ["GITHUB_WORKSPACE"]) / "app/src/main/res/drawable/ic_stat_alphavpn.xml"
status_icon_target = Path(sys.argv[2]) / "src/main/res/drawable/ic_stat_alphavpn.xml"
if not status_icon_source.is_file():
    raise SystemExit("Notification status icon is missing")
status_icon_target.parent.mkdir(parents=True, exist_ok=True)
status_icon_target.write_text(status_icon_source.read_text())
s = s.replace('android:icon="@mipmap/ic_launcher"', 'android:icon="@drawable/ic_launcher"')
if 'android:icon="@drawable/ic_launcher"' not in s:
    s = s.replace("<application", '<application android:icon="@drawable/ic_launcher"', 1)

if 'android.permission.INTERNET' not in s:
    s = s.replace('<application', '<uses-permission android:name="android.permission.INTERNET" />\n    <application', 1)
if 'android:scheme="alphavpn"' not in s:
    s = s.replace('</activity>', '''<intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="alphavpn" android:host="email-verified" />
                <data android:scheme="alphavpn" android:host="add" />
            </intent-filter>
        </activity>''', 1)
elif 'android:host="add"' not in s:
    s = s.replace('<data android:scheme="alphavpn" android:host="email-verified" />',
                  '<data android:scheme="alphavpn" android:host="email-verified" />\n                <data android:scheme="alphavpn" android:host="add" />', 1)
if 'android:host="add"' in s and 'android:host="ref"' not in s:
    s = s.replace('<data android:scheme="alphavpn" android:host="add" />',
                  '<data android:scheme="alphavpn" android:host="add" />\n                <data android:scheme="alphavpn" android:host="ref" />', 1)
# Start.io publisher App ID. Keep automatic splash and return ads disabled;
# only the user-initiated Rewarded Video flow is used by the Flutter UI.
startio_ads = """<meta-data
            android:name="com.startapp.sdk.APPLICATION_ID"
            android:value="211383286" />
        <meta-data
            android:name="com.startapp.sdk.RETURN_ADS_ENABLED"
            android:value="false" />
        <provider
            android:name="com.startapp.flutter.sdk.StartAppFlutterHelper"
            android:authorities="com.startapp.flutter.sdk.${applicationId}"
            android:exported="false">
            <meta-data
                android:name="com.startapp.sdk.SPLASH_ADS_ENABLED"
                android:value="false" />
        </provider>"""
if "com.startapp.sdk.APPLICATION_ID" not in s:
    s = s.replace("</application>", startio_ads + "\n    </application>", 1)
manifest.write_text(s)

app_dir = Path(sys.argv[2])
gradle = next((p for p in (app_dir / "build.gradle.kts", app_dir / "build.gradle") if p.exists()), None)
if gradle is None:
    raise SystemExit("Android app Gradle file not found")
g = gradle.read_text()
kts = gradle.suffix == ".kts"
_vc = os.environ.get("ALPHAVPN_VERSION_CODE") or "19"
_vn = os.environ.get("ALPHAVPN_VERSION_NAME") or "3.5.0"

def add_dependency(text, dep):
    if re.search(r'(?m)^\s*dependencies\s*\{', text):
        return add_inside(text, "dependencies", dep)
    return text + "\ndependencies {\n    " + dep + "\n}\n"


def add_inside(text, block, addition):
    m = re.search(rf"(?m)^\s*{block}\s*\{{", text)
    if not m:
        raise SystemExit(f"Gradle block not found: {block}")
    pos = m.end()
    return text[:pos] + "\n" + addition + text[pos:]


# Start.io 5.5.2 requires compileSdk 36+. Do not change targetSdk/minSdk.
if kts:
    if re.search(r'(?m)^\s*compileSdk\s*=', g):
        g = re.sub(r'(?m)^(\s*)compileSdk\s*=.*$', r'\1compileSdk = 36', g, count=1)
    else:
        g = add_inside(g, "android", "compileSdk = 36")
else:
    if re.search(r'(?m)^\s*compileSdkVersion\s+', g):
        g = re.sub(r'(?m)^(\s*)compileSdkVersion\s+.*$', r'\1compileSdkVersion 36', g, count=1)
    else:
        g = add_inside(g, "android", "compileSdkVersion 36")
if kts:
    g = re.sub(r'namespace\s*=\s*"[^"]+"', 'namespace = "com.alphavpn.app"', g)
    g = re.sub(r'applicationId\s*=\s*"[^"]+"', 'applicationId = "com.alphavpn.app"', g)
    g = re.sub(r'versionCode\s*=\s*[^\n]+', 'versionCode = ' + _vc, g)
    g = re.sub(r'versionName\s*=\s*"[^"]+"', 'versionName = "' + _vn + '"', g)
    g = re.sub(r'minSdk\s*=\s*[^\n]+', 'minSdk = 29', g)
    g = add_inside(g, "defaultConfig", 'buildConfigField("String", "BASE_URL", "\\"https://alphavpnshop.ru\\"")\n        buildConfigField("boolean", "GUEST_TRIAL_ENABLED", "true")')
    if "applicationIdSuffix" not in g:
        g = add_inside(g, "debug", 'applicationIdSuffix = ".test"') if re.search(r'(?m)^\s*debug\s*\{', g) else add_inside(g, "buildTypes", 'debug { applicationIdSuffix = ".test" }')
    if not re.search(r'(?m)^\s*buildFeatures\s*\{', g):
        g = add_inside(g, "android", 'buildFeatures { buildConfig = true }')
    if 'fileTree(mapOf("dir" to "libs"' not in g:
        dep = 'implementation(fileTree(mapOf("dir" to "libs", "include" to listOf("*.aar"))))'
        if re.search(r'(?m)^\s*dependencies\s*\{', g):
            g = add_inside(g, "dependencies", dep)
        else:
            g += "\ndependencies {\n    " + dep + "\n}\n"
    if "com.startapp:inapp-sdk" not in g:
        g = add_dependency(g, 'implementation("com.startapp:inapp-sdk:5.5.2")')
    if "androidx.security:security-crypto" not in g:
        g = add_dependency(g, 'implementation("androidx.security:security-crypto:1.1.0-alpha06")')
else:
    g = re.sub(r'namespace\s+"[^"]+"|namespace\s*=\s*"[^"]+"', 'namespace "com.alphavpn.app"', g)
    g = re.sub(r'applicationId\s+"[^"]+"|applicationId\s*=\s*"[^"]+"', 'applicationId "com.alphavpn.app"', g)
    g = re.sub(r'versionCode\s+[^\n]+|versionCode\s*=\s*[^\n]+', 'versionCode ' + _vc, g)
    g = re.sub(r'versionName\s+"[^"]+"|versionName\s*=\s*"[^"]+"', 'versionName "' + _vn + '"', g)
    g = re.sub(r'minSdk\s+[^\n]+|minSdk\s*=\s*[^\n]+', 'minSdk 29', g)
    g = add_inside(g, "defaultConfig", 'buildConfigField "String", "BASE_URL", "\\"https://alphavpnshop.ru\\""\n        buildConfigField "boolean", "GUEST_TRIAL_ENABLED", "true"')
    if "applicationIdSuffix" not in g:
        g = add_inside(g, "buildTypes", 'debug { applicationIdSuffix ".test" }')
    if not re.search(r'(?m)^\s*buildFeatures\s*\{', g):
        g = add_inside(g, "android", 'buildFeatures { buildConfig true }')
    if 'fileTree(dir: "libs"' not in g:
        dep = 'implementation fileTree(dir: "libs", include: ["*.aar"])'
        if re.search(r'(?m)^\s*dependencies\s*\{', g):
            g = add_inside(g, "dependencies", dep)
        else:
            g += "\ndependencies {\n    " + dep + "\n}\n"
    if "com.startapp:inapp-sdk" not in g:
        g = add_dependency(g, "implementation 'com.startapp:inapp-sdk:5.5.2'")
    if "androidx.security:security-crypto" not in g:
        g = add_dependency(g, "implementation 'androidx.security:security-crypto:1.1.0-alpha06'")
# The AARs carry native libraries for every ABI, so --target-platform alone does not
# shrink the APK: the filter has to be applied to the app module as well.
_platform = os.environ.get("ALPHAVPN_TARGET_PLATFORM", "").strip()
_abi = {"android-arm64": "arm64-v8a", "android-arm": "armeabi-v7a", "android-x64": "x86_64"}.get(_platform, "")
if _abi:
    if kts:
        g = add_inside(g, "defaultConfig", f'ndk {{ abiFilters += listOf("{_abi}") }}')
    else:
        g = add_inside(g, "defaultConfig", f'ndk {{ abiFilters "{_abi}" }}')
    print(f"Restricted native libraries to {_abi}")

if os.environ.get("ALPHAVPN_RELEASE_SIGNING") == "true":
    if kts:
        signing = """
    signingConfigs {
        create("alphavpnRelease") {
            storeFile = file(System.getenv("RELEASE_KEYSTORE_PATH") ?: error("RELEASE_KEYSTORE_PATH is required"))
            storePassword = System.getenv("RELEASE_STORE_PASSWORD") ?: error("RELEASE_STORE_PASSWORD is required")
            keyAlias = System.getenv("RELEASE_KEY_ALIAS") ?: error("RELEASE_KEY_ALIAS is required")
            keyPassword = System.getenv("RELEASE_KEY_PASSWORD") ?: error("RELEASE_KEY_PASSWORD is required")
        }
    }
"""
        g = add_inside(g, "android", signing)
        pattern = r'(?ms)(^\s*(?:getByName\("release"\)|release)\s*\{)(.*?)(^\s*\})'
        def set_kts_release(m):
            body = re.sub(r'(?m)^\s*signingConfig\s*=.*\n?', '', m.group(2))
            return m.group(1) + body + '\n            signingConfig = signingConfigs.getByName("alphavpnRelease")\n' + m.group(3)
        g, count = re.subn(pattern, set_kts_release, g, count=1)
    else:
        signing = """
    signingConfigs {
        alphavpnRelease {
            storeFile file(System.getenv("RELEASE_KEYSTORE_PATH") ?: { throw new GradleException("RELEASE_KEYSTORE_PATH is required") }())
            storePassword System.getenv("RELEASE_STORE_PASSWORD") ?: { throw new GradleException("RELEASE_STORE_PASSWORD is required") }()
            keyAlias System.getenv("RELEASE_KEY_ALIAS") ?: { throw new GradleException("RELEASE_KEY_ALIAS is required") }()
            keyPassword System.getenv("RELEASE_KEY_PASSWORD") ?: { throw new GradleException("RELEASE_KEY_PASSWORD is required") }()
        }
    }
"""
        g = add_inside(g, "android", signing)
        pattern = r'(?ms)(^\s*release\s*\{)(.*?)(^\s*\})'
        def set_groovy_release(m):
            body = re.sub(r'(?m)^\s*signingConfig\s+.*\n?', '', m.group(2))
            return m.group(1) + body + '\n            signingConfig signingConfigs.alphavpnRelease\n' + m.group(3)
        g, count = re.subn(pattern, set_groovy_release, g, count=1)
    if count != 1:
        raise SystemExit("Could not locate generated release buildType; refusing an unverified signing setup")
    if "alphavpnRelease" not in g:
        raise SystemExit("Production signing config was not applied")
gradle.write_text(g)
print(f"Configured {gradle}")
PY

cd "$FLUTTER_DIR"
flutter pub get
# Start.io's Android library has its own compileSdk setting; align that module to 36.
python3 - <<'PY'
import json, re
from pathlib import Path
from urllib.parse import urlparse, unquote
config = Path(".dart_tool/package_config.json").resolve()
data = json.loads(config.read_text())
pkg = next((p for p in data["packages"] if p["name"] == "startapp_sdk"), None)
if pkg is None:
    raise SystemExit("startapp_sdk package was not resolved")
root_uri = pkg["rootUri"]
parsed = urlparse(root_uri)
if parsed.scheme == "file":
    root = Path(unquote(parsed.path)).resolve()
else:
    root = (config.parent / unquote(root_uri)).resolve()
gradle = next((p for p in (root / "android/build.gradle", root / "android/build.gradle.kts") if p.is_file()), None)
if gradle is None:
    raise SystemExit(f"Start.io Android Gradle file not found under {root}")
content = gradle.read_text()
if re.search(r'(?m)^\s*compileSdkVersion\s+36\b|^\s*compileSdk\s*=\s*36\b', content):
    pass
elif re.search(r'(?m)^(\s*)compileSdkVersion\s+\d+\b', content):
    content = re.sub(r'(?m)^(\s*)compileSdkVersion\s+\d+\b', r'\g<1>compileSdkVersion 36', content, count=1)
elif re.search(r'(?m)^(\s*)compileSdk\s*=\s*\d+\b', content):
    content = re.sub(r'(?m)^(\s*)compileSdk\s*=\s*\d+\b', r'\g<1>compileSdk = 36', content, count=1)
else:
    raise SystemExit(f"Could not safely identify compileSdk in {gradle}")
gradle.write_text(content)
print(f"Configured Start.io compileSdk 36: {gradle}")
PY
flutter analyze --no-fatal-warnings --no-fatal-infos
if [[ "${ALPHAVPN_BUILD_MODE:-debug}" == "release" ]]; then
  if [[ "${ALPHAVPN_RELEASE_SIGNING:-false}" != "true" ]]; then
    [[ "${ALPHAVPN_ALLOW_DEBUG_RELEASE:-false}" == "true" ]] || { echo "Release builds require ALPHAVPN_RELEASE_SIGNING=true" >&2; exit 1; }
    echo "WARNING: release APK is signed with the debug key" >&2
  fi
  # One APK per architecture keeps the version code clean: ABI splits make Gradle
  # add +1000 per split, and then the published version code no longer matches the feed.
  PLATFORM_ARG=()
  if [[ -n "${ALPHAVPN_TARGET_PLATFORM:-}" ]]; then
    PLATFORM_ARG=(--target-platform "${ALPHAVPN_TARGET_PLATFORM}")
  fi
  # Flutter's Gradle plugin resets abiFilters to all three ABIs unless this flag is set,
  # which would keep the other architectures' libraries inside a single-ABI APK.
  if ! grep -q '^disable-abi-filtering=' android/gradle.properties 2>/dev/null; then
    echo 'disable-abi-filtering=true' >> android/gradle.properties
  fi
  flutter build apk --release --no-shrink "${PLATFORM_ARG[@]}" \
    --build-name="${ALPHAVPN_VERSION_NAME:-3.5.0}" \
    --build-number="${ALPHAVPN_VERSION_CODE:-19}"
else
  flutter build apk --debug \
    --build-name="${ALPHAVPN_VERSION_NAME:-3.5.0}" \
    --build-number="${ALPHAVPN_VERSION_CODE:-19}"
fi
