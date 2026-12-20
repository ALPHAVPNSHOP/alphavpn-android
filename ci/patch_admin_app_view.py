#!/usr/bin/env python3
"""Встраивает установки и адресные доставки в раздел «Приложение» админки.

Панель — один файл admin_ui2.html на сервере, поэтому патч применяется по маркерам
и не дублируется при повторном запуске. Отдельной страницы больше нет: всё живёт
в существующем разделе «Приложение» (#apk).
"""
from __future__ import annotations

import argparse
import sys
import time

import paramiko

HOST = "179.253.146.15"
KEY = "/workspace/.av-ssh/id_ed25519"
REMOTE = "/opt/alphavpn/backend/admin_ui2.html"

NAV_LINK = """  h += '<div class="nav-g">Приложение</div>' +
    '<a href="/api/admin/app/ui"><span>Установки и обновления</span></a>';
"""

PANELS = r"""      '<!-- AV-APP-PANELS START -->' +
      '<div class="panel" style="margin-top:12px"><h2>Установки</h2>' +
        '<div class="mu2" style="font-size:12.5px;line-height:1.55;margin-bottom:12px">' +
          'Устройства, где приложение хотя бы раз запускалось. Галочка слева выбирает устройство, ' +
          'чтобы отправить ему обновление. Поиск ищет по модели, аккаунту или id.</div>' +
        '<div class="cards" id="appInstKpi" style="margin-bottom:14px"></div>' +
        '<div class="row" style="gap:10px;flex-wrap:wrap;align-items:flex-end">' +
          '<div class="fd grow" style="min-width:220px"><label>Поиск</label>' +
            '<input id="appInstQ" placeholder="модель, аккаунт или id"></div>' +
          '<div class="fd" style="min-width:150px"><label>Период</label><select id="appInstDays">' +
            '<option value="7">за 7 дней</option><option value="30" selected>за 30 дней</option>' +
            '<option value="90">за 90 дней</option><option value="0">все время</option></select>' +
            '<div class="mu2" style="font-size:11.5px;margin-top:4px">кто запускал приложение за это время</div></div>' +
          '<span class="grow"></span>' +
          '<button class="b" id="appInstAll" title="Отметить все устройства из списка">Выбрать все</button>' +
          '<button class="b" id="appInstNone" title="Снять все галочки">Снять выбор</button>' +
        '</div>' +
        '<div class="mu2" style="font-size:12px;margin:10px 0 8px" id="appInstSel">выбрано: 0</div>' +
        '<div class="twrap" style="max-height:420px"><table><thead><tr>' +
          '<th style="width:34px" title="Отметьте устройство, чтобы отправить ему обновление"></th>' +
          '<th title="Модель телефона и версия Android">Устройство</th>' +
          '<th title="Версия приложения, с которой устройство выходило в последний раз">Версия</th>' +
          '<th title="Аккаунт, под которым вошли в приложение">Аккаунт</th>' +
          '<th title="Когда приложение последний раз выходило на связь">Последний запуск</th>' +
          '<th class="num" title="Сколько раз приложение запускалось">Запусков</th>' +
          '<th title="Ждёт — на устройстве версия старше активной доставки">Обновление</th>' +
          '<th title="На каком шаге остановилась установка обновления">Установка</th>' +
        '</tr></thead><tbody id="appInstRows"><tr><td colspan="8" class="mu2">загрузка…</td></tr></tbody></table></div>' +
      '</div>' +
      '<div class="panel" style="margin-top:12px"><h2>Доставка обновления</h2>' +
        '<div class="mu2" style="font-size:12.5px;line-height:1.55;margin-bottom:12px">' +
          'Порядок: отметьте устройства в таблице выше или впишите аккаунты, нажмите «Заполнить из version.json» — ' +
          'поля заполнятся с сайта, затем «Отправить выбранным». Общий version.json не меняется: ' +
          'обновление увидят только выбранные, и только если оно новее их сборки.</div>' +
        '<div class="row" style="gap:10px;flex-wrap:wrap;align-items:flex-end">' +
          '<div class="fd" style="min-width:150px"><label>Код версии (versionCode)</label>' +
            '<input id="appRollCode" type="number" min="1">' +
            '<div class="mu2" style="font-size:11.5px;margin-top:4px">число, больше установленного</div></div>' +
          '<div class="fd grow" style="min-width:150px"><label>Название версии</label>' +
            '<input id="appRollVer">' +
            '<div class="mu2" style="font-size:11.5px;margin-top:4px">как показывать, например 4.2.0-rn</div></div>' +
          '<div class="fd grow" style="min-width:260px"><label>Ссылка на APK, 64-бит</label>' +
            '<input id="appRollUrl" placeholder="https://alphavpnshop.ru/download/alphavpn.apk">' +
            '<div class="mu2" style="font-size:11.5px;margin-top:4px">прямая ссылка на файл</div></div>' +
        '</div>' +
        '<div class="row" style="gap:10px;flex-wrap:wrap;align-items:flex-end;margin-top:10px">' +
          '<div class="fd grow" style="min-width:260px"><label>Контрольная сумма sha256, 64-бит</label>' +
            '<input id="appRollSha">' +
            '<div class="mu2" style="font-size:11.5px;margin-top:4px">чтобы приложение не поставило битый файл</div></div>' +
          '<div class="fd" style="min-width:150px"><label>Размер файла, байт</label><input id="appRollSize" type="number" min="0"></div>' +
        '</div>' +
        '<div class="row" style="gap:10px;flex-wrap:wrap;align-items:flex-end;margin-top:10px">' +
          '<div class="fd grow" style="min-width:260px"><label>Ссылка на APK, 32-бит</label>' +
            '<input id="appRollUrl32" placeholder="https://alphavpnshop.ru/download/alphavpn-armv7.apk">' +
            '<div class="mu2" style="font-size:11.5px;margin-top:4px">для старых телефонов, можно оставить пустой</div></div>' +
          '<div class="fd grow" style="min-width:200px"><label>Контрольная сумма sha256, 32-бит</label><input id="appRollSha32"></div>' +
          '<div class="fd" style="min-width:130px"><label>Размер 32-бит, байт</label><input id="appRollSize32" type="number" min="0"></div>' +
        '</div>' +
        '<div class="fd" style="margin-top:10px"><label>Что нового</label>' +
          '<input id="appRollNotes" placeholder="Коротко, одной строкой">' +
          '<div class="mu2" style="font-size:11.5px;margin-top:4px">этот текст человек увидит в окне обновления</div></div>' +
        '<div class="fd" style="margin-top:10px"><label>Или аккаунты по email, через запятую</label>' +
          '<input id="appRollEmails" placeholder="client@example.com">' +
          '<div class="mu2" style="font-size:11.5px;margin-top:4px">пригодится, если устройство ещё не присылало отчёт</div></div>' +
        '<div class="row" style="margin-top:12px;gap:10px;align-items:center;flex-wrap:wrap">' +
          '<label class="row" style="gap:8px;align-items:center;cursor:pointer" ' +
            'title="Обязательное обновление нельзя отложить: приложение не даст пользоваться, пока не обновится">' +
            '<input id="appRollReq" type="checkbox"> <span>обязательное</span></label>' +
          '<span class="grow"></span>' +
          '<button class="b" id="appRollFill" title="Взять версию, ссылки и контрольные суммы с сайта">Заполнить из version.json</button>' +
          '<button class="b" id="appRollAll" title="Доставка всем устройствам, как общий релиз">Отправить всем</button>' +
          '<button class="b pri" id="appRollSel" title="Только отмеченным устройствам и указанным аккаунтам">Отправить выбранным</button>' +
        '</div>' +
      '</div>' +
      '<div class="panel" style="margin-top:12px"><h2>Отправленные доставки</h2>' +
        '<div class="mu2" style="font-size:12.5px;margin-bottom:10px">' +
          'История. «Остановить» — устройства перестанут видеть это обновление.</div>' +
        '<div class="twrap" style="max-height:320px"><table><thead><tr>' +
          '<th title="Номер доставки">#</th><th title="Какая версия уходит">Версия</th>' +
          '<th title="Кому отправлено">Кому</th><th title="Когда создана">Создана</th>' +
          '<th title="Активна — устройства видят обновление">Статус</th><th></th>' +
        '</tr></thead><tbody id="appRollRows"><tr><td colspan="6" class="mu2">загрузка…</td></tr></tbody></table></div>' +
      '</div>' +
      '<!-- AV-APP-PANELS END -->'"""

