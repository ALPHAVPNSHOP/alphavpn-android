#!/usr/bin/env python3
"""Полный гейт клиента. Пишет build/verify_report.json, печатает перечень провалов.

Каждая проверка добавляет пункт в failures[]. Проверка, которую нельзя выполнить
(нет тулчейна, нет отчёта, нет артефакта), считается проваленной — иначе гейт врёт.
"""
import json
import pathlib
import re
import subprocess
import sys
import time
import zipfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
REPORT = BUILD / "verify_report.json"

FAILURES = []
FACTS = {}
FEATURES_REQUIRED = []
FEATURES_DONE = []
STUB_RE = re.compile(
    r"\bTODO\b|\bFIXME\b|NotImplementedError|STUB_ONLY"
    r"|PlaceholderScreen|placeholder\s+screen|coming soon|не реализовано",
    re.IGNORECASE,
)


def fail(message):
    FAILURES.append(message)


def sh(cmd, cwd=None, timeout=300):
    try:
        return subprocess.run(
            cmd, cwd=str(cwd or ROOT), capture_output=True, text=True, timeout=timeout
        )
    except Exception as exc:  # noqa: BLE001 - гейт не должен падать от таймаута
        return subprocess.CompletedProcess(cmd, 1, "", str(exc))


def head_sha():
    return sh(["git", "rev-parse", "HEAD"]).stdout.strip()


def head_time():
    out = sh(["git", "show", "-s", "--format=%ct", "HEAD"]).stdout.strip()
    return int(out) if out.isdigit() else 0


def source_dirs():
    """Каталоги с продовыми исходниками, какие бывают в этом репозитории."""
    return [d for d in ("app/src/main", "rn_app/src", "flutter_ui/lib", "flutter_native") if (ROOT / d).is_dir()]


def main_source_files():
    exts = {".kt", ".java", ".dart", ".ts", ".tsx", ".js", ".xml"}
    files = []
    for rel in source_dirs():
        for path in (ROOT / rel).rglob("*"):
            if path.is_file() and path.suffix in exts and "test" not in path.parts:
                files.append(path)
    return files


# ---------------------------------------------------------------- 1. FEATURES
def load_features():
    path = ROOT / "FEATURES.yaml"
    if not path.is_file():
        fail("FEATURES.yaml отсутствует в корне репозитория")
        return []
    features, current = [], None
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if line.startswith("- id:"):
            if current:
                features.append(current)
            current = {"id": line[5:].strip(), "title": "", "required": True,
                       "status": "pending", "evidence": []}
        elif current is not None and line.startswith("title:"):
            current["title"] = line[6:].strip().strip('"')
        elif current is not None and line.startswith("required:"):
            current["required"] = line[9:].strip().lower() == "true"
        elif current is not None and line.startswith("status:"):
            current["status"] = line[7:].strip().strip('"')
        elif current is not None and line.startswith("evidence:"):
            value = line[9:].strip()
            if value in ("", "[]"):
                current["evidence"] = []
            else:
                current["evidence"] = [
                    item.strip().strip('"') for item in value.strip("[]").split(",") if item.strip()
                ]
    if current:
        features.append(current)
    return features


def check_features(features):
    if not features:
        return
    FACTS["features_total"] = len(features)
    missing_evidence, not_done = [], []
    for feature in features:
        if not feature["required"]:
            continue
        FEATURES_REQUIRED.append(feature["id"])
        if feature["status"] != "done":
            not_done.append(feature["id"])
            continue
        FEATURES_DONE.append(feature["id"])
        for evidence in feature["evidence"]:
            if not (ROOT / evidence).exists():
                missing_evidence.append("%s -> %s" % (feature["id"], evidence))
        if not feature["evidence"]:
            missing_evidence.append("%s -> evidence[] пуст" % feature["id"])
    FACTS["features_required"] = len(FEATURES_REQUIRED)
    FACTS["features_done"] = len(FEATURES_DONE)
    if not_done:
        fail("фичи не реализованы (%d из %d): %s"
             % (len(not_done), len(FEATURES_REQUIRED), ", ".join(not_done[:10])
                + (" ..." if len(not_done) > 10 else "")))
    if missing_evidence:
        fail("у готовых фич нет доказательств: " + ", ".join(missing_evidence[:5]))


# ---------------------------------------------------------------- 2. TESTS
def parse_junit():
    total = {"tests": 0, "failures": 0, "errors": 0, "skipped": 0, "reports": 0}
    patterns = ["build/test-results/**/*.xml", "app/build/test-results/**/*.xml",
                "rn_app/build/test-results/**/*.xml", "**/test-results/**/*.xml"]
    seen = set()
    for pattern in patterns:
        for path in ROOT.glob(pattern):
            if path in seen:
                continue
            seen.add(path)
            try:
                text = path.read_text(encoding="utf-8", errors="replace")
            except Exception:
                continue
            match = re.search(r"<testsuite\b[^>]*>", text)
            if not match:
                continue
            tag = match.group(0)
            total["reports"] += 1
            for key in ("tests", "failures", "errors", "skipped"):
                found = re.search(r'%s="(\d+)"' % key, tag)
                if found:
                    total[key] += int(found.group(1))
    return total


