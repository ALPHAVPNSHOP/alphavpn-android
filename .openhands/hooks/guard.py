#!/usr/bin/env python3
"""Pre-tool-use: блокирует мутации боевой панели, разрушительные команды и правку обвязки."""
import hashlib
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
HARNESS_SHA = ROOT / ".openhands" / "harness.sha256"
PROD_HOST = "179.253.146.15"

HARNESS_PATHS = [
    ".openhands/hooks.json",
    ".openhands/hooks/done_gate.py",
    ".openhands/hooks/guard.py",
    ".openhands/hooks/seed_context.sh",
    "scripts/check.sh",
    "scripts/verify.sh",
    "scripts/gate.py",
]

MUTATING_HTTP = re.compile(
    r"(-X\s*(POST|PUT|PATCH|DELETE)\b)|(--request\s+(POST|PUT|PATCH|DELETE))"
    r"|(--data\b)|(--data-raw\b)|(-d\s+@)|(\bcurl\b[^|;]*\s-T\b)",
    re.IGNORECASE,
)
MUTATING_SERVER = re.compile(
    r"\b(docker\s+(restart|stop|kill|rm|down|up|compose\s+(up|down|restart))"
    r"|systemctl\s+(restart|stop|disable|mask)"
    r"|service\s+\S+\s+(restart|stop)"
    r"|rm\s+-|mv\s+/opt|truncate\s|tee\s+/opt|>\s*/opt)",
    re.IGNORECASE,
)
DESTRUCTIVE = re.compile(
    r"rm\s+(-[a-zA-Z]*\s+)*(-[a-zA-Z]*r[a-zA-Z]*f|-[a-zA-Z]*f[a-zA-Z]*r)[a-zA-Z]*\s+(--no-preserve-root\s+)?/(\s|$)"
    r"|mkfs\.\S+\s+/dev/"
    r"|dd\s+[^|;]*of=/dev/[sh]d",
    re.IGNORECASE,
)
FORCE_PUSH = re.compile(r"git\s+push\b[^|;]*(--force\b|--force-with-lease\b|\s-f\b)", re.IGNORECASE)


def deny(reason):
    print(json.dumps({"decision": "deny", "reason": reason}, ensure_ascii=False))
    sys.exit(2)


def collect_strings(node, out):
    if isinstance(node, str):
        out.append(node)
    elif isinstance(node, dict):
        for value in node.values():
            collect_strings(value, out)
    elif isinstance(node, list):
        for value in node:
            collect_strings(value, out)


def harness_digest():
    lines = []
    for rel in HARNESS_PATHS:
        path = ROOT / rel
        try:
            data = path.read_bytes()
        except Exception:
            continue
        lines.append("%s  %s" % (hashlib.sha256(data).hexdigest(), rel))
    return "\n".join(sorted(lines))


def main():
    raw = ""
    try:
        raw = sys.stdin.read()
    except Exception:
        pass

    blob = raw
    try:
        payload = json.loads(raw) if raw.strip() else {}
        parts = []
        collect_strings(payload, parts)
        blob = "\n".join(parts) if parts else raw
    except Exception:
        payload = {}

    if PROD_HOST in blob and MUTATING_HTTP.search(blob):
        deny("Боевая панель %s — только чтение. Мутирующий HTTP-запрос заблокирован. "
             "Для записи поднять тестовый инстанс в docker (BLOCKERS.md B4)." % PROD_HOST)

    if PROD_HOST in blob and MUTATING_SERVER.search(blob):
        deny("Боевая панель %s — только чтение. Изменяющая команда на сервере заблокирована. "
             "Сборки и деплой — не на этом хосте (DECISIONS.md Р2)." % PROD_HOST)

    if DESTRUCTIVE.search(blob):
        deny("Разрушительная команда (удаление корня или форматирование диска) заблокирована.")

    if FORCE_PUSH.search(blob):
        deny("git push --force заблокирован: история не переписывается (DECISIONS.md, 0.1).")

    touched = [rel for rel in HARNESS_PATHS if rel in blob]
    if touched and HARNESS_SHA.exists():
        try:
            recorded = HARNESS_SHA.read_text(encoding="utf-8").strip()
        except Exception:
            recorded = ""
        current = harness_digest().strip()
        if recorded and current and recorded != current:
            deny("Файлы обвязки изменены после фиксации хеша (%s). Правка обвязки после 0.7 "
                 "допустима только с записью в AMENDMENTS.md и обновлением "
                 ".openhands/harness.sha256." % ", ".join(touched[:3]))

    sys.exit(0)


if __name__ == "__main__":
    main()
