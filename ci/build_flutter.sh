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
app_label = "ALPHAVPN" if os.environ.get("ALPHAVPN_BUILD_MODE") == "release" else "ALPHAVPN TEST"
s = s.replace('android:label="app"', f'android:label="{app_label}"')
# Carry the project's custom AlphaVPN shield into the generated Flutter host.
icon_source = Path(os.environ["GITHUB_WORKSPACE"]) / "app/src/main/res/drawable/ic_launcher.xml"
icon_target = Path(sys.argv[2]) / "src/main/res/drawable/ic_launcher.xml"
if not icon_source.is_file():
    raise SystemExit("Custom AlphaVPN launcher icon is missing")
icon_target.parent.mkdir(parents=True, exist_ok=True)
icon_target.write_text(icon_source.read_text())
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
            </intent-filter>
        </activity>''', 1)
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

# Start.io 5.5.2 requires compileSdk 36+. This is a compile-time
# requirement only; targetSdk and minSdk remain unchanged.
if re.search(r'(?m)^\\s*compileSdk\\s*=', g):
    g = re.sub(r'(?m)^(\\s*)compileSdk\\s*=.*
def add_inside(text, block, addition):
    m = re.search(rf"(?m)^\s*{block}\s*\{{", text)
    if not m:
        raise SystemExit(f"Gradle block not found: {block}")
    pos = m.end()
    return text[:pos] + "\n" + addition + text[pos:]

if kts:
    g = re.sub(r'namespace\s*=\s*"[^"]+"', 'namespace = "com.alphavpn.app"', g)
    g = re.sub(r'applicationId\s*=\s*"[^"]+"', 'applicationId = "com.alphavpn.app"', g)
    g = re.sub(r'versionCode\s*=\s*[^\n]+', 'versionCode = 19', g)
    g = re.sub(r'versionName\s*=\s*"[^"]+"', 'versionName = "3.5.0"', g)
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
else:
    g = re.sub(r'namespace\s+"[^"]+"|namespace\s*=\s*"[^"]+"', 'namespace "com.alphavpn.app"', g)
    g = re.sub(r'applicationId\s+"[^"]+"|applicationId\s*=\s*"[^"]+"', 'applicationId "com.alphavpn.app"', g)
    g = re.sub(r'versionCode\s+[^\n]+|versionCode\s*=\s*[^\n]+', 'versionCode 19', g)
    g = re.sub(r'versionName\s+"[^"]+"|versionName\s*=\s*"[^"]+"', 'versionName "3.5.0"', g)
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
flutter analyze --no-fatal-infos
if [[ "${ALPHAVPN_BUILD_MODE:-debug}" == "release" ]]; then
  [[ "${ALPHAVPN_RELEASE_SIGNING:-false}" == "true" ]] || { echo "Release builds require ALPHAVPN_RELEASE_SIGNING=true" >&2; exit 1; }
  flutter build apk --release --no-shrink
else
  flutter build apk --debug
fi
, r'\\1compileSdk = 36', g, count=1)
elif re.search(r'(?m)^\\s*compileSdkVersion\\s+', g):
    g = re.sub(r'(?m)^(\\s*)compileSdkVersion\\s+.*
def add_inside(text, block, addition):
    m = re.search(rf"(?m)^\s*{block}\s*\{{", text)
    if not m:
        raise SystemExit(f"Gradle block not found: {block}")
    pos = m.end()
    return text[:pos] + "\n" + addition + text[pos:]

if kts:
    g = re.sub(r'namespace\s*=\s*"[^"]+"', 'namespace = "com.alphavpn.app"', g)
    g = re.sub(r'applicationId\s*=\s*"[^"]+"', 'applicationId = "com.alphavpn.app"', g)
    g = re.sub(r'versionCode\s*=\s*[^\n]+', 'versionCode = 19', g)
    g = re.sub(r'versionName\s*=\s*"[^"]+"', 'versionName = "3.5.0"', g)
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
else:
    g = re.sub(r'namespace\s+"[^"]+"|namespace\s*=\s*"[^"]+"', 'namespace "com.alphavpn.app"', g)
    g = re.sub(r'applicationId\s+"[^"]+"|applicationId\s*=\s*"[^"]+"', 'applicationId "com.alphavpn.app"', g)
    g = re.sub(r'versionCode\s+[^\n]+|versionCode\s*=\s*[^\n]+', 'versionCode 19', g)
    g = re.sub(r'versionName\s+"[^"]+"|versionName\s*=\s*"[^"]+"', 'versionName "3.5.0"', g)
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
flutter analyze --no-fatal-infos
if [[ "${ALPHAVPN_BUILD_MODE:-debug}" == "release" ]]; then
  [[ "${ALPHAVPN_RELEASE_SIGNING:-false}" == "true" ]] || { echo "Release builds require ALPHAVPN_RELEASE_SIGNING=true" >&2; exit 1; }
  flutter build apk --release --no-shrink
else
  flutter build apk --debug
fi
, r'\\1compileSdkVersion 36', g, count=1)
else:
    g = add_inside(g, "android", "compileSdk = 36" if kts else "compileSdkVersion 36")

def add_inside(text, block, addition):
    m = re.search(rf"(?m)^\s*{block}\s*\{{", text)
    if not m:
        raise SystemExit(f"Gradle block not found: {block}")
    pos = m.end()
    return text[:pos] + "\n" + addition + text[pos:]

if kts:
    g = re.sub(r'namespace\s*=\s*"[^"]+"', 'namespace = "com.alphavpn.app"', g)
    g = re.sub(r'applicationId\s*=\s*"[^"]+"', 'applicationId = "com.alphavpn.app"', g)
    g = re.sub(r'versionCode\s*=\s*[^\n]+', 'versionCode = 19', g)
    g = re.sub(r'versionName\s*=\s*"[^"]+"', 'versionName = "3.5.0"', g)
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
else:
    g = re.sub(r'namespace\s+"[^"]+"|namespace\s*=\s*"[^"]+"', 'namespace "com.alphavpn.app"', g)
    g = re.sub(r'applicationId\s+"[^"]+"|applicationId\s*=\s*"[^"]+"', 'applicationId "com.alphavpn.app"', g)
    g = re.sub(r'versionCode\s+[^\n]+|versionCode\s*=\s*[^\n]+', 'versionCode 19', g)
    g = re.sub(r'versionName\s+"[^"]+"|versionName\s*=\s*"[^"]+"', 'versionName "3.5.0"', g)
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
flutter analyze --no-fatal-infos
if [[ "${ALPHAVPN_BUILD_MODE:-debug}" == "release" ]]; then
  [[ "${ALPHAVPN_RELEASE_SIGNING:-false}" == "true" ]] || { echo "Release builds require ALPHAVPN_RELEASE_SIGNING=true" >&2; exit 1; }
  flutter build apk --release --no-shrink
else
  flutter build apk --debug
fi