def check_tests():
    stats = parse_junit()
    FACTS["test_reports"] = stats["reports"]
    FACTS["tests"] = stats["tests"]
    if stats["reports"] == 0:
        fail("нет ни одного отчёта о тестах (build/test-results/**/*.xml) — тесты не исполнялись")
        return
    if stats["failures"] or stats["errors"]:
        fail("тесты падают: failures=%d errors=%d" % (stats["failures"], stats["errors"]))
    if stats["skipped"]:
        fail("есть пропущенные тесты: skipped=%d" % stats["skipped"])
    if stats["tests"] == 0:
        fail("отчёты есть, но тестов в них ноль")
    commit_time = head_time()
    stale = []
    for path in ROOT.glob("**/test-results/**/*.xml"):
        if path.stat().st_mtime < commit_time - 5:
            stale.append(str(path.relative_to(ROOT)))
    if stale:
        fail("отчёты старше HEAD: " + ", ".join(stale[:3]))


# ---------------------------------------------------------------- 3. ANTI-CHEAT
def check_anticheat():
    offenders = []
    for path in ROOT.rglob("*"):
        if not path.is_file():
            continue
        parts = set(path.parts)
        if "test" not in " ".join(parts).lower() and "androidTest" not in " ".join(parts):
            continue
        if path.suffix not in {".kt", ".java", ".dart", ".ts", ".tsx", ".js"}:
            continue
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except Exception:
            continue
        rel = str(path.relative_to(ROOT))
        if re.search(r"@Ignore|@Disabled|assumeTrue\s*\(\s*false", text):
            offenders.append(rel + " (отключённый тест)")
        if re.search(r"assertTrue\s*\(\s*true\s*\)|expect\s*\(\s*true\s*\)\s*\.toBe\s*\(\s*true\s*\)", text):
            offenders.append(rel + " (assertTrue(true))")
        for body in re.findall(r"fun\s+\w+\s*\(\s*\)\s*\{\s*\}", text):
            offenders.append(rel + " (пустое тело теста)")
    if offenders:
        fail("анти-чит: " + "; ".join(sorted(set(offenders))[:6]))


# ---------------------------------------------------------------- 4. COVERAGE
def check_coverage():
    candidates = list(ROOT.glob("**/reports/kover/report.xml")) + list(ROOT.glob("**/coverage/lcov.info"))
    if not candidates:
        fail("нет отчёта покрытия (Kover report.xml или lcov.info)")
        return
    path = candidates[0]
    percent = None
    try:
        if path.name == "report.xml":
            text = path.read_text(encoding="utf-8", errors="replace")
            found = re.search(r'counter type="LINE" missed="(\d+)" covered="(\d+)"', text)
            if found:
                missed, covered = int(found.group(1)), int(found.group(2))
                percent = 100.0 * covered / max(1, missed + covered)
        else:
            hit = total = 0
            for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
                if line.startswith("DA:"):
                    total += 1
                    if int(line.split(",")[2]) > 0:
                        hit += 1
            percent = 100.0 * hit / max(1, total)
    except Exception as exc:  # noqa: BLE001
        fail("не удалось разобрать отчёт покрытия: %s" % exc)
        return
    if percent is None:
        fail("в отчёте покрытия нет данных о строках")
        return
    FACTS["coverage_line"] = round(percent, 1)
    if percent < 60.0:
        fail("покрытие строк %.1f%% ниже порога 60%%" % percent)


# ---------------------------------------------------------------- 5. SCREENS
SCREEN_MIN = 20


def check_screens():
    nav_patterns = [r"composable\s*\(", r"NavHost", r"<Route\b", r"createNativeStackNavigator",
                    r"MaterialPageRoute", r"GoRoute\(", r"<Stack\.Screen\b", r"createStackNavigator"]
    files = set()
    for path in main_source_files():
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except Exception:
            continue
        if any(re.search(pattern, text) for pattern in nav_patterns):
            files.add(str(path.relative_to(ROOT)))
    screen_files = set()
    for path in main_source_files():
        name = path.name
        if re.search(r"Screen[A-Za-z]*\.(kt|java|dart|tsx|jsx|ts)$", name) or "screens" in path.parts:
            screen_files.add(str(path.relative_to(ROOT)))
    routes = files | screen_files
    FACTS["screen_files"] = len(routes)
    if len(routes) < SCREEN_MIN:
        fail("маршрутов экранов %d, нужно минимум %d" % (len(routes), SCREEN_MIN))
    banned = []
    for path in main_source_files():
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except Exception:
            continue
        if re.search(r"PlaceholderScreen|ComingSoon|Text\(\s*\"TODO\"\s*\)|Скоро", text):
            banned.append(str(path.relative_to(ROOT)))
    if banned:
        fail("экраны-заглушки: " + ", ".join(banned[:5]))


