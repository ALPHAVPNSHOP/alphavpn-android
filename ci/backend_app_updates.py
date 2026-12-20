# ===== AV-APP-UPDATES START =====
# Учёт установок приложения и адресная доставка обновлений.
#
# app_installs — кто установил: устройство, версия, аккаунт, последний запуск.
# app_rollouts — кому какой APK предлагать: список целей (install/аккаунт/hwid) или "all".
#
# Статический /download/version.json остаётся общим каналом. Адресная доставка его
# дополняет: устройство сначала смотрит rollout, и только если для него ничего нет —
# берёт общий манифест.
import hashlib as _avapp_hashlib
import json as _avapp_json
from datetime import datetime as _avapp_dt, timezone as _avapp_tz, timedelta as _avapp_td

from fastapi import Body, Depends

_AVAPP_DB = QUESTS_DB
_avapp_ready = False


async def _avapp_init() -> None:
    global _avapp_ready
    if _avapp_ready:
        return
    async with aiosqlite.connect(_AVAPP_DB) as db:
        await db.execute(
            """
            CREATE TABLE IF NOT EXISTS app_installs(
                install_hash TEXT PRIMARY KEY,
                version_code INTEGER NOT NULL DEFAULT 0,
                version_name TEXT NOT NULL DEFAULT '',
                abi TEXT NOT NULL DEFAULT '',
                model TEXT NOT NULL DEFAULT '',
                os TEXT NOT NULL DEFAULT '',
                account TEXT NOT NULL DEFAULT '',
                hwid TEXT NOT NULL DEFAULT '',
                first_seen TEXT NOT NULL,
                last_seen TEXT NOT NULL,
                launches INTEGER NOT NULL DEFAULT 1,
                last_rollout INTEGER NOT NULL DEFAULT 0,
                last_stage TEXT NOT NULL DEFAULT '',
                last_stage_at TEXT NOT NULL DEFAULT '',
                last_error TEXT NOT NULL DEFAULT ''
            )"""
        )
        await db.execute("CREATE INDEX IF NOT EXISTS app_installs_seen ON app_installs(last_seen)")
        for column in ("last_stage", "last_stage_at", "last_error"):
            try:
                await db.execute(
                    "ALTER TABLE app_installs ADD COLUMN %s TEXT NOT NULL DEFAULT ''" % column
                )
            except Exception:
                pass
        await db.execute(
            """
            CREATE TABLE IF NOT EXISTS app_rollouts(
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                version_code INTEGER NOT NULL,
                version_name TEXT NOT NULL DEFAULT '',
                url TEXT NOT NULL,
                url32 TEXT NOT NULL DEFAULT '',
                sha256 TEXT NOT NULL DEFAULT '',
                sha256_32 TEXT NOT NULL DEFAULT '',
                size INTEGER NOT NULL DEFAULT 0,
                size32 INTEGER NOT NULL DEFAULT 0,
                notes TEXT NOT NULL DEFAULT '',
                required INTEGER NOT NULL DEFAULT 0,
                targets TEXT NOT NULL DEFAULT '[]',
                active INTEGER NOT NULL DEFAULT 1,
                created_at TEXT NOT NULL,
                created_by TEXT NOT NULL DEFAULT ''
            )"""
        )
        await db.commit()
    _avapp_ready = True


def _avapp_hash(value: str) -> str:
    return _avapp_hashlib.sha256(value.encode("utf-8")).hexdigest()


def _avapp_now() -> str:
    return _avapp_dt.now(_avapp_tz.utc).isoformat(timespec="seconds")


def _avapp_targets(raw) -> list:
    try:
        value = _avapp_json.loads(raw or "[]")
    except Exception:
        return []
    return [str(item) for item in value] if isinstance(value, list) else []


def _avapp_manifest(row) -> dict:
    return {
        "available": True,
        "version": row["version_name"],
        "versionCode": int(row["version_code"]),
        "url": row["url"],
        "sha256": row["sha256"],
        "size": int(row["size"] or 0),
        "url32": row["url32"],
        "sha256_32": row["sha256_32"],
        "size32": int(row["size32"] or 0),
        "notes": row["notes"],
        "requiredUpdate": bool(row["required"]),
        "rollout": int(row["id"]),
    }


