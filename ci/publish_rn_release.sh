#!/usr/bin/env bash
# Публикует RN-сборку на сайт: оба APK (arm64 и armv7), sha256 и version.json.
# Приложение забирает обновление из version.json и ставит APK само.
#
#   ci/publish_rn_release.sh alphavpn-rn-1011
#   NOTES="заметка для себя" ci/publish_rn_release.sh alphavpn-rn-1011
#   (заметка не попадает в version.json, её читают только мы)
#   REQUIRED=false ci/publish_rn_release.sh alphavpn-rn-1011   # не форсировать обновление
#   DRY_RUN=1 ci/publish_rn_release.sh alphavpn-rn-1011        # только показать план
#
# Нужны GITHUB_TOKEN (релизы закрытые) и SSH-доступ к серверу.
set -euo pipefail

TAG="${1:?usage: publish_rn_release.sh <release-tag>}"
HOST="${AV_HOST:-root@179.253.146.15}"
KEY="${AVKEY:-/workspace/.av-ssh/id_ed25519}"
REPO="${AV_REPO:-ALPHAVPNSHOP/alphavpn-android}"
DOWNLOAD_DIR="${AV_DOWNLOAD_DIR:-/opt/alphavpn/frontend/download}"
VERSION_NAME="${VERSION_NAME:-4.0.0-rn}"
NOTES="${NOTES:-}"
NOTES_PATH="${NOTES_PATH:-/opt/alphavpn/backend/data/release-notes.md}"
REQUIRED="${REQUIRED:-true}"
DRY_RUN="${DRY_RUN:-0}"
SSH=(ssh -i "$KEY" -o StrictHostKeyChecking=no "$HOST")
: "${GITHUB_TOKEN:?GITHUB_TOKEN is required}"

CODE="${TAG##*-}"
case "$CODE" in ''|*[!0-9]*) echo "в теге нет versionCode: $TAG" >&2; exit 1 ;; esac

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "== release $TAG (versionCode $CODE)"
GH_TOKEN="$GITHUB_TOKEN" gh release view "$TAG" --repo "$REPO" --json assets \
  --jq '.assets[].name' > "$TMP/assets.txt"
ARM64="$(grep -m1 'arm64.*\.apk$' "$TMP/assets.txt" || true)"
ARM32="$(grep -m1 'armv7.*\.apk$' "$TMP/assets.txt" || true)"
SHAFILE="$(grep -m1 '\.sha256$' "$TMP/assets.txt" || true)"
[ -n "$ARM64" ] && [ -n "$ARM32" ] || { echo "в $TAG нет обеих сборок" >&2; exit 1; }

GH_TOKEN="$GITHUB_TOKEN" gh release download "$TAG" --repo "$REPO" \
  --pattern "$SHAFILE" --dir "$TMP" >/dev/null
SHA64="$(grep -E 'arm64' "$TMP/$SHAFILE" | awk '{print $1}')"
SHA32="$(grep -E 'armeabi-v7a|armv7' "$TMP/$SHAFILE" | awk '{print $1}')"
[ -n "$SHA64" ] && [ -n "$SHA32" ] || { echo "в $SHAFILE нет обеих сумм" >&2; exit 1; }
echo "   $ARM64  $SHA64"
echo "   $ARM32  $SHA32"

if [ "$DRY_RUN" = "1" ]; then
  echo "== dry run: на сервер ничего не отправлено"
  exit 0
fi

fetch() { # $1 asset name -> $2 файл на сервере
  local id
  id="$(GH_TOKEN="$GITHUB_TOKEN" gh api "repos/$REPO/releases/tags/$TAG" \
    --jq ".assets[] | select(.name==\"$1\") | .id")"
  "${SSH[@]}" "curl -sSL --retry 3 -H 'Authorization: Bearer $GITHUB_TOKEN' \
    -H 'Accept: application/octet-stream' -o '$DOWNLOAD_DIR/$2.new' \
    'https://api.github.com/repos/$REPO/releases/assets/$id'"
}

verify_and_swap() { # $1 файл на сервере, $2 ожидаемая сумма, $3 имя бэкапа
  local actual
  actual="$("${SSH[@]}" "sha256sum '$DOWNLOAD_DIR/$1.new'" | awk '{print $1}')"
  if [ "$actual" != "$2" ]; then
    "${SSH[@]}" "rm -f '$DOWNLOAD_DIR/$1.new'"
    echo "контрольная сумма $1 не совпала: ждали $2, получили $actual" >&2
    exit 1
  fi
  "${SSH[@]}" "cd '$DOWNLOAD_DIR' && { cp -f '$1' '$3' 2>/dev/null || true; } && \
    mv -f '$1.new' '$1' && chmod 644 '$1'"
  echo "   $1 обновлён"
}

echo "== download on the server"
fetch "$ARM64" alphavpn.apk
fetch "$ARM32" alphavpn-armv7.apk

echo "== verify checksums"
verify_and_swap alphavpn.apk "$SHA64" "alphavpn-${VERSION_NAME}.previous.apk"
verify_and_swap alphavpn-armv7.apk "$SHA32" "alphavpn-${VERSION_NAME}-armv7.previous.apk"

echo "== update version.json"
NOTES_SAFE="$(printf '%s' "$NOTES" | sed "s/'/'\\\\''/g")"
"${SSH[@]}" "VERSION='$VERSION_NAME' CODE='$CODE' SHA64='$SHA64' SHA32='$SHA32' \
  NOTES='$NOTES_SAFE' NOTES_PATH='$NOTES_PATH' REQUIRED='$REQUIRED' DIR='$DOWNLOAD_DIR' python3 -" <<'PY'
import datetime, json, os
directory = os.environ["DIR"]
path = os.path.join(directory, "version.json")
data = json.load(open(path))
previous = data.get("version")
data.update({
    "version": os.environ["VERSION"],
    "versionCode": int(os.environ["CODE"]),
    "releasedAt": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    "url": "https://alphavpnshop.ru/download/alphavpn.apk",
    "file": "alphavpn.apk",
    "size": os.path.getsize(os.path.join(directory, "alphavpn.apk")),
    "sha256": os.environ["SHA64"],
    "url32": "https://alphavpnshop.ru/download/alphavpn-armv7.apk",
    "file32": "alphavpn-armv7.apk",
    "size32": os.path.getsize(os.path.join(directory, "alphavpn-armv7.apk")),
    "sha256_32": os.environ["SHA32"],
    "requiredUpdate": os.environ["REQUIRED"].lower() == "true",
})
data.pop("notes", None)
json.dump(data, open(path, "w"), ensure_ascii=False, indent=2)
notes = os.environ.get("NOTES", "").strip()
if notes:
    with open(os.environ["NOTES_PATH"], "a", encoding="utf-8") as log:
        log.write("\n## %s (код %s) · %s\n%s\n" % (
            os.environ["VERSION"], os.environ["CODE"],
            datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC"), notes))
print("   %s (код %s) -> %s (код %s)" % (previous, data.get("versionCode"), data["version"], data["versionCode"]))
PY

echo "== check the public URLs"
for url in https://alphavpnshop.ru/download/version.json \
           https://alphavpnshop.ru/download/alphavpn.apk \
           https://alphavpnshop.ru/download/alphavpn-armv7.apk; do
  printf '   %s %s\n' "$(curl -s -o /dev/null -w '%{http_code}' "$url")" "$url"
done
curl -s https://alphavpnshop.ru/download/version.json | python3 -c \
  'import json,sys; d=json.load(sys.stdin); print("   в эфире:", d["version"], "код", d["versionCode"], "arm64", d["size"], "armv7", d.get("size32"))'
