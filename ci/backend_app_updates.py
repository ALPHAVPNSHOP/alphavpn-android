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
                last_rollout INTEGER NOT NULL DEFAULT 0
            )"""
        )
        await db.execute("CREATE INDEX IF NOT EXISTS app_installs_seen ON app_installs(last_seen)")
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
            " first_seen, last_seen, launches, last_rollout FROM app_installs"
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
    active_codes = [int(r["version_code"]) for r in rollouts]
    installs = []
    for row in rows:
        item = dict(row)
        item["id"] = item["install_hash"][:10]
        item["pending"] = any(int(item["version_code"]) < c for c in active_codes)
        installs.append(item)
    return {
        "total": int(total[0]["n"]) if total else 0,
        "active7": int(week[0]["n"]) if week else 0,
        "versions": [dict(v) for v in versions],
        "installs": installs,
        "now": _avapp_now(),
    }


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


_AVAPP_PAGE = """<!doctype html>
<html lang="ru"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Приложения — AlphaVPN</title><style>
:root{--void:#07061A;--surface:#131035;--surface2:#1A1646;--line:#2C2568;--ink:#F3F1FF;--ink2:#B7AFE8;--ink3:#857CC2;--violet:#7C4DFF;--cyan:#22E4FF;--green:#7CFF4F;--amber:#FFB020;--red:#FF4D5E}
*{box-sizing:border-box}body{margin:0;background:var(--void);color:var(--ink);font:500 14px/1.55 ui-sans-serif,system-ui,-apple-system,Segoe UI,Roboto,sans-serif}
.w{max-width:1180px;margin:0 auto;padding:22px 16px 60px}
header{display:flex;align-items:center;gap:12px;flex-wrap:wrap;margin-bottom:18px}
h1{font:800 24px/1.1 ui-sans-serif,system-ui;margin:0}
a.back{color:var(--cyan);text-decoration:none;font-size:13px}
.sp{flex:1}.btn{padding:7px 13px;border-radius:10px;border:1px solid var(--line);background:var(--surface);color:var(--ink);cursor:pointer;font:inherit;font-size:13px}
.btn:hover{border-color:var(--violet)}.btn.p{background:var(--violet);border-color:var(--violet);font-weight:700}
.btn.d{color:var(--red);border-color:var(--red)}
h2{font:700 13px/1 ui-sans-serif;color:var(--ink3);text-transform:uppercase;letter-spacing:.08em;margin:26px 0 10px}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(165px,1fr));gap:10px}
.c{background:var(--surface);border:1px solid var(--line);border-radius:14px;padding:14px}
.c b{display:block;font:800 24px/1.15 ui-sans-serif;color:var(--cyan);margin-bottom:3px}
.c span{color:var(--ink3);font-size:12px}
table{width:100%;border-collapse:collapse;font-size:13px}
th,td{text-align:left;padding:7px 9px;border-bottom:1px solid var(--line);white-space:nowrap}
th{color:var(--ink3);font-weight:600;font-size:11px;text-transform:uppercase}
.tw{background:var(--surface);border:1px solid var(--line);border-radius:14px;overflow:auto;max-height:520px}
.err{background:rgba(255,77,94,.12);border:1px solid var(--red);border-radius:12px;padding:12px;color:var(--ink2);font-size:13px;margin-bottom:12px}
.mut{color:var(--ink3);font-size:12px}
input[type=text],input[type=number]{background:var(--surface2);border:1px solid var(--line);border-radius:10px;color:var(--ink);padding:8px 10px;font:inherit;font-size:13px;width:100%}
label{display:block;font-size:11px;color:var(--ink3);text-transform:uppercase;letter-spacing:.06em;margin:10px 0 4px}
.f{display:grid;grid-template-columns:repeat(auto-fit,minmax(190px,1fr));gap:0 12px}
.row{display:flex;gap:10px;align-items:center;flex-wrap:wrap}
.pill{display:inline-block;padding:2px 8px;border-radius:999px;font-size:11px;font-weight:700}
.pill.n{background:rgba(124,77,255,.18);color:var(--ink2)}
.pill.w{background:rgba(255,176,32,.16);color:var(--amber)}
.pill.g{background:rgba(124,255,79,.14);color:var(--green)}
</style></head><body><div class="w">
<header><h1>Приложения</h1><a class="back" href="/api/admin/ops/ui">← В панель</a>
<span class="sp"></span><span class="mut" id="upd">загрузка…</span>
<button class="btn" id="rf">Обновить</button></header>
<div id="err"></div>