FUNCTIONS = r"""/* ===== AV-APP-VIEW START ===== */
/* Установки и адресные доставки внутри раздела «Приложение». */
const APP_SEL = {};
let APP_INST = [];

function appSelIds() { return Object.keys(APP_SEL).filter((k) => APP_SEL[k]); }
function appSelText() { const el = $("#appInstSel"); if (el) el.textContent = "выбрано: " + appSelIds().length; }

function appStageCell(i) {
  const names = {
    downloading: "качает", verifying: "проверяет", preparing: "готовит",
    awaiting_user: "ждёт подтверждения", installed: "установлено", failed: "ошибка"
  };
  const stage = i.last_stage || "";
  if (!stage) return '<span class="mu2">—</span>';
  const cls = stage === "failed" ? "er" : stage === "installed" ? "ok" : "wr";
  const when = i.last_stage_at ? ago(i.last_stage_at) : "";
  const err = i.last_error
    ? '<div class="mu2" style="font-size:11px" title="' + esc(i.last_error) + '">' + esc(i.last_error.slice(0, 42)) + '</div>'
    : "";
  return '<span class="bd ' + cls + '">' + esc(names[stage] || stage) + '</span>' +
    (when ? '<div class="mu2" style="font-size:11px">' + esc(when) + '</div>' : "") + err;
}

function appInstRows(list) {
  if (!list.length) return '<tr><td colspan="8" class="mu2">пока никто не отчитывался</td></tr>';
  return list.map((i) => {
    const old = i.source === "account";
    const pick = old
      ? '<input type="checkbox" disabled title="Старая сборка не сообщает id установки: укажите email в доставке">'
      : '<input type="checkbox" data-inst="' + esc(i.install_hash) + '"' + (APP_SEL[i.install_hash] ? " checked" : "") + '>';
    const device = i.model
      ? esc(i.model) + '<div class="mu2" style="font-size:11.5px">' + esc(i.os || "") +
        (i.abi ? " · " + esc(i.abi) : "") + '</div>'
      : '<span class="mu2">устройство не сообщало</span>';
    const version = old
      ? '<span class="mu2">неизвестна</span><div class="mu2" style="font-size:11.5px">старая сборка</div>'
      : esc(i.version_name || "—") + '<div class="mu2" style="font-size:11.5px">' + i.version_code + '</div>';
    const update = old
      ? '<span class="mu2">нет отчёта</span>'
      : (i.pending ? '<span class="bd wr">ждёт</span>' : '<span class="bd ok">актуальна</span>');
    return '<tr><td>' + pick + '</td>' +
      '<td>' + device + '</td>' +
      '<td>' + version + '</td>' +
      '<td>' + esc(i.account || "гость") + '</td>' +
      '<td>' + (i.last_seen ? ago(i.last_seen) : "—") + '</td>' +
      '<td class="num">' + (old ? "—" : i.launches) + '</td>' +
      '<td>' + update + '</td>' +
      '<td>' + (old ? '<span class="mu2">—</span>' : appStageCell(i)) + '</td></tr>';
  }).join("");
}

async function loadAppInstalls() {
  const daysEl = $("#appInstDays"), qEl = $("#appInstQ");
  const days = (daysEl && daysEl.value) || "30";
  const q = (qEl && qEl.value.trim()) || "";
  try {
    const d = await get("/app/installs?days=" + encodeURIComponent(days) + "&q=" + encodeURIComponent(q));
    APP_INST = d.installs || [];
    $("#appInstKpi").innerHTML =
      kpi({ l: "Устройств с отчётом", v: int(d.total), s: "присылают версию", i: "phone" }) +
      kpi({ l: "Запускались за неделю", v: int(d.active7), i: "users" }) +
      kpi({ l: "Старые сборки", v: int(d.accounts_no_report || 0), s: "видно только по аккаунту" }) +
      kpi({ l: "Ждут обновления", v: int(APP_INST.filter((i) => i.pending).length), s: "версия старше доставки", i: "download" });
    $("#appInstRows").innerHTML = appInstRows(APP_INST);
    appSelText();
  } catch (e) {
    $("#appInstRows").innerHTML = '<tr><td colspan="8" class="mu2">не удалось загрузить</td></tr>';
  }
}

async function loadAppRollouts() {
  try {
    const d = await get("/app/rollouts");
    const rows = d.rollouts || [];
    if (!rows.length) {
      $("#appRollRows").innerHTML = '<tr><td colspan="6" class="mu2">доставок ещё не было</td></tr>';
      return;
    }
    $("#appRollRows").innerHTML = rows.map((r) => {
      const t = r.targets || [];
      const who = t.indexOf("all") >= 0 ? "всем" : (t.length + " целей");
      return '<tr><td>' + r.id + '</td>' +
        '<td>' + esc(r.version_name || "—") + '<div class="mu2" style="font-size:11.5px">' + r.version_code + '</div></td>' +
        '<td>' + esc(who) + '</td><td>' + (r.created_at ? dt(r.created_at) : "—") + '</td>' +
        '<td>' + (r.active ? '<span class="bd ok">активна</span>' : '<span class="bd">остановлена</span>') + '</td>' +
        '<td>' + (r.active ? '<button class="b" data-stop="' + r.id + '">Остановить</button>' : "") + '</td></tr>';
    }).join("");
  } catch (e) {
    $("#appRollRows").innerHTML = '<tr><td colspan="6" class="mu2">не удалось загрузить</td></tr>';
  }
}

function appRollEmails() {
  return ($("#appRollEmails").value || "").split(",")
    .map((v) => v.trim().toLowerCase()).filter((v) => v.indexOf("@") > 0);
}

async function sendAppRollout(targets) {
  const body = {
    version_code: Number($("#appRollCode").value || 0),
    version_name: $("#appRollVer").value.trim(),
    url: $("#appRollUrl").value.trim(),
    sha256: $("#appRollSha").value.trim(),
    size: Number($("#appRollSize").value || 0),
    url32: $("#appRollUrl32").value.trim(),
    sha256_32: $("#appRollSha32").value.trim(),
    size32: Number($("#appRollSize32").value || 0),
    notes: $("#appRollNotes").value.trim(),
    required: $("#appRollReq").checked,
    targets: targets.concat(appRollEmails())
  };
  if (!body.version_code || !body.url) return toast("er", "Нужны номер сборки и ссылка на APK");
  if (!body.targets.length) return toast("er", "Отметьте устройства или укажите email");
  try {
    await send("/app/rollout", "POST", body);
    toast("ok", "Доставка создана: " + body.version_name + ", целей " + body.targets.length);
    $("#appRollEmails").value = "";
    loadAppRollouts();
    loadAppInstalls();
  } catch (e) { fail(e); }
}

function appUpdatesMount(meta) {
  $("#appRollCode").value = meta.versionCode || "";
  $("#appRollVer").value = meta.version || "";
  $("#appRollNotes").value = meta.notes || "";
  $("#appRollUrl").value = "https://alphavpnshop.ru/download/alphavpn.apk";
  $("#appRollUrl32").value = "https://alphavpnshop.ru/download/alphavpn-armv7.apk";
  $("#appInstRows").addEventListener("change", (e) => {
    const t = e.target;
    if (t && t.dataset && t.dataset.inst) { APP_SEL[t.dataset.inst] = t.checked; appSelText(); }
  });
  $("#appInstAll").onclick = () => {
    APP_INST.forEach((i) => { APP_SEL[i.install_hash] = true; });
    $("#appInstRows").innerHTML = appInstRows(APP_INST);
    appSelText();
  };
  $("#appInstNone").onclick = () => {
    Object.keys(APP_SEL).forEach((k) => delete APP_SEL[k]);
    $("#appInstRows").innerHTML = appInstRows(APP_INST);
    appSelText();
  };
  $("#appInstDays").onchange = loadAppInstalls;
  let typing = null;
  $("#appInstQ").oninput = () => { clearTimeout(typing); typing = setTimeout(loadAppInstalls, 350); };
  $("#appRollSel").onclick = () => sendAppRollout(appSelIds());
  $("#appRollAll").onclick = () => {
    if (confirm("Отправить обновление всем установленным приложениям?")) sendAppRollout(["all"]);
  };
  $("#appRollFill").onclick = async () => {
    try {
      const m = await get("/app/manifest");
      $("#appRollCode").value = m.versionCode || "";
      $("#appRollVer").value = m.version || "";
      $("#appRollUrl").value = m.url || $("#appRollUrl").value;
      $("#appRollSha").value = m.sha256 || "";
      $("#appRollSize").value = m.size || "";
      $("#appRollUrl32").value = m.url32 || $("#appRollUrl32").value;
      $("#appRollSha32").value = m.sha256_32 || "";
      $("#appRollSize32").value = m.size32 || "";
      $("#appRollNotes").value = m.notes || "";
    } catch (e) { fail(e); }
  };
  $("#appRollRows").addEventListener("click", async (e) => {
    const btn = e.target.closest("[data-stop]");
    if (!btn) return;
    try {
      await send("/app/rollout/" + btn.getAttribute("data-stop") + "/stop", "POST", {});
      toast("ok", "Доставка остановлена");
      loadAppRollouts();
    } catch (e2) { fail(e2); }
  });
  loadAppInstalls();
  loadAppRollouts();
}
/* ===== AV-APP-VIEW END ===== */

"""


