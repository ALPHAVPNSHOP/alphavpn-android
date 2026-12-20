#!/usr/bin/env python3
"""Выкладка блока AV-APP-UPDATES в backend/main.py и перезапуск бэкенда.

Блок живёт в main.py, потому что только этот файл примонтирован в контейнер.
Скрипт заменяет всё между маркерами, поэтому повторный запуск не дублирует код.
"""
from __future__ import annotations

import argparse
import sys
import time
from pathlib import Path

import paramiko

HOST = "179.253.146.15"
KEY = "/workspace/.av-ssh/id_ed25519"
REMOTE_MAIN = "/opt/alphavpn/backend/main.py"
REMOTE_BLOCK = "/tmp/av_app_updates_block.py"
START = "# ===== AV-APP-UPDATES START ====="
END = "# ===== AV-APP-UPDATES END ====="

LOCAL_BLOCK = Path(__file__).with_name("backend_app_updates.py")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--no-restart", action="store_true", help="только выложить файл")
    args = parser.parse_args()

    block = LOCAL_BLOCK.read_text(encoding="utf-8")
    if START not in block or END not in block:
        print("в блоке нет маркеров", file=sys.stderr)
        return 2
    compile(block, str(LOCAL_BLOCK), "exec")

    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client.connect(HOST, username="root", key_filename=KEY, timeout=30)
    try:
        sftp = client.open_sftp()
        with sftp.file(REMOTE_BLOCK, "w") as handle:
            handle.write(block)
        sftp.close()

        patch = f'''
import shutil, time
main = {REMOTE_MAIN!r}
block = open({REMOTE_BLOCK!r}, encoding="utf-8").read()
src = open(main, encoding="utf-8").read()
shutil.copy2(main, main + ".bak-appupdates-" + time.strftime("%Y%m%d-%H%M%S"))
i, j = src.find({START!r}), src.find({END!r})
if i >= 0 and j > i:
    out = src[:i] + block + src[j + len({END!r}):]
    mode = "заменён"
else:
    out = src.rstrip("\\n") + "\\n\\n" + block
    mode = "добавлен"
compile(out, main, "exec")
open(main, "w", encoding="utf-8").write(out)
print("блок", mode, "| строк в main.py:", out.count(chr(10)) + 1)
'''
        _, out, err = client.exec_command(f"python3 - <<'PY'\n{patch}\nPY", timeout=120)
        text = out.read().decode().strip()
        warnings = err.read().decode().strip()
        status = out.channel.recv_exit_status()
        print(text)
        if warnings:
            # Предупреждения компилятора бывают и от старого кода: они не повод падать.
            print("stderr:", warnings.splitlines()[0][:160], file=sys.stderr)
        if status != 0:
            print(warnings, file=sys.stderr)
            return 1

        if args.no_restart:
            return 0

        _, out, err = client.exec_command("docker restart alphavpn-backend", timeout=180)
        print(out.read().decode().strip())
        time.sleep(12)
        _, out, _ = client.exec_command(
            "docker logs --tail 25 alphavpn-backend 2>&1 | tail -25", timeout=60
        )
        print(out.read().decode().strip())
        _, out, _ = client.exec_command(
            "curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:8000/api/plans", timeout=60
        )
        code = out.read().decode().strip()
        print("health /api/plans:", code)
        return 0 if code == "200" else 1
    finally:
        client.close()


if __name__ == "__main__":
    raise SystemExit(main())
