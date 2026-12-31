# Передача смены

## Состояние на 2026-12-31

Ветка `phase-0-harness`, база — `restore/client-4.9.78`.
Фаза 0 закрыта: гигиена, файлы состояния, хуки, `check.sh`, `verify.sh`, `FEATURES.yaml`,
`gradle.properties`, `setup.sh`, CI-джоб `check`.

`verify.sh` **падает** — это ожидаемо: фичи не реализованы, отчётов тестов нет.

## Точный следующий шаг

1. Прочитать `BLOCKERS.md` пункт B1 и `AGENTS.md`.
2. Запустить `.openhands/setup.sh` (JDK 21, Android SDK, Flutter) — один раз, ~10 минут.
3. Прогреть кэш Gradle: `./gradlew :app:assembleDebug` один раз.
4. Взять задачу 1.1 из `IMPLEMENTATION_PLAN.md` (вход по subscription-ссылке).
5. После задачи: `scripts/check.sh`, затем коммит и пуш.

## Команды

```bash
.openhands/setup.sh                  # поставить тулчейн
scripts/check.sh                     # быстрая проверка, <90 сек
scripts/verify.sh                    # полный гейт, только на вехах
git push -u origin phase-0-harness   # пуш обязателен
```