async def _avapp_rollout_for(install_hash: str, code: int):
    """Первый активный rollout новее [code], в цели которого попадает это устройство."""
    await _avapp_init()
    async with aiosqlite.connect(_AVAPP_DB) as db:
        db.row_factory = aiosqlite.Row
        rows = await db.execute_fetchall(
            "SELECT * FROM app_rollouts WHERE active=1 AND version_code>? "
            "ORDER BY version_code DESC, id DESC",
            (int(code),),
        )
        if not rows:
            return None
        account = hwid = ""
        if install_hash:
            cur = await db.execute(
                "SELECT account, hwid FROM app_installs WHERE install_hash=?", (install_hash,)
            )
            inst = await cur.fetchone()
            if inst:
                account = inst["account"] or ""
                hwid = inst["hwid"] or ""
    for row in rows:
        targets = _avapp_targets(row["targets"])
        hit = (
            "all" in targets
            or (install_hash and install_hash in targets)
            or (account and account.lower() in [t.lower() for t in targets])
            or (hwid and hwid in targets)
        )
        if hit:
            return row
    return None


@app.post("/api/app/install")
async def _avapp_install(request: Request):
    """Приложение сообщает о себе при каждом запуске: версия, устройство, аккаунт."""
    try:
        data = await request.json()
    except Exception:
        data = {}
    data = data or {}
    raw_id = str(data.get("install_id") or "").strip()
    if len(raw_id) < 8:
        raise HTTPException(400, "Нет идентификатора установки")

    install_hash = _avapp_hash(raw_id)
    try:
        code = int(data.get("version_code") or 0)
    except (TypeError, ValueError):
        code = 0
    version_name = str(data.get("version_name") or "")[:40]
    abi = str(data.get("abi") or "")[:24]
    model = str(data.get("model") or "")[:60]
    os_name = str(data.get("os") or "")[:40]
    account = str(data.get("account") or "").strip().lower()[:120]
    hwid = str(data.get("hwid") or "").strip()[:80]
    stage = str(data.get("stage") or "").strip()[:24]
    error = str(data.get("error") or "").strip()[:200]
    ts = _avapp_now()

    await _avapp_init()
    async with aiosqlite.connect(_AVAPP_DB) as db:
        await db.execute(
            """
            INSERT INTO app_installs(install_hash, version_code, version_name, abi, model, os,
                                     account, hwid, first_seen, last_seen, launches)
            VALUES(?,?,?,?,?,?,?,?,?,?,1)
            ON CONFLICT(install_hash) DO UPDATE SET
                version_code=excluded.version_code,
                version_name=excluded.version_name,
                abi=excluded.abi,
                model=CASE WHEN excluded.model<>'' THEN excluded.model ELSE app_installs.model END,
                os=CASE WHEN excluded.os<>'' THEN excluded.os ELSE app_installs.os END,
                account=CASE WHEN excluded.account<>'' THEN excluded.account ELSE app_installs.account END,
                hwid=CASE WHEN excluded.hwid<>'' THEN excluded.hwid ELSE app_installs.hwid END,
                last_seen=excluded.last_seen,
                launches=app_installs.launches+1
            """,
            (install_hash, code, version_name, abi, model, os_name, account, hwid, ts, ts),
        )
        await db.commit()

    rollout = await _avapp_rollout_for(install_hash, code)
    if rollout is not None:
        async with aiosqlite.connect(_AVAPP_DB) as db:
            await db.execute(
                "UPDATE app_installs SET last_rollout=? WHERE install_hash=?",
                (int(rollout["id"]), install_hash),
            )
            await db.commit()
        return {"ok": True, "update": _avapp_manifest(rollout)}
    return {"ok": True, "update": None}