HINT_BLOCK = (
    '<div class="mu2" style="font-size:12.5px;line-height:1.55;margin-bottom:12px">%s</div>'
)
HINT_FIELD = '<div class="mu2" style="font-size:11.5px;margin:2px 0 5px">%s</div>'

FIELD_HINTS = [
    ("<h2>Загрузить новую сборку</h2>",
     "Общий релиз для всех: файл заменит alphavpn.apk на сайте и обновит version.json. "
     "Проверить обновление на одном телефоне можно ниже, в «Доставке обновления»."),
    ("<label>Версия</label>", "как показывать пользователю, например 4.2.0-rn"),
    ("<label>versionCode</label>",
     "целое число, больше установленного, иначе телефон не поставит обновление"),
    ("<label>Что нового</label>", "этот текст покажется в окне обновления"),
    ("<h2>Текущий файл</h2>", "Что сейчас лежит на сайте и что получат пользователи."),
    ("<h2>Параметры клиента</h2>",
     "Настройки, которые приложение забирает при запуске. Сохраняются кнопкой справа."),
    ("<label>DNS в туннеле</label>", "какой DNS использовать внутри VPN; пусто — системный"),
    ("<label>Минимальный versionCode</label>",
     "ниже этого кода приложение попросит обновиться и не даст подключиться"),
    ("<label>Почта поддержки</label>", "адрес, на который пишут из приложения"),
    ("<label>Сообщение о работах</label>",
     "показывается всем в приложении; пусто — не показывать"),
    ("<h2>Публичные файлы</h2>", "Ссылки на сборки и манифест, которые отдаёт сайт."),
]


