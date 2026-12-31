# План работ — клиент AlphaVPN (alphavpn-android)

Отметка `[x]` ставится только после зелёного `scripts/check.sh` и коммита.
Веха = прогон полного `scripts/verify.sh` + CI-джоб `e2e`.

## Фаза 0 — гигиена и обвязка

- [ ] 0.0 Поиск прошлой работы: ветки remote, репозитории аккаунта, остатки в /workspace
- [ ] 0.1 Гигиена: снять с индекса apk-check.zip и apk-extracted/, дополнить .gitignore
- [ ] 0.2 Файлы состояния: PLAN/PROGRESS/DECISIONS/BLOCKERS/HANDOFF/AGENTS
- [ ] 0.3 Хуки OpenHands: hooks.json, done_gate.py, guard.py, seed_context.sh
- [ ] 0.4 Два уровня проверки: scripts/check.sh и scripts/verify.sh
- [ ] 0.5 gradle.properties + .openhands/setup.sh (JDK 21, Android SDK, Flutter)
- [ ] 0.6 CI: джобы check / release / e2e
- [ ] 0.7 Самопроверка, .openhands/harness.sha256, коммит и пуш

## Шаг 1 — MVP-срез (первый demonstrable результат)

- [ ] 1.1 Вход по subscription-ссылке
- [ ] 1.2 Экран списка локаций (реальные данные подписки)
- [ ] 1.3 Подключение через VpnService + Xray, трафик идёт через тестовую ноду
- [ ] 1.4 Доказательство счётчиком панели: прямой не растёт, туннельный растёт (Tier A)
- [ ] 1.5 Админка (Flutter) показывает юзера и меняет лимит через FastAPI
- [ ] 1.6 Клиент видит изменение лимита

## Шаг 2 — ядро клиента

- [ ] 2.1 kill switch
- [ ] 2.2 per-app туннелирование
- [ ] 2.3 реконнект при смене сети
- [ ] 2.4 DNS без утечек
- [ ] 2.5 Quick Settings Tile
- [ ] 2.6 Glance-виджет

## Шаг 3 — остальные экраны клиента

- [ ] 3.1 онбординг, splash
- [ ] 3.2 главный экран: idle/connecting/connected/error, аптайм, ↑↓, график
- [ ] 3.3 настройки: темы, язык ru/en, автоподключение, уведомления
- [ ] 3.4 диагностика, лог с маскированием, экспорт
- [ ] 3.5 тариф, продление, промокоды
- [ ] 3.6 устройства и HWID, отзыв
- [ ] 3.7 довести число маршрутов до 20+ с тестами и состояниями

## Шаг 4 — админка (Flutter, отдельный репозиторий)

- [ ] 4.1 dashboard с live-метриками
- [ ] 4.2 список и карточка юзера, CRUD
- [ ] 4.3 ноды, hosts, squads
- [ ] 4.4 remote config, forced update, announce
- [ ] 4.5 15+ маршрутов с тестами

## Шаг 5 — remote control end-to-end

- [ ] 5.1 FastAPI отдаёт remote config, forced update, announce, feature flags
- [ ] 5.2 админка управляет, клиент применяет — доказано тестом

## Шаг 6 — безопасность

- [ ] 6.1 Keystore/Tink, маскирование логов
- [ ] 6.2 биометрия, 2FA/TOTP, refresh-токены и авто-логаут

## Шаг 7 — добор тестов, дизайн, релиз

- [ ] 7.1 покрытие ≥60% на новом и изменённом коде
- [ ] 7.2 доступность: TalkBack, контраст AA, таргеты ≥48dp
- [ ] 7.3 производительность: cold start <1.5с, подключение <2с
- [ ] 7.4 подписанные APK и AAB, Tier B в CI
- [ ] 7.5 документация: README, ARCHITECTURE.md, API.md, SECURITY.md
