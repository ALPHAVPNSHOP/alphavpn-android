#!/usr/bin/env bash
# Быстрая проверка после каждой задачи. Цель — меньше 90 секунд.
# Проверяет только затронутые модули. Без release, R8, AAB, e2e.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

mkdir -p build
REPORT="build/check_report.json"
HEAD_SHA="$(git rev-parse HEAD 2>/dev/null || echo none)"
BASE_REF="${CHECK_BASE:-origin/HEAD}"

changed="$(git diff --name-only "$BASE_REF" 2>/dev/null)"
[ -z "$changed" ] && changed="$(git diff --name-only HEAD~1 2>/dev/null)"
[ -z "$changed" ] && changed="$(git ls-files)"

has() { printf '%s\n' "$changed" | grep -qE "$1"; }

results=()
failed=0
note() { results+=("$1"); }
fail() { results+=("$1"); failed=1; }

# --- Kotlin (app/) ---
if has '^app/'; then
  if [ -x ./gradlew ]; then
    if ./gradlew --daemon :app:compileDebugKotlin :app:testDebugUnitTest -q; then
      note "kotlin: ok"
    else
      fail "kotlin: compileDebugKotlin/testDebugUnitTest упали"
    fi
  else
    fail "kotlin: нет ./gradlew (запусти .openhands/setup.sh)"
  fi
fi

# --- Flutter (flutter_ui/) ---
if has '^flutter_ui/' || has '^flutter_native/'; then
  if command -v flutter >/dev/null 2>&1; then
    if (cd flutter_ui && flutter analyze --no-fatal-infos >/dev/null && flutter test >/dev/null); then
      note "flutter: ok"
    else
      fail "flutter: analyze или test упали"
    fi
  else
    fail "flutter: тулчейн не установлен (запусти .openhands/setup.sh)"
  fi
fi

# --- React Native (rn_app/) ---
if has '^rn_app/'; then
  if [ -d rn_app/node_modules ]; then
    if (cd rn_app && npx tsc --noEmit >/dev/null 2>&1); then
      note "rn: tsc ok"
    else
      fail "rn: tsc --noEmit упал"
    fi
    if [ -f rn_app/package.json ] && grep -q '"test"' rn_app/package.json; then
      if (cd rn_app && npx jest --silent >/dev/null 2>&1); then
        note "rn: jest ok"
      else
        fail "rn: jest упал"
      fi
    fi
  else
    fail "rn: нет node_modules (npm ci в rn_app)"
  fi
fi

# --- Detekt по изменённым файлам ---
kt_changed="$(printf '%s\n' "$changed" | grep -E '\.kt$' | head -40)"
if [ -n "$kt_changed" ] && [ -f config/detekt/detekt.yml ]; then
  if ./gradlew --daemon detekt -q --input $(printf '%s ' $kt_changed); then
    note "detekt: ok"
  else
    fail "detekt: замечания в изменённых файлах"
  fi
fi

[ ${#results[@]} -eq 0 ] && note "нечего проверять: изменения не затронули исходники"

{
  printf '{"head":"%s","passed":%s,"checks":[' "$HEAD_SHA" "$([ $failed -eq 0 ] && echo true || echo false)"
  first=1
  for item in "${results[@]}"; do
    [ $first -eq 0 ] && printf ','
    printf '"%s"' "$(printf '%s' "$item" | sed 's/"/\\"/g')"
    first=0
  done
  printf ']}\n'
} > "$REPORT"

if [ $failed -eq 0 ]; then
  echo "check.sh: OK ($REPORT)"
  exit 0
fi
echo "check.sh: ПРОВАЛ ($REPORT)"
printf '  - %s\n' "${results[@]}"
exit 1