def add_field_hints(html: str) -> tuple[str, bool]:
    """Подписи к полям раздела «Приложение»: без них непонятно, что куда вписывать."""
    start = html.find("V.apk = async function")
    end = html.find("<h2>Установки</h2>", start)
    if start < 0 or end < 0:
        return html, False
    segment = html[start:end]
    changed = False
    for anchor, text in FIELD_HINTS:
        if anchor not in segment:
            continue
        block = HINT_BLOCK % text if anchor.startswith("<h2>") else HINT_FIELD % text
        if block in segment:
            continue
        segment = segment.replace(anchor, anchor + block, 1)
        changed = True
    return html[:start] + segment + html[end:], changed

UPDATE_SWITCH_MARKUP = (
    "        '<label class=\"row\" style=\"gap:8px;align-items:center;cursor:pointer;margin-top:12px\">' +\n"
    "          '<input id=\"appUpdates\" type=\"checkbox\"' + (cfg.updatesPaused ? \"\" : \" checked\") + '> ' +\n"
    "          '<span>показывать окно обновления при запуске</span></label>' +\n"
    "        '<div class=\"mu2\" style=\"font-size:11.5px;margin:2px 0 0 24px\">снятая галочка убирает экран "
    "обновления у всех: приложение не предлагает новую версию, пока не включите обратно</div>' +\n"
)