<h2>Кто установил</h2>
<div class="grid" id="cards"></div>

<div class="row" style="margin:16px 0 8px">
  <input type="text" id="q" placeholder="поиск: модель, аккаунт, id" style="max-width:280px">
  <select class="btn" id="days">
    <option value="7">за 7 дней</option><option value="30" selected>за 30 дней</option>
    <option value="90">за 90 дней</option><option value="0">все</option>
  </select>
  <span class="sp"></span>
  <span class="mut" id="sel">выбрано: 0</span>
  <button class="btn" id="all">Выбрать все отфильтрованные</button>
  <button class="btn" id="none">Снять выбор</button>
</div>
<div class="tw"><table id="tbl"><thead><tr>
  <th></th><th>Устройство</th><th>Версия</th><th>Аккаунт</th><th>Последний запуск</th><th>Запусков</th><th>Обновление</th>
</tr></thead><tbody id="rows"><tr><td colspan="7" class="mut">загрузка…</td></tr></tbody></table></div>

<h2>Доставка обновления</h2>
<div class="c">
  <div class="row" style="justify-content:space-between">
    <span class="mut">Заполните поля или подтяните из общего манифеста сайта.</span>
    <button class="btn" id="fill">Заполнить из version.json</button>
  </div>
  <div class="f">
    <div><label>Номер сборки (versionCode)</label><input type="number" id="vcode" placeholder="1033"></div>
    <div><label>Версия (versionName)</label><input type="text" id="vname" placeholder="4.1.4-rn"></div>
    <div><label>APK для 64-бит</label><input type="text" id="url" placeholder="https://alphavpnshop.ru/download/alphavpn.apk"></div>
    <div><label>sha256 64-бит</label><input type="text" id="sha"></div>
    <div><label>Размер 64-бит, байт</label><input type="number" id="size"></div>
    <div><label>APK для 32-бит</label><input type="text" id="url32" placeholder=".../alphavpn-armv7.apk"></div>
    <div><label>sha256 32-бит</label><input type="text" id="sha32"></div>
    <div><label>Размер 32-бит, байт</label><input type="number" id="size32"></div>
  </div>
  <label>Что нового (увидят в окне обновления)</label>
  <input type="text" id="notes" placeholder="Коротко, одной строкой">
  <label>Или аккаунты по email — через запятую</label>
  <input type="text" id="emails" placeholder="client@example.com, second@example.com">
  <div class="row" style="margin-top:14px">
    <label style="margin:0"><input type="checkbox" id="req" style="width:auto;margin-right:6px">обязательное</label>
    <span class="sp"></span>
    <button class="btn" id="sendAll">Отправить всем</button>
    <button class="btn p" id="sendSel">Отправить выбранным</button>
  </div>
</div>

<h2>Отправленные доставки</h2>
<div class="tw"><table><thead><tr>
  <th>#</th><th>Версия</th><th>Кому</th><th>Создана</th><th>Статус</th><th></th>
</tr></thead><tbody id="rl"><tr><td colspan="6" class="mut">загрузка…</td></tr></tbody></table></div>
<p class="mut">Адресная доставка не заменяет общий манифест: устройство, которого нет в списке,
  обновляется только через version.json. Остановленная доставка перестаёт предлагаться сразу.</p>
