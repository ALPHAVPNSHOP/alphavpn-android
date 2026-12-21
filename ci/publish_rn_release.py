#!/usr/bin/env python3
"""Публикует RN-сборку на сайт без бинарника ssh (paramiko).

Повторяет ci/publish_rn_release.sh: оба APK, sha256, version.json.
Нужен там, где нет openssh-client: в контейнерах агента, например.

    python3 ci/publish_rn_release.py alphavpn-rn-1012
    python3 ci/publish_rn_release.py alphavpn-rn-1012 --notes "заметка для себя" --optional

Заметка никогда не попадает в version.json: этот файл читают клиенты, и описание
внутренних правок в окне обновления видеть им незачем. Текст уходит в
/opt/alphavpn/backend/data/release-notes.md на сервере.
    python3 ci/publish_rn_release.py alphavpn-rn-1012 --dry-run
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import tempfile
import urllib.request

import paramiko

HOST = os.environ.get("AV_HOST", "root@179.253.146.15")
KEY = os.environ.get("AVKEY", "/workspace/.av-ssh/id_ed25519")
REPO = os.environ.get("AV_REPO", "ALPHAVPNSHOP/alphavpn-android")
DOWNLOAD_DIR = os.environ.get("AV_DOWNLOAD_DIR", "/opt/alphavpn/frontend/download")
NOTES_PATH = os.environ.get("AV_NOTES_PATH", "/opt/alphavpn/backend/data/release-notes.md")
VERSION_NAME = os.environ.get("VERSION_NAME", "")

VERSION_JSON_PY = r'''
import datetime, json, os
directory = os.environ["DIR"]
path = os.path.join(directory, "version.json")
data = json.load(open(path))
previous = data.get("version")
previous_code = data.get("versionCode")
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

print("   %s (код %s) -> %s (код %s)" % (previous, previous_code, data["version"], data["versionCode"]))
'''


def gh(*args: str) -> str:
    token = os.environ["GITHUB_TOKEN"]
    result = subprocess.run(
        ["gh", *args], capture_output=True, text=True, check=True,
        env={**os.environ, "GH_TOKEN": token},
    )
    return result.stdout


def shell(quote: str) -> str:
    return "'" + quote.replace("'", "'\"'\"'") + "'"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("tag")
    parser.add_argument("--version-name", default="",
                        help="как версия называется в фиде, например 4.9.13-rn; "
                             "должно совпадать с versionName внутри APK")
    parser.add_argument("--notes", default=os.environ.get("NOTES", ""),
                        help="заметка о релизе для себя; в version.json не попадает")
    parser.add_argument("--required", dest="required", action="store_true", default=True)
    parser.add_argument("--optional", dest="required", action="store_false")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    if args.version_name:
        globals()["VERSION_NAME"] = args.version_name

    global VERSION_NAME
    VERSION_NAME = VERSION_NAME.strip()
    if not VERSION_NAME:
        print("не задано имя версии: --version-name 4.9.13-rn (или VERSION_NAME=...)",
              file=sys.stderr)
        return 1

    code = args.tag.rsplit("-", 1)[-1]
    if not code.isdigit():
        print(f"в теге нет versionCode: {args.tag}", file=sys.stderr)
        return 1
    token = os.environ["GITHUB_TOKEN"]

    assets = gh("release", "view", args.tag, "--repo", REPO, "--json", "assets", "--jq", ".assets[].name").split()
    arm64 = next((a for a in assets if "arm64" in a and a.endswith(".apk")), None)
    arm32 = next((a for a in assets if "armv7" in a and a.endswith(".apk")), None)
    shafile = next((a for a in assets if a.endswith(".sha256")), None)
    if not (arm64 and arm32 and shafile):
        print(f"в {args.tag} нет обеих сборок", file=sys.stderr)
        return 1

    print(f"== release {args.tag} (versionCode {code})")
    with tempfile.TemporaryDirectory() as tmp:
        gh("release", "download", args.tag, "--repo", REPO, "--pattern", shafile, "--dir", tmp)
        sums = open(os.path.join(tmp, shafile), encoding="utf-8").read().splitlines()
    sha64 = next(line.split()[0] for line in sums if "arm64" in line)
    sha32 = next(line.split()[0] for line in sums if "armv7" in line or "armeabi-v7a" in line)
    print(f"   {arm64}  {sha64}")
    print(f"   {arm32}  {sha32}")

    if args.dry_run:
        print("== dry run: на сервер ничего не отправлено")
        return 0

    user, host = HOST.split("@", 1)
    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client.connect(host, username=user, key_filename=KEY, timeout=30)

    def run(command: str, stdin_text: str | None = None) -> str:
        _, stdout, stderr = client.exec_command(command, timeout=900)
        if stdin_text is not None:
            stdout.channel.sendall(stdin_text)
            stdout.channel.shutdown_write()
        out = stdout.read().decode()
        err = stderr.read().decode()
        status = stdout.channel.recv_exit_status()
        if status != 0:
            raise RuntimeError(f"{command}\n{err or out}")
        return out

    def fetch(asset: str, target: str) -> None:
        asset_id = gh(
            "api", f"repos/{REPO}/releases/tags/{args.tag}",
            "--jq", f'.assets[] | select(.name=="{asset}") | .id',
        ).strip()
        url = f"https://api.github.com/repos/{REPO}/releases/assets/{asset_id}"
        run(
            f"curl -sSL --retry 3 -H {shell('Authorization: Bearer ' + token)} "
            f"-H 'Accept: application/octet-stream' -o {DOWNLOAD_DIR}/{target}.new {shell(url)}"
        )

    def verify_and_swap(target: str, expected: str, backup: str) -> None:
        actual = run(f"sha256sum {DOWNLOAD_DIR}/{target}.new").split()[0]
        if actual != expected:
            run(f"rm -f {DOWNLOAD_DIR}/{target}.new")
            raise RuntimeError(f"контрольная сумма {target} не совпала: ждали {expected}, получили {actual}")
        run(
            f"cd {DOWNLOAD_DIR} && {{ cp -f {target} {shell(backup)} 2>/dev/null || true; }} && "
            f"mv -f {target}.new {target} && chmod 644 {target}"
        )
        print(f"   {target} обновлён")

    print("== download on the server")
    fetch(arm64, "alphavpn.apk")
    fetch(arm32, "alphavpn-armv7.apk")

    print("== verify checksums")
    verify_and_swap("alphavpn.apk", sha64, f"alphavpn-{VERSION_NAME}.previous.apk")
    verify_and_swap("alphavpn-armv7.apk", sha32, f"alphavpn-{VERSION_NAME}-armv7.previous.apk")

    print("== update version.json")
    env = " ".join([
        f"VERSION={shell(VERSION_NAME)}", f"CODE={shell(code)}",
        f"SHA64={shell(sha64)}", f"SHA32={shell(sha32)}",
        f"NOTES={shell(args.notes)}", f"NOTES_PATH={shell(NOTES_PATH)}",
        f"REQUIRED={'true' if args.required else 'false'}",
        f"DIR={shell(DOWNLOAD_DIR)}",
    ])
    print(run(f"env {env} python3 -", VERSION_JSON_PY).rstrip())

    print("== check the public URLs")
    for url in (
        "https://alphavpnshop.ru/download/version.json",
        "https://alphavpnshop.ru/download/alphavpn.apk",
        "https://alphavpnshop.ru/download/alphavpn-armv7.apk",
    ):
        with urllib.request.urlopen(urllib.request.Request(url, method="HEAD"), timeout=30) as response:
            print(f"   {response.status} {url}")
    with urllib.request.urlopen("https://alphavpnshop.ru/download/version.json", timeout=30) as response:
        data = json.load(response)
    print(f"   в эфире: {data['version']} код {data['versionCode']} arm64 {data['size']} armv7 {data.get('size32')}")

    client.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