SAVE_OLD = 'supportEmail: ($("#appSupport").value || "").trim()\n          },'
SAVE_NEW = (
    'supportEmail: ($("#appSupport").value || "").trim(),\n'
    '            updatesPaused: !$("#appUpdates").checked\n'
    "          },"
)


def add_update_switch(html: str) -> tuple[str, bool]:
    """Галочка «показывать окно обновления» в параметрах клиента."""
    if 'id="appUpdates"' in html:
        return html, False
    anchor = "<label>Сообщение о работах</label>"
    idx = html.find(anchor)
    if idx < 0:
        return html, False
    tail = '</textarea></div>" +'
    end = html.find(tail, idx)
    if end < 0:
        return html, False
    cut = end + len(tail)
    html = html[:cut] + "\n" + UPDATE_SWITCH_MARKUP.rstrip("\n") + html[cut:]
    html = html.replace(SAVE_OLD, SAVE_NEW, 1)
    return html, True
ROWS_NEW = r'''function appInstRows(list) {
  if (!list.length) return '<tr><td colspan="8" class="mu2">пока никто не отчитывался</td></tr>';
  return list.map((i) => {
    const old = i.source === "account";
    const pick = old
      ? '<input type="checkbox" disabled title="Старая сборка не сообщает id установки: укажите email в доставке">'
      : '<input type="checkbox" data-inst="' + esc(i.install_hash) + '"' + (APP_SEL[i.install_hash] ? " checked" : "") + '>';
    const device = i.model
      ? esc(i.model) + '<div class="mu2" style="font-size:11.5px">' + esc(i.os || "") +
        (i.abi ? " · " + esc(i.abi) : "") + '</div>'
      : '<span class="mu2">устройство не сообщало</span>';
    const version = old
      ? '<span class="mu2">неизвестна</span><div class="mu2" style="font-size:11.5px">старая сборка</div>'
      : esc(i.version_name || "—") + '<div class="mu2" style="font-size:11.5px">' + i.version_code + '</div>';
    const update = old
      ? '<span class="mu2">нет отчёта</span>'
      : (i.pending ? '<span class="bd wr">ждёт</span>' : '<span class="bd ok">актуальна</span>');
    return '<tr><td>' + pick + '</td>' +
      '<td>' + device + '</td>' +
      '<td>' + version + '</td>' +
      '<td>' + esc(i.account || "гость") + '</td>' +
      '<td>' + (i.last_seen ? ago(i.last_seen) : "—") + '</td>' +
      '<td class="num">' + (old ? "—" : i.launches) + '</td>' +
      '<td>' + update + '</td>' +
      '<td>' + (old ? '<span class="mu2">—</span>' : appStageCell(i)) + '</td></tr>';
  }).join("");
}'''

