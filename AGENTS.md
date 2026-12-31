# AlphaVPN Android — рабочие заметки

Операционное. Историю решений см. `DECISIONS.md`, блокеры — `BLOCKERS.md`.

## База

- Ветка разработки: `phase-0-harness` от `restore/client-4.9.78` (самая свежая, 29.12.2026).
- `main` отстаёт на 6 дней и **не содержит** `rn_app/`. Не работать от `main`.
- Три кодовые базы в одном репозитории:
  - `app/` — нативный Kotlin (VpnService, Xray, Api) — ядро, переиспользуется;
  - `flutter_ui/` + `flutter_native/` — Flutter, публиковался как 3.20.0;
  - `rn_app/` — React Native, публиковался как 4.9.77-rn (28.12.2026).
- Конфликт «RN или Compose» не разрешён — `BLOCKERS.md` B1.

## Сборка и проверка

- `scripts/check.sh` — после каждой задачи, цель <90 сек, стек определяется по содержимому.
- `scripts/verify.sh` — полный гейт, только на вехах, пишет `build/verify_report.json`.
- `.openhands/setup.sh` — JDK 21, Android cmdline-tools, platform 35, build-tools 35.0.0, Flutter.
- Gradle: демон включён, `clean` в итерациях не запускать, итерации — debug + arm64-v8a.
- Flutter: `cd flutter_ui && flutter analyze && flutter test`.
- RN: `cd rn_app && npx tsc --noEmit && npx jest`.

## Грабли (проверено на практике, не удалять)

- **host network в песочнице.** Docker в песочнице не публикует порты — использовать `--network host`.
- **10.0.2.2 в CI.** Для эмулятора хост доступен как `10.0.2.2`, не `127.0.0.1`.
- **INTERNET в release-манифесте.** Шаблон Flutter объявляет `INTERNET` только в debug/profile;
  в release приложение молча не выходит в сеть (`Failed host lookup`). Добавлять в CI и проверять `aapt`.
- **Порядок DNS.** Сначала обычный запрос через DNS телефона, DoH — только при отказе.
  Обратный порядок ломал приложение у мобильных операторов. Повтор после сбоя — только для чтения.
- **HWID привязан к записи панели, а не к аккаунту.** Вторая запись = пустой список устройств в клиенте.
- **Продление, а не новая запись.** `_renew_live_subscription` в `main.py` прибавляет срок к остатку.
  Удаление заказа обязано удалять пользователя панели, иначе доступ живёт до конца срока.
- **`--split-per-abi` нельзя.** Gradle добавляет +2000 к versionCode, фид обновлений ломается.
- **`disable-abi-filtering=true`** обязателен, иначе плагин Flutter возвращает все ABI.
- **Счётчик панели.** Прямой счётчик не должен расти, туннельный — должен. Это Tier A.
- **Боевая панель 179.253.146.15 — только чтение.** `guard.py` блокирует мутации.

## Ограничения окружения

- Песочница: 4 vCPU, 15 ГиБ RAM, 25 ГБ диска. Держать ≥5 ГБ свободными.
- Сервер 179.253.146.15: 961 МиБ RAM — сборщиком не использовать.
- `/dev/kvm` в песочнице нет: эмулятор только в CI.
- **`gradle wrapper` под nohup.** Падает с `Bad file descriptor`: Gradle читает stdin.
  Запускать как `gradle wrapper < /dev/null`.
- **`app/` не самодостаточен.** 7 файлов без `VpnWidget`, `SplitTunnel`, `MainActivity`.
  Полный нативный слой — `rn_app/android/app/src/main/java/com/alphavpn/app/` (22 файла).
  `libv2ray.aar` лежит в `rn_app/android/app/libs/`, не в `app/libs/`. См. `BLOCKERS.md` B5.