# ---------------------------------------------------------------- 6. APK
def find_artifacts():
    apks, aabs = [], []
    for path in ROOT.rglob("*"):
        if not path.is_file() or "build" not in path.parts and "dist" not in path.parts:
            continue
        if path.suffix == ".apk":
            apks.append(path)
        elif path.suffix == ".aab":
            aabs.append(path)
    return apks, aabs


def check_artifacts(apks, aabs):
    if not apks:
        fail("нет собранного APK")
    if not aabs:
        fail("нет собранного AAB")
    for apk in apks[:2]:
        try:
            with zipfile.ZipFile(apk) as archive:
                names = archive.namelist()
        except Exception as exc:  # noqa: BLE001
            fail("не удалось прочитать %s: %s" % (apk.name, exc))
            continue
        for abi in ("arm64-v8a", "armeabi-v7a"):
            native = [n for n in names if abi in n and n.endswith(".so")]
            if not native:
                fail("%s: нет нативных библиотек для %s" % (apk.name, abi))
        if not any("libxray" in n or "xray" in n.lower() for n in names):
            fail("%s: нет libxray" % apk.name)
        if not any("tun2socks" in n or "hev" in n.lower() for n in names):
            fail("%s: нет libtun2socks" % apk.name)
    FACTS["apk"] = [str(p.relative_to(ROOT)) for p in apks]
    FACTS["aab"] = [str(p.relative_to(ROOT)) for p in aabs]


def check_vpnservice_class(apks):
    dexdump = sh(["bash", "-lc", "command -v dexdump || true"]).stdout.strip()
    if not dexdump:
        fail("dexdump недоступен: нельзя подтвердить класс-наследник VpnService")
        return
    if not apks:
        return
    out = sh([dexdump, "-f", str(apks[0])], timeout=180).stdout
    if "VpnService" not in out and "AlphaVpnService" not in out:
        fail("%s: не найден класс-наследник VpnService" % apks[0].name)


# ---------------------------------------------------------------- 7. MANIFEST
def check_manifest():
    candidates = list(ROOT.glob("**/merged_manifests/**/AndroidManifest.xml"))
    if not candidates:
        candidates = [ROOT / "app/src/main/AndroidManifest.xml"]
    candidates = [p for p in candidates if p.is_file()]
    if not candidates:
        fail("манифест не найден")
        return
    text = candidates[0].read_text(encoding="utf-8", errors="replace")
    FACTS["manifest"] = str(candidates[0].relative_to(ROOT))
    checks = {
        "BIND_VPN_SERVICE": "android.permission.BIND_VPN_SERVICE",
        "intent-filter VpnService": "android.net.VpnService",
        "INTERNET": "android.permission.INTERNET",
        "POST_NOTIFICATIONS": "android.permission.POST_NOTIFICATIONS",
    }
    for label, needle in checks.items():
        if needle not in text:
            fail("манифест: нет %s" % label)
    if "foregroundServiceType" not in text:
        fail("манифест: нет foregroundServiceType у foreground-сервиса")


# ---------------------------------------------------------------- 8. STUBS
def check_stubs():
    hits = []
    for path in main_source_files():
        try:
            text = path.read_text(encoding="utf-8", errors="replace")
        except Exception:
            continue
        for match in STUB_RE.finditer(text):
            line = text[: match.start()].count("\n") + 1
            hits.append("%s:%d %s" % (path.relative_to(ROOT), line, match.group(0)))
    if hits:
        fail("заглушки в продовых исходниках (%d): %s"
             % (len(hits), "; ".join(hits[:5])))


# ---------------------------------------------------------------- 9-10. TIERS
def check_tier(name, path, description):
    if not path.is_file():
        fail("%s не подтверждён: нет %s (%s)" % (name, path.relative_to(ROOT), description))
        return
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:  # noqa: BLE001
        fail("%s: не разобран %s (%s)" % (name, path.name, exc))
        return
    FACTS[name.lower()] = data.get("status", "unknown")
    if not data.get("passed"):
        fail("%s: passed=false (%s)" % (name, data.get("reason", "причина не указана")))
    elif data.get("head") and data["head"] != head_sha():
        fail("%s: отчёт снят с другого коммита" % name)


def main():
    BUILD.mkdir(exist_ok=True)
    sha = head_sha()

    features = load_features()
    check_features(features)
    check_tests()
    check_anticheat()
    check_coverage()
    check_screens()
    apks, aabs = find_artifacts()
    check_artifacts(apks, aabs)
    check_vpnservice_class(apks)
    check_manifest()
    check_stubs()
    check_tier("Tier A", ROOT / "build" / "tier_a.json",
               "реальный туннель и негативный контроль по счётчику панели")
    check_tier("Tier B", ROOT / "build" / "tier_b.json",
               "CI-джоб e2e на эмуляторе")

    passed = not FAILURES
    report = {
        "head": sha,
        "generated_at": int(time.time()),
        "passed": passed,
        "failures": FAILURES,
        "facts": FACTS,
    }
    REPORT.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")

    print("verify.sh: %s" % ("PASSED" if passed else "FAILED"))
    if not passed:
        for item in FAILURES:
            print("  - %s" % item)
        print("\nОтчёт: %s" % REPORT.relative_to(ROOT))
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main())