KPI_OLD = r'''      kpi({ l: "Устройств всего", v: int(d.total), s: "когда-либо отчитывались", i: "phone" }) +
      kpi({ l: "Запускались за неделю", v: int(d.active7), i: "users" }) +
      kpi({ l: "В выборке", v: int(APP_INST.length), s: q ? "поиск: " + q : "по фильтру" }) +
      kpi({ l: "Ждут обновления", v: int(APP_INST.filter((i) => i.pending).length), s: "версия старше доставки", i: "download" });'''

KPI_NEW = r'''      kpi({ l: "Устройств с отчётом", v: int(d.total), s: "присылают версию", i: "phone" }) +
      kpi({ l: "Запускались за неделю", v: int(d.active7), i: "users" }) +
      kpi({ l: "Старые сборки", v: int(d.accounts_no_report || 0), s: "видно только по аккаунту" }) +
      kpi({ l: "Ждут обновления", v: int(APP_INST.filter((i) => i.pending).length), s: "версия старше доставки", i: "download" });'''

SIMPLE_SWITCH_PANEL = (
    "      '<div class=\"panel\" style=\"margin-top:12px\"><h2>Окно обновления при запуске</h2>' +\n"
    "        '<div class=\"mu2\" style=\"font-size:12.5px;line-height:1.55;margin-bottom:10px\">' +\n"
    "          'Галочка стоит — приложение само предлагает обновиться. Снимите её и нажмите «Сохранить»: ' +\n"
    "          'окно перестанет появляться у всех, пока не включите обратно.</div>' +\n"
    "        '<label class=\"row\" style=\"gap:8px;align-items:center;cursor:pointer\">' +\n"
    "          '<input id=\"appUpdates\" type=\"checkbox\"' + (cfg.updatesPaused ? \"\" : \" checked\") + '> ' +\n"
    "          '<span style=\"font-size:15px\">показывать окно обновления при запуске</span></label>' +\n"
    "        '<div class=\"row\" style=\"margin-top:12px;gap:10px;align-items:center\">' +\n"
    "          '<button class=\"b pri\" id=\"appUpdatesSave\">Сохранить</button>' +\n"
    "          '<span class=\"mu2\" id=\"appUpdatesHint\" style=\"font-size:12px\"></span></div>' +\n"
    "      '</div>' +\n"
)

