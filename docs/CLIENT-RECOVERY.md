# Восстановление исходников клиента 4.9.77

28.12.2026 сборка 4.9.77-rn (2067) ушла на прод, а песочница с исходниками
пропала: в GitHub на `feature/rn-redesign` лежит состояние на 13.12.2026.
Готовый APK остался на сервере, поэтому исходники восстанавливаются по нему.

## Что сделано

- APK разобран: Hermes-байткод `assets/index.android.bundle` (HBC v99),
  `hbc-decompiler` даёт читаемый JS (`app.decompiled.js`). Артефакты и sha256
  лежат на сервере в `/opt/alphavpn/recovery/4.9.77/`.
- Сверка с GitHub: 201 из 285 уникальных русских строк APK находились в
  исходниках дословно — значит база верная, отличие в доработках 13–28.12.
- Разница нативного моста: в 4.9.77 методов 108, в GitHub 82, добавлены
  `prefs_get`, `prefs_set`, `dns_check`, `last_failure`, `probe_all`,
  `vpn_permission`, `net_state`, `network_kind`, `self_test`, `notices_check`,
  `notice_offer`, `ui_config_cache`, `hosts_refresh`, `host_base`,
  `storage_status`, `reset_settings`, `restart_app`, `set_autorecover`,
  `selected_link`, `set_selected_link`, `cached_servers`, `cached_account`,
  `active_link`, `clear_failure`, `core_problem`.

## Восстановлено в 4.9.78-rn (ветка `restore/client-4.9.78`)

- Отзыв сборки сервером: `/api/app/install` может вернуть `revoked` + `reason`,
  клиент показывает причину в настройках, пишет её в журнал и уводит на
  страницу загрузки.
- «Позже» в окне обновления запоминается в настройках (`update_snooze_code`,
  `update_snooze_until`) на сутки и только для отложенной версии; обязательное
  обновление не откладывается.
- Мост получил `prefs_get` / `prefs_set` (SharedPreferences `alphavpn`, строки).

## Сколько ещё осталось

Русских литералов в опубликованной сборке 513, в собранной из GitHub — 441.
Оставшиеся 122 — это диагностика туннеля (`dns_check`, `last_failure`,
`probe_all`), раздельный туннель, экраны тарифов и поддержки.

## Как проверить сборку

См. `AGENTS.md`, раздел «Сборка без CI»: Actions в аккаунте не работает,
APK собирается локально `./gradlew assembleRelease`, подпись и `versionCode`
сверяются с опубликованными.