@app.get("/api/app/update")
async def _avapp_update(install_id: str = "", code: int = 0, abi: str = ""):
    """Адресный манифест для конкретного устройства. Пусто — значит только общий канал."""
    if len(install_id) < 8:
        return {"available": False}
    install_hash = _avapp_hash(install_id)
    rollout = await _avapp_rollout_for(install_hash, int(code or 0))
    if rollout is None:
        return {"available": False}
    async with aiosqlite.connect(_AVAPP_DB) as db:
        await db.execute(
            "UPDATE app_installs SET last_rollout=? WHERE install_hash=?",
            (int(rollout["id"]), install_hash),
        )
        await db.commit()
    return _avapp_manifest(rollout)


@app.get("/api/admin/app/installs")
async def _avapp_admin_installs(days: int = 30, q: str = "", admin=Depends(_av_guard)):
    await _avapp_init()
    since = (
        (_avapp_dt.now(_avapp_tz.utc) - _avapp_td(days=days)).isoformat(timespec="seconds")
        if days > 0
        else "0000"
    )
    needle = (q or "").strip()
    where = "last_seen>=?"
    params = [since]
    if needle:
        where += " AND (model LIKE ? OR account LIKE ? OR install_hash LIKE ?)"
        like = "%" + needle + "%"
        params += [like, like, like]
    async with aiosqlite.connect(_AVAPP_DB) as db:
        db.row_factory = aiosqlite.Row
        rows = await db.execute_fetchall(
            "SELECT install_hash, version_code, version_name, abi, model, os, account,"
            " first_seen, last_seen, launches, last_rollout, last_stage, last_stage_at, last_error"
            " FROM app_installs"
            f" WHERE {where} ORDER BY last_seen DESC LIMIT 1000",
            tuple(params),
        )
        total = await db.execute_fetchall("SELECT COUNT(*) AS n FROM app_installs")
        week = await db.execute_fetchall(
            "SELECT COUNT(*) AS n FROM app_installs WHERE last_seen>=?",
            ((_avapp_dt.now(_avapp_tz.utc) - _avapp_td(days=7)).isoformat(timespec="seconds"),),
        )
        versions = await db.execute_fetchall(
            "SELECT version_name, version_code, COUNT(*) AS n FROM app_installs "
            "GROUP BY version_code, version_name ORDER BY version_code DESC"
        )
        rollouts = await db.execute_fetchall(
            "SELECT id, version_code, version_name FROM app_rollouts WHERE active=1"
        )
        accounts = await _avapp_accounts_without_report(db)
    active_codes = [int(r["version_code"]) for r in rollouts]
    installs = []
    for row in rows:
        item = dict(row)
        item["id"] = item["install_hash"][:10]
        item["pending"] = any(int(item["version_code"]) < c for c in active_codes)
        item["source"] = "app"
        installs.append(item)

    # Сборки до 4.1.x не присылают ни версию, ни идентификатор установки. Их видно
    # только по аккаунту: заказ, регистрация или диагностика. Показываем такие
    # аккаунты отдельными строками, чтобы не терять старых пользователей.
    reported = {str(i.get("account") or "").strip().lower() for i in installs}
    for row in accounts:
        email = str(row["email"] or "").strip().lower()
        if not email or email in reported:
            continue
        seen = str(row["seen"] or "")
        if days > 0 and seen and seen < since:
            continue
        if needle and needle.lower() not in email:
            continue
        installs.append({
            "install_hash": "account:" + email,
            "version_code": 0,
            "version_name": "",
            "abi": "",
            "model": "",
            "os": "",
            "account": email,
            "first_seen": seen,
            "last_seen": seen,
            "launches": 0,
            "last_rollout": None,
            "last_stage": None,
            "last_stage_at": None,
            "last_error": None,
            "pending": False,
            "source": "account",
            "id": email[:10],
        })
    installs.sort(key=lambda i: str(i.get("last_seen") or ""), reverse=True)
    return {
        "total": int(total[0]["n"]) if total else 0,
        "active7": int(week[0]["n"]) if week else 0,
        "accounts_no_report": sum(1 for i in installs if i["source"] == "account"),
        "versions": [dict(v) for v in versions],
        "installs": installs,
        "now": _avapp_now(),
    }