MORE_BUTTON = (
    "      '<div class=\"row\" style=\"margin-top:12px\"><button class=\"b\" id=\"apkMore\">"
    "Показать дополнительное</button></div>' +\n"
)

SIMPLE_JS = """function appUpdatesSimpleMount() {
  const box = $("#appUpdates"), save = $("#appUpdatesSave"), hint = $("#appUpdatesHint");
  if (save && box) {
    save.onclick = async () => {
      await mutate({
        path: "/ops/app/config",
        body: { updatesPaused: !box.checked },
        ok: box.checked ? "Окно обновления включено" : "Окно обновления выключено",
      });
      if (hint) hint.textContent = box.checked ? "" : "приложение больше не предлагает обновление";
    };
  }
  const more = $("#apkMore");
  if (more) {
    more.onclick = () => {
      const parts = Array.prototype.slice.call(document.querySelectorAll(".apk-adv"));
      const show = parts.length > 0 && parts[0].style.display === "none";
      parts.forEach((p) => { p.style.display = show ? "" : "none"; });
      more.textContent = show ? "Скрыть дополнительное" : "Показать дополнительное";
    };
  }
}

"""


def simplify_section(html: str) -> tuple[str, bool]:
    """Оставить на экране два блока: окно обновления и устройства, остальное — под кнопкой."""
    if 'id="apkMore"' in html:
        return html, False

    html = html.replace(UPDATE_SWITCH_MARKUP, "")

    upload_anchor = "'<div class=\"panel\" style=\"margin-top:12px\"><h2>Загрузить новую сборку</h2>"
    upload_at = html.find(upload_anchor)
    panels_start = html.find("'<!-- AV-APP-PANELS START -->'")
    panels_end = html.find("'<!-- AV-APP-PANELS END -->'")
    deliver_anchor = "'<div class=\"panel\" style=\"margin-top:12px\"><h2>Доставка обновления</h2>"
    if min(upload_at, panels_start, panels_end) < 0:
        return html, False

    advanced = html[upload_at:panels_start]
    html = html[:upload_at] + SIMPLE_SWITCH_PANEL + html[panels_start:]

    deliver_at = html.find(deliver_anchor)
    panels_end = html.find("'<!-- AV-APP-PANELS END -->'")
    if deliver_at < 0 or panels_end < 0:
        return html, False

    tail = html[deliver_at:panels_end]
    html = html[:deliver_at] + html[panels_end:]
    panels_end = html.find("'<!-- AV-APP-PANELS END -->'")

    html = (
        html[:panels_end]
        + MORE_BUTTON
        + "'<div class=\"apk-adv\" style=\"display:none\">' +\n"
        + advanced
        + tail
        + "'</div>' +\n"
        + html[panels_end:]
    )

    if "function appUpdatesSimpleMount" not in html:
        anchor = "V.apk = async function"
        idx = html.find(anchor)
        html = html[:idx] + SIMPLE_JS + html[idx:]
    html = html.replace("appUpdatesMount(meta);", "appUpdatesMount(meta);\n      appUpdatesSimpleMount();", 1)
    html = html.replace(
        '"Релизы, автообновление и параметры клиента"',
        '"Главное — окно обновления и список устройств. Публикация сборки и доставка — внизу, под кнопкой «Показать дополнительное»"',
        1,
    )
    return html, True



def update_rows_markup(html: str) -> tuple[str, bool]:
    """Старые сборки приходят без версии: показываем их аккаунтом, без галочки."""
    changed = False
    start = html.find("function appInstRows(list) {")
    if start >= 0 and "const old = i.source" not in html[start:start + 900]:
        end = html.find("\n}\n", start)
        if end > 0:
            html = html[:start] + ROWS_NEW.rstrip("\n") + "\n" + html[end + 3:]
            changed = True
    if KPI_OLD in html:
        html = html.replace(KPI_OLD, KPI_NEW, 1)
        changed = True
    return html, changed

