#!/usr/bin/env bash
# Тулчейн для песочницы: JDK 21, Android SDK, Flutter. Идемпотентно.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SDK="${ANDROID_SDK_ROOT:-$HOME/android-sdk}"
CMDLINE="$SDK/cmdline-tools/latest/bin/sdkmanager"

log() { printf '\n=== %s ===\n' "$1"; }

free_gb="$(df -BG --output=avail "$ROOT" 2>/dev/null | tail -1 | tr -dc '0-9')"
if [ -n "$free_gb" ] && [ "$free_gb" -lt 5 ]; then
  echo "Меньше 5 ГБ свободно (${free_gb} ГБ). Чистить кэши: docker system prune, ~/.gradle/caches."
  exit 1
fi

log "JDK 21"
if ! command -v java >/dev/null 2>&1; then
  sudo apt-get update -qq && sudo apt-get install -y -qq openjdk-21-jdk-headless unzip zip
fi
java -version 2>&1 | head -1

log "Android SDK"
mkdir -p "$SDK/cmdline-tools"
if [ ! -x "$CMDLINE" ]; then
  tmp="$(mktemp -d)"
  curl -fsSL -o "$tmp/cmdline.zip" https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip
  unzip -q "$tmp/cmdline.zip" -d "$tmp"
  rm -rf "$SDK/cmdline-tools/latest"
  mv "$tmp/cmdline-tools" "$SDK/cmdline-tools/latest"
  rm -rf "$tmp"
fi
export ANDROID_SDK_ROOT="$SDK"
export ANDROID_HOME="$SDK"
export PATH="$SDK/platform-tools:$SDK/cmdline-tools/latest/bin:$PATH"
yes | "$CMDLINE" --licenses >/dev/null 2>&1
"$CMDLINE" --install "platform-tools" "platforms;android-35" "build-tools;35.0.0" >/dev/null 2>&1
printf 'sdk.dir=%s\n' "$SDK" > local.properties

log "Flutter"
if ! command -v flutter >/dev/null 2>&1; then
  git clone --depth 1 -b stable https://github.com/flutter/flutter.git "$HOME/flutter" >/dev/null 2>&1
  export PATH="$HOME/flutter/bin:$PATH"
  flutter --version 2>&1 | head -1
fi

log "Gradle wrapper"
if [ ! -x ./gradlew ]; then
  GRADLE_VERSION="8.7"
  if [ ! -d "$HOME/gradle-$GRADLE_VERSION" ]; then
    curl -fsSL -o /tmp/gradle.zip "https://services.gradle.org/distributions/gradle-$GRADLE_VERSION-bin.zip"
    unzip -q /tmp/gradle.zip -d "$HOME"
    rm -f /tmp/gradle.zip
  fi
  "$HOME/gradle-$GRADLE_VERSION/bin/gradle" wrapper --gradle-version "$GRADLE_VERSION" >/dev/null
fi

log "Готово"
echo "ANDROID_SDK_ROOT=$SDK"
echo "Добавь в окружение: export PATH=\"$SDK/platform-tools:$SDK/cmdline-tools/latest/bin:\$PATH\""