</div>
<script>
var CSRF='';
function api(u,o){o=o||{};o.headers=Object.assign({'Content-Type':'application/json','x-csrf-token':CSRF},o.headers||{});
  return fetch(u,o).then(function(r){if(r.status===401){location.href='/api/admin/ops/ui';throw new Error('нет доступа');}
    if(!r.ok){return r.text().then(function(t){throw new Error(t||('HTTP '+r.status));});}return r.json();});}
function esc(s){return String(s==null?'':s).replace(/[&<>]/g,function(c){return {'&':'&amp;','<':'&lt;','>':'&gt;'}[c];});}
function when(iso){if(!iso)return '—';var d=new Date(iso),n=Date.now(),m=Math.round((n-d.getTime())/60000);
  if(m<2)return 'только что';if(m<60)return m+' мин назад';var h=Math.round(m/60);if(h<24)return h+' ч назад';
  var dd=Math.round(h/24);if(dd<30)return dd+' дн назад';return d.toLocaleDateString('ru-RU');}
var DATA={installs:[]},SEL={};
function drawCards(d){var outdated=d.installs.filter(function(i){return i.pending;}).length;
  document.getElementById('cards').innerHTML=
    '<div class="c"><b>'+d.total+'</b><span>установок всего</span></div>'+
    '<div class="c"><b>'+d.active7+'</b><span>активны за 7 дней</span></div>'+
    '<div class="c"><b>'+d.installs.length+'</b><span>в выборке</span></div>'+
    '<div class="c"><b>'+outdated+'</b><span>ждут доставки</span></div>';}
function drawRows(d){var tb=document.getElementById('rows');DATA.installs=d.installs||[];
  if(!DATA.installs.length){tb.innerHTML='<tr><td colspan="7" class="mut">пока никто не отчитывался</td></tr>';return;}
  tb.innerHTML=DATA.installs.map(function(i){return '<tr>'+
    '<td><input type="checkbox" data-id="'+i.install_hash+'"'+(SEL[i.install_hash]?' checked':'')+' style="width:auto"></td>'+
    '<td>'+esc(i.model||'устройство')+'<div class="mut">'+esc(i.os||'')+' · '+esc(i.abi||'')+'</div></td>'+
    '<td>'+esc(i.version_name||'')+'<div class="mut">'+i.version_code+'</div></td>'+
    '<td>'+esc(i.account||'гость')+'</td>'+
    '<td>'+when(i.last_seen)+'</td>'+
    '<td>'+i.launches+'</td>'+
    '<td>'+(i.pending?'<span class="pill w">ждёт</span>':'<span class="pill g">актуальна</span>')+'</td>'+
    '</tr>';}).join('');count();}
function count(){var n=Object.keys(SEL).filter(function(k){return SEL[k];}).length;
  document.getElementById('sel').textContent='выбрано: '+n;}
function load(){document.getElementById('upd').textContent='загрузка…';
  var days=document.getElementById('days').value,q=document.getElementById('q').value;
  api('/api/admin/app/installs?days='+days+'&q='+encodeURIComponent(q)).then(function(d){
    document.getElementById('err').innerHTML='';drawCards(d);drawRows(d);
    document.getElementById('upd').textContent='обновлено '+new Date().toLocaleTimeString('ru-RU');
  }).catch(function(e){document.getElementById('err').innerHTML='<div class="err">'+esc(e.message)+'</div>';});}
function loadRollouts(){api('/api/admin/app/rollouts').then(function(d){
  var rows=d.rollouts||[];
  if(!rows.length){document.getElementById('rl').innerHTML='<tr><td colspan="6" class="mut">доставок ещё не было</td></tr>';return;}
  document.getElementById('rl').innerHTML=rows.map(function(r){
    var who=r.targets.indexOf('all')>=0?'всем':(r.targets_count+' устройств');
    return '<tr><td>'+r.id+'</td><td>'+esc(r.version_name||'')+'<div class="mut">'+r.version_code+'</div></td>'+
      '<td>'+who+'</td><td>'+when(r.created_at)+'</td>'+
      '<td>'+(r.active?'<span class="pill n">активна</span>':'<span class="pill g">остановлена</span>')+'</td>'+
      '<td>'+(r.active?'<button class="btn d" data-stop="'+r.id+'">Остановить</button>':'')+'</td></tr>';
  }).join('');});}