def patch(html: str) -> tuple[str, list[str]]:
    done = []
    if NAV_LINK in html:
        html = html.replace(NAV_LINK, "", 1)
        done.append("ссылка на отдельную страницу убрана")

    if "AV-APP-VIEW START" in html:
        start = html.find("/* ===== AV-APP-VIEW START ===== */")
        end = html.find("/* ===== AV-APP-VIEW END ===== */") + len("/* ===== AV-APP-VIEW END ===== */")
        html = html[:start] + FUNCTIONS.strip() + html[end:]
        done.append("блок функций обновлён")
    else:
        anchor = "V.apk = async function () {"
        idx = html.find(anchor)
        if idx < 0:
            raise SystemExit("не найден раздел Приложение")
        html = html[:idx] + FUNCTIONS + html[idx:]
        done.append("блок функций добавлен")

    html, switched = add_update_switch(html)
    if switched:
        done.append("выключатель окна обновления добавлен")

    html, hinted = add_field_hints(html)
    if hinted:
        done.append("подписи к полям раздела добавлены")

    simplified_layout = 'id="apkMore"' in html
    start_marker = "'<!-- AV-APP-PANELS START -->'"
    end_marker = "'<!-- AV-APP-PANELS END -->'"
    if simplified_layout:
        pass
    elif start_marker in html and end_marker in html:
        a = html.index(start_marker)
        b = html.index(end_marker) + len(end_marker)
        html = html[:a] + PANELS + html[b:]
        done.append("панели обновлены по маркерам")
    elif '<h2>Установки</h2>' in html:
        head = "\'<div class=\"panel\" style=\"margin-top:12px\"><h2>Установки</h2>\'"
        a = html.index(head)
        b = html.index('<tbody id="appRollRows">', a)
        tail1 = html.index("</tbody></table></div>' +", b)
        tail2 = html.index("'</div>'", tail1) + len("'</div>'")
        html = html[:a] + PANELS + html[tail2:]
        done.append("панели заменены на новые с пояснениями")
    elif 'id="appInstStageCol"' not in html and '<th>Установка</th>' not in html:
        before = html
        html = html.replace(
            '<th>Последний запуск</th><th class="num">Запусков</th><th>Обновление</th>',
            '<th>Последний запуск</th><th class="num">Запусков</th><th>Обновление</th><th>Установка</th>',
            1,
        )
        html = html.replace('colspan="7" class="mu2">загрузка', 'colspan="8" class="mu2">загрузка', 1)
        if html != before:
            done.append("колонка этапа установки добавлена")

    if not simplified_layout and 'id="appRollSel"' not in html:
        anchor = "V.apk = async function () {"
        idx = html.find(anchor)
        tail = html[idx:]
        needle = '      "</div>",\n    mount: function () {'
        pos = tail.find(needle)
        if pos < 0:
            raise SystemExit("не найден конец разметки раздела Приложение")
        head = html[:idx] + tail[:pos]
        rest = tail[pos:]
        html = (
            head
            + '      "</div>" +\n'
            + PANELS
            + ',\n    mount: function () {\n      appUpdatesMount(meta);'
            + rest[len(needle):]
        )
        done.append("панели вставлены в раздел Приложение")
    html, simplified = simplify_section(html)
    if simplified:
        done.append("раздел упрощён: главное сверху, остальное под кнопкой")

    html = html.replace("например 4.1.7-rn", "например 4.2.0-rn")

    html, rows_done = update_rows_markup(html)
    if rows_done:
        done.append("старые сборки показаны по аккаунту")

    return html, done


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client.connect(HOST, username="root", key_filename=KEY, timeout=30)
    try:
        sftp = client.open_sftp()
        with sftp.file(REMOTE) as handle:
            html = handle.read().decode("utf-8")
        patched, done = patch(html)
        print("шагов:", ", ".join(done) or "изменений нет")
        if args.dry_run:
            with open("/tmp/admin_ui2_patched.html", "w", encoding="utf-8") as out:
                out.write(patched)
            print("результат записан в /tmp/admin_ui2_patched.html")
            return 0
        with sftp.file(REMOTE + ".bak-appview-" + time.strftime("%Y%m%d-%H%M%S"), "w") as backup:
            backup.write(html)
        with sftp.file(REMOTE, "w") as handle:
            handle.write(patched)
        sftp.close()
        print("файл обновлён, размер:", len(patched))
        return 0
    finally:
        client.close()


if __name__ == "__main__":
    raise SystemExit(main())
