# Принятые решения

## Замеры (2026-12-31)

### Песочница (основная рабочая машина)
- 4 vCPU, 15 ГиБ RAM, 25 ГБ на `/workspace` (занято ~1 ГБ)
- docker есть, `/dev/kvm` отсутствует
- node, npm, python3, git есть; JDK, Gradle, Android SDK, adb, Flutter, gcloud — не было,
  ставятся `.openhands/setup.sh`

### Сервер 179.253.146.15
- 1 vCPU, 961 МиБ RAM + 2 ГиБ swap, 96 ГБ диска (85 ГБ свободно)
- `/dev/kvm` есть, docker есть, JDK/Gradle/Android SDK/adb/gcloud нет
- На нём БОЕВАЯ панель Remnawave, Telegram-бот `av-bot`, платежи, бэкапы
- Сборщиком не используется: Gradle с `-Xmx4g` на 961 МиБ RAM не запустится

### GitHub Actions
- Стандартный ubuntu-latest: 4 vCPU, 16 ГиБ RAM, KVM доступен — там же Tier B

## Решения заказчика (Р1–Р4)

- **Р1.** Клиент — нативный Kotlin + Compose, ядро `AlphaVpnService.kt` / `XrayConfig.kt` /
  `Api.kt` переиспользуется. Админка остаётся Flutter. Бэкенд — существующий FastAPI,
  это и есть BFF, Node/Fastify не создаётся. Монорепо не создаётся, репозитории раздельные.
- **Р2.** Песочница — основная рабочая машина. GitHub Actions — релизы и Tier B.
  Сервер 961 МиБ — не сборщик, только чтение.
- **Р3.** Tier B = джоб `e2e` на ubuntu-latest: docker-стенд Remnawave в том же джобе,
  нода с `host = 10.0.2.2`, эмулятор api 34 x86_64 с KVM, `connectedDebugAndroidTest`.
- **Р4.** Боевая панель — только чтение. Тестовый инстанс поднимается в docker локально.

## D5. База — ветка `restore/client-4.9.78`, а не `main`

`main` — 23.12.2026. `restore/client-4.9.78` — 29.12.2026, и именно на неё указывает
`pushed_at` репозитория. На ней лежит `rn_app/` — React Native приложение, 212 файлов,
~38 тыс. строк: экраны Account, Login, Logs, Main, Onboarding, Plans, Servers, Settings,
SplitTunnel, Support, `useVpn.ts`, `UpdateProvider.tsx`, UI-кит, тема.

`docs/CLIENT-RECOVERY.md` фиксирует, что **28.12.2026 в прод ушла сборка 4.9.77-rn**,
а исходники были утеряны и восстановлены на этой ветке.

Отсюда: работать от `main` значило бы выбросить и опубликованное приложение, и его исходники.
База — `restore/client-4.9.78`. Подробности конфликта с Р1 — в `BLOCKERS.md`, пункт B1.

## D6. Обвязка пишется стек-агностично

На момент фазы 0 в репозитории три кодовые базы: `app/` (Kotlin), `flutter_ui/` + `flutter_native/`
(Flutter, публиковался как 3.20.0), `rn_app/` (React Native, публиковался как 4.9.77-rn).
Пока конфликт B1 не разрешён, `check.sh` и `verify.sh` определяют стек по фактическому
содержимому репозитория, а не по жёстко прописанному пути. Это позволяет начать работу
и не потерять ни одну из баз.

## D7. Maven и Gradle

`gradle.properties`: `-Xmx4g`, демон включён, configuration cache включён с `problems=warn`.
Никакого `--no-daemon`, никакого `clean` в итерациях. Первый прогрев кэша — один раз,
дальше инкрементально.

## D8. Тулчейн песочницы установлен, кэш Gradle прогрет

`.openhands/setup.sh` поставил: OpenJDK 21.0.13.1, Android cmdline-tools, `platforms;android-35`,
`build-tools;35.0.0`, `platform-tools`, Flutter stable, Gradle 8.7 + wrapper в репозитории.

Первый прогон `:app:compileDebugKotlin` занял 34 с и упал на компиляции (см. `BLOCKERS.md` B5) —
то есть кэш зависимостей прогрет, дальше итерации идут инкрементально.

`gradle wrapper` под `nohup` падает с `IOException: Bad file descriptor` — Gradle читает stdin.
Запускать с `< /dev/null`. Записано в `AGENTS.md`.