function form(){return {version_code:+document.getElementById('vcode').value||0,
  version_name:document.getElementById('vname').value,url:document.getElementById('url').value,
  sha256:document.getElementById('sha').value,size:+document.getElementById('size').value||0,
  url32:document.getElementById('url32').value,sha256_32:document.getElementById('sha32').value,
  size32:+document.getElementById('size32').value||0,notes:document.getElementById('notes').value,
  required:document.getElementById('req').checked};}
function emails(){return document.getElementById('emails').value.split(',')
  .map(function(v){return v.trim().toLowerCase();}).filter(function(v){return v.indexOf('@')>0;});}
function send(targets){var body=form();body.targets=targets.concat(emails());
  if(!body.version_code||!body.url){alert('Нужны номер сборки и ссылка на APK');return;}
  api('/api/admin/app/rollout',{method:'POST',body:JSON.stringify(body)})
    .then(function(){loadRollouts();alert('Доставка создана');})
    .catch(function(e){document.getElementById('err').innerHTML='<div class="err">'+esc(e.message)+'</div>';});}
document.getElementById('rf').onclick=function(){load();loadRollouts();};
document.getElementById('days').onchange=load;
document.getElementById('q').oninput=function(){clearTimeout(window._t);window._t=setTimeout(load,300);};
document.getElementById('rows').addEventListener('change',function(e){var t=e.target;
  if(t&&t.getAttribute('data-id')){SEL[t.getAttribute('data-id')]=t.checked;count();}});
document.getElementById('all').onclick=function(){DATA.installs.forEach(function(i){SEL[i.install_hash]=true;});drawRows({installs:DATA.installs});};
document.getElementById('none').onclick=function(){SEL={};drawRows({installs:DATA.installs});};
document.getElementById('sendSel').onclick=function(){var t=Object.keys(SEL).filter(function(k){return SEL[k];});
  if(!t.length&&!emails().length){alert('Отметьте устройства в таблице или укажите email');return;}send(t);};
document.getElementById('sendAll').onclick=function(){if(confirm('Отправить обновление всем установленным приложениям?'))send(['all']);};
document.getElementById('rl').addEventListener('click',function(e){var t=e.target.closest('[data-stop]');
  if(!t)return;api('/api/admin/app/rollout/'+t.getAttribute('data-stop')+'/stop',{method:'POST',body:'{}'}).then(loadRollouts);});
document.getElementById('fill').onclick=function(){api('/api/admin/app/manifest')
  .then(function(m){document.getElementById('vcode').value=m.versionCode||'';document.getElementById('vname').value=m.version||'';
    document.getElementById('url').value=m.url||'';document.getElementById('sha').value=m.sha256||'';document.getElementById('size').value=m.size||'';
    document.getElementById('url32').value=m.url32||'';document.getElementById('sha32').value=m.sha256_32||'';document.getElementById('size32').value=m.size32||'';
    document.getElementById('notes').value=m.notes||'';}).catch(function(){alert('Манифест недоступен');});};
api('/api/admin/me').then(function(d){CSRF=d.csrf||'';load();loadRollouts();})
  .catch(function(){document.getElementById('err').innerHTML='<div class="err">Нужно войти в админку</div>';});
</script></body></html>"""


@app.get("/api/admin/app/ui", response_class=HTMLResponse)
async def _avapp_admin_ui():
    return _AVAPP_PAGE
# ===== AV-APP-UPDATES END =====
