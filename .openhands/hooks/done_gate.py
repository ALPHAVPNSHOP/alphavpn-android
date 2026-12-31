#!/usr/bin/env python3
"""Stop-hook: не даёт завершить ход, пока полный гейт не зелёный на текущем HEAD."""
import json
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
REPORT = ROOT / "build" / "verify_report.json"
STATE = ROOT / ".openhands" / "state" / "gate_strikes.json"
PLAN = ROOT / "IMPLEMENTATION_PLAN.md"
MAX_STRIKES = 3


def head():
    try:
        out = subprocess.run(
            ["git", "rev-parse", "HEAD"], cwd=str(ROOT),
            capture_output=True, text=True, timeout=20,
        )
        return out.stdout.strip()
    except Exception:
        return ""


def next_task():
    try:
        for line in PLAN.read_text(encoding="utf-8").splitlines():
            stripped = line.strip()
            if stripped.startswith("- [ ]"):
                return stripped[5:].strip()
    except Exception:
        pass
    return "не найден в IMPLEMENTATION_PLAN.md"


def deny(reason):
    print(json.dumps({"decision": "deny", "reason": reason}, ensure_ascii=False))
    sys.exit(2)


def main():
    try:
        sys.stdin.read()
    except Exception:
        pass

    current = head()
    failures = []
    passed = False

    try:
        report = json.loads(REPORT.read_text(encoding="utf-8"))
    except Exception:
        report = None

    if report is None:
        failures.append("build/verify_report.json отсутствует — scripts/verify.sh не запускался")
    else:
        if report.get("head") != current:
            failures.append(
                "отчёт гейта снят с другого коммита: отчёт %s, HEAD %s — перезапустить scripts/verify.sh"
                % (str(report.get("head"))[:12], current[:12])
            )
        if not report.get("passed"):
            listed = report.get("failures") or []
            if listed:
                failures.extend(str(item) for item in listed)
            else:
                failures.append("verify_report.passed=false без перечня")
        passed = report.get("head") == current and bool(report.get("passed")) and not failures

    if passed:
        try:
            STATE.parent.mkdir(parents=True, exist_ok=True)
            STATE.write_text(json.dumps({"head": current, "strikes": 0}), encoding="utf-8")
        except Exception:
            pass
        sys.exit(0)

    strikes = 1
    try:
        state = json.loads(STATE.read_text(encoding="utf-8"))
        if state.get("head") == current:
            strikes = int(state.get("strikes", 0)) + 1
    except Exception:
        pass
    try:
        STATE.parent.mkdir(parents=True, exist_ok=True)
        STATE.write_text(json.dumps({"head": current, "strikes": strikes}), encoding="utf-8")
    except Exception:
        pass

    if strikes >= MAX_STRIKES:
        print(json.dumps({
            "decision": "allow",
            "reason": "тупик: %d блокировки подряд без нового коммита на %s — передаю супервизору"
                      % (strikes, current[:12]),
        }, ensure_ascii=False))
        sys.exit(0)

    top = failures[:12]
    more = len(failures) - len(top)
    reason = "гейт не пройден (%d пункт(ов)).\n" % len(failures)
    reason += "\n".join("- " + item for item in top)
    if more > 0:
        reason += "\n- ... и ещё %d, см. build/verify_report.json" % more
    reason += "\n\nСледующая задача: " + next_task()
    deny(reason)


if __name__ == "__main__":
    main()
