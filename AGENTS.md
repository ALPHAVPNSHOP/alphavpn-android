# AlphaVPN Android — рабочие заметки

## Что где лежит

`flutter_ui/` — приложение на Flutter, `flutter_native/` — мост к нативному VPN,
`app/` — исходники Kotlin, которые копируются в Flutter-хост при сборке,
`ci/build_flutter.sh` — единственный вход сборки, `.github/workflows/build.yml` — CI.

Каталог `flutter_ui/android/` в репозитории отсутствует: он создаётся скриптом через
`flutter create` и патчится на каждом прогоне. Правки Android-конфигурации делать в
`ci/build_flutter.sh`, а не в сгенерированных файлах.

## Сборки по архитектурам

Релиз собирается двумя прогонами `ci/build_flutter.sh` с `ALPHAVPN_TARGET_PLATFORM`:
`android-arm64` и `android-arm`. Получаются два APK примерно по 60 МБ вместо одного на 167 МБ.

Три условия, без которых APK остаётся толстым или ломает обновления:

- `--split-per-abi` использовать нельзя: Gradle добавляет к versionCode смещение +2000,
  и опубликованный код версии перестаёт совпадать с фидом обновлений.
- `--target-platform` сам по себе не убирает чужие библиотеки: `.so` приходят из AAR.
  Нужен `ndk { abiFilters }` в `defaultConfig`.
- Плагин Flutter сбрасывает `abiFilters` на все три архитектуры. Сбрасывание отключается
  только свойством `disable-abi-filtering=true` в `android/gradle.properties`.

## Обновления

Фид `https://alphavpnshop.ru/download/version.json` отдаёт `versionCode`, `url`, `sha256`
и для 32-битных телефонов `url32`/`sha256_32`. Клиент выбирает файл по `Build.SUPPORTED_ABIS`.

Перед установкой `UpdateInstaller` сверяет подпись скачанного APK с подписью установленного
приложения и отказывается ставить чужой ключ. Не убирать: без этой проверки подмена файла на
сервере или в фиде даёт установку постороннего APK.

## Проверки в CI

Шаг «Verify the produced Flutter APKs» падает, если в APK не тот пакет или версия, нет
нативной библиотеки нужной архитектуры, `targetSdk` ниже 35 (требование Google Play) или
пропало разрешение `INTERNET`. Код возврата `aapt dump permissions` не проверять: он бывает
ненулевым при нормальном выводе, поэтому вывод пишется в файл и грепается.

## Тесты

`cd flutter_ui && flutter analyze --no-fatal-warnings --no-fatal-infos && flutter test`.

## Главный экран (с 3.17.0)

Экран собран из двух карточек: «соединение» (кольцо-кнопка и строка выбранной
страны) и вторая — сессия при подключении либо подписка без него. Строка страны
открывает `openServerPicker()` (bottom sheet), долгое нажатие на кольцо —
`quickConnect()`. Отдельных кнопки «молния» и ряда быстрых локаций больше нет:
не возвращать, это осознанный минимализм.

Смена версии — три места в `.github/workflows/build.yml`: `ALPHAVPN_VERSION_NAME`
(дважды), строка проверки `versionName=` и имена артефактов `AlphaVPN-X.Y.Z-*`.
versionCode берётся из `github.run_number`.