async def _avapp_accounts_without_report(db):
    """Аккаунты, которые пользуются приложением, но не присылали отчёт об установке."""
    return await db.execute_fetchall(
        "SELECT email, MAX(seen) AS seen FROM ("
        " SELECT lower(email) AS email, created_at AS seen FROM orders"
        "  WHERE email IS NOT NULL AND email<>''"
        " UNION ALL SELECT lower(email), created_at FROM users"
        "  WHERE email IS NOT NULL AND email<>''"
        " UNION ALL SELECT lower(email), strftime('%Y-%m-%dT%H:%M:%SZ', ts, 'unixepoch')"
        "  FROM av_diagnostics WHERE email IS NOT NULL AND email<>''"
        ") GROUP BY email ORDER BY seen DESC LIMIT 1000"
    )


@app.get("/api/admin/app/manifest")
async def _avapp_admin_manifest(admin=Depends(_av_guard)):
    """Общий манифест сайта — чтобы заполнить форму доставки одним нажатием."""
    try:
        async with httpx.AsyncClient(timeout=10) as client:
            response = await client.get("https://alphavpnshop.ru/download/version.json")
            response.raise_for_status()
            return response.json()
    except Exception as exc:
        raise HTTPException(502, f"Манифест недоступен: {exc}")


@app.get("/api/admin/app/rollouts")
async def _avapp_admin_rollouts(admin=Depends(_av_guard)):
    await _avapp_init()
    async with aiosqlite.connect(_AVAPP_DB) as db:
        db.row_factory = aiosqlite.Row
        rows = await db.execute_fetchall("SELECT * FROM app_rollouts ORDER BY id DESC LIMIT 50")
    result = []
    for row in rows:
        item = dict(row)
        item["targets"] = _avapp_targets(item["targets"])
        item["targets_count"] = len(item["targets"])
        result.append(item)
    return {"rollouts": result}


@app.post("/api/admin/app/rollout")
async def _avapp_admin_rollout_create(
    request: Request, payload: dict = Body(...), admin=Depends(_av_guard)
):
    await _avapp_init()
    try:
        code = int(payload.get("version_code") or 0)
    except (TypeError, ValueError):
        code = 0
    url = str(payload.get("url") or "").strip()
    if code <= 0 or not url:
        raise HTTPException(400, "Нужны номер сборки и ссылка на APK")
    targets = [str(t).strip() for t in (payload.get("targets") or []) if str(t).strip()]
    if not targets:
        raise HTTPException(400, "Выберите устройства или режим «всем»")
    ts = _avapp_now()
    async with aiosqlite.connect(_AVAPP_DB) as db:
        cur = await db.execute(
            """
            INSERT INTO app_rollouts(version_code, version_name, url, url32, sha256, sha256_32,
                                     size, size32, notes, required, targets, active,
                                     created_at, created_by)
            VALUES(?,?,?,?,?,?,?,?,?,?,?,1,?,?)
            """,
            (
                code,
                str(payload.get("version_name") or "")[:40],
                url,
                str(payload.get("url32") or ""),
                str(payload.get("sha256") or ""),
                str(payload.get("sha256_32") or ""),
                int(payload.get("size") or 0),
                int(payload.get("size32") or 0),
                str(payload.get("notes") or "")[:500],
                1 if payload.get("required") else 0,
                _avapp_json.dumps(targets, ensure_ascii=False),
                ts,
                admin.get("username", ""),
            ),
        )
        rid = cur.lastrowid
        await db.commit()
    await _av_audit(
        admin.get("username", ""), "app_rollout", f"{code}: {len(targets)} целей", _av_ip(request)
    )
    return {"ok": True, "id": rid}


@app.post("/api/admin/app/rollout/{rid}/stop")
async def _avapp_admin_rollout_stop(rid: int, request: Request, admin=Depends(_av_guard)):
    await _avapp_init()
    async with aiosqlite.connect(_AVAPP_DB) as db:
        await db.execute("UPDATE app_rollouts SET active=0 WHERE id=?", (rid,))
        await db.commit()
    await _av_audit(admin.get("username", ""), "app_rollout_stop", str(rid), _av_ip(request))
    return {"ok": True}


# ===== AV-APP-UPDATES END =====
