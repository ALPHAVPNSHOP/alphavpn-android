# AlphaVPN Android — рабочие заметки

## Текущая база: 3.20.0 (ветка `release/3.17-solar`)

Решением заказчика 18.12.2026 база — код 3.17.0 с янтарной темой Solar и выбором
палитр в настройках. Собран и опубликован как 3.20.0 (versionCode 81), чтобы
обновление встало поверх 3.19.5. От этой ветки идут дальнейшие правки.

- Палитры: `flutter_ui/lib/alpha_theme.dart`, девять штук, `Solar` — янтарная, по умолчанию.
- Выбор темы: сетка `GridView` в настройках, `alphaPalettes[index]`.
- Главный экран: `dashboard()` в `flutter_ui/lib/main.dart` — большой круг питания,
  карточка подписки, чипы серверов, пинг и трафик.
- Ветка `release/3.8.0` (3.19.5, темы Пульс/Диск/Плакат/Мемфис) сохранена, но не база.

Версии в `.github/workflows/build.yml` и `flutter_ui/pubspec.yaml` поднимать вместе;
`versionCode` берётся из `github.run_number` и обязан расти, иначе телефон не обновит APK.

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

## Проверка доступности сайтов

`avProveIt()` в `flutter_ui/lib/av_live.dart` при подключённом VPN проверяет цели
из `/api/check/targets` и отправляет результат на `/api/check/report`. Эти цифры
видят страница `/status` и алерты админки, поэтому врать они не имеют права.

Проверка обязана идти через туннель. Приложение исключено из своего же VPN
(`addDisallowedApplication` в `AlphaVpnService`), иначе трафик Xray заворачивался
бы сам в себя. Побочный эффект: прямой запрос из Dart мерит доступ оператора, а
в России Instagram и X напрямую не открываются — получались стабильные 0 из 4
при полностью живом туннеле. Запросы делает нативный `prove_sites` в
`MainActivity.kt` через SOCKS `127.0.0.1:10808`; без поднятого туннеля отчёт не
отправляется вовсе. Не возвращать прямые запросы из Dart.

## Инфраструктура: узел и подписка

Немецкий узел сейчас — `de8.h1cloud.biz` (164.5.225.129). Панель Remnawave
держит его запись на порту 25857, инбаунды 25858/25859/25860 (tcp/grpc/xhttp
Reality). У инбаунда tcp включён `acceptProxyProtocol`, поэтому напрямую в
25858 подключиться нельзя — нужен вход через релей.

Рабочий вход — московский релей `136.234.20.134:32092`; второй
(`136.234.9.12:32092`) мёртв. Прямые хосты `302a4bt.de8.velvetoak.icu:443`,
`9e4544g…`, `e47d2bx…` резолвятся в тот же узел и тоже работают.

Подписку отдаёт не Remnawave-subscription-page, а наш FastAPI: Caddy отправляет
`sub.alphavpnshop.ru/<short>` в `alphavpn-backend` (`/s/{short_uuid}`). Ссылки
собираются в `main.py` функцией `_av_subscription_targets()`: она берёт инбаунды
из сквадов пользователя, из `rawInbound.streamSettings.realitySettings` достаёт
`serverNames`, `shortIds` и `privateKey`, публичный ключ считает сама
(`_av_x25519_pub`, чистый Python — пакета `cryptography` в контейнере нет), а
адреса берёт из хостов панели, привязанных к этому инбаунду. Кэш — 5 минут.

Поэтому пересборка узла (новые uuid инбаунда, pbk, sid, sni) подписку больше не
ломает: всё приезжает из панели. Жёсткие `AV_HOSTS` / `AV_REALITY` остались
только фолбэком на случай недоступности API панели — руками их править не надо,
но и полагаться на них нельзя.

Что по-прежнему требует рук в панели: создать хост и привязать его к нужному
инбаунду (`config_profile_inbound_uuid`). Для подписки самой панели (другие
клиенты) хост ещё нужно привязать к узлу — таблица `hosts_to_nodes`,
`PATCH /api/hosts` с `{"uuid": ..., "nodes": ["<uuid узла>"]}`. Наш `/s/` от
этой привязки не зависит: она используется лишь как мягкий фильтр.

Ограничение: наш сборщик отдаёт только `tcp` + `reality` + `xtls-rprx-vision`
(столько умеет приложение). Если у инбаунда сменить транспорт, `/s/` вернёт
пусто и уйдёт в фолбэк — тогда нужен либо новый транспорт в приложении, либо
tcp-инбаунд рядом.

Панель отдаёт подписку только при наличии заголовка `x-hwid`; без него
возвращает заглушку `0.0.0.0:1` с ремаркой «App not supported» (в
`subscription_settings` включён HWID). Проверять подписку curl'ом нужно с
`-H "x-hwid: …"`, иначе вывод обманчив.

Хосты панели цепляются к узлу через таблицу `hosts_to_nodes`. После пересоздания
узла она пустая, и панель генерирует пустую подписку — лечится
`PATCH /api/hosts` с `{"uuid": ..., "nodes": ["<uuid узла>"]}`.

## Самопроверка туннеля и уведомления

`main.py` (блок `AV-TUNNEL-HEALTH`) раз в `AV_TUNNEL_CHECK_INTERVAL` секунд
(по умолчанию 20) поднимает xray по той же ссылке, что отдаёт пользователям, и
дёргает `generate_204` через SOCKS. Результат пишется в `av_tunnel_health`,
сводка — `GET /api/health/tunnel`. Три неудачи подряд открывают алерт
`tunnel:<адрес>`, восстановление закрывает его и создаёт событие «Туннель снова
работает». Xray лежит в `/app/data/bin/xray` (том, переживает пересборку
контейнера); если файла нет — скачивается при старте.

Проверка ходит от служебного пользователя панели `healthcheck`: создаётся сам,
безлимитный, в дефолтном скваде. Его трафик — расход монитора, реальных
клиентов не касается.

Алерты складываются в `admin_alerts` и дублируются на почту `owner_emails` через
SMTP из настроек. Telegram в коде подключён, но с этого сервера
`api.telegram.org` недоступен (таймаут), а `ADMIN_TELEGRAM_BOT_TOKEN` и
`ADMIN_TELEGRAM_CHAT_ID` пустые — канал нерабочий, пока не появится прокси и
токен.

События severity `info` пишутся сразу закрытыми (`resolved_at = ts`): это факт, а
не открытая проблема, и в счётчике открытых алертов они висеть не должны. При
падении ноды создаётся `node:<uuid>`, при подъёме он закрывается и появляется
информационное «Нода … снова онлайн».

## React Native клиент (переезд с Flutter)

`rn_app/` — клиентское приложение на React Native 0.89 + TypeScript. Flutter-версия
в `flutter_ui/` продолжает собираться старым workflow, пока RN не догонит её по функциям.

- Нативное VPN-ядро переехало без правок логики:
  `rn_app/android/app/src/main/java/com/alphavpn/app/` — `AlphaVpnService`, `XrayCore`,
  `XrayConfig`, `NativeApi`, `SplitTunnel`, `VpnWidget`, `VpnTileService`, `UpdateInstaller`,
  `AutoConnectReceiver`, `TokenStore`, `InstallResultReceiver`, `QuestReminder`, `CrashLog`.
- От Flutter зависел только `MainActivity`. Его тело `when` перенесено в `VpnBridge.kt`
  механически: `result.success` → `promise.resolve`, `result.error` → `promise.reject3`,
  вызовы Activity (`startActivity`, `requestPermissions`, `runOnUiThread`) → интерфейс `Host`.
- Мост наружу: один `@ReactMethod call(method, params)` в `VpnModule.kt`. Список команд —
  `src/native/methods.ts` (генерируется из блока `dispatch`), обёртка — `src/native/index.ts`.
  События ядра идут в `alphavpnEvent`.
- Сборка: `.github/workflows/build-rn.yml` — Java 17, Node 22, Xray AAR `v26.12.2`,
  подпись `ci/debug.keystore`, `versionCode` = номер запуска CI, пакет `com.alphavpn.app`.
  Ключ и пакет совпадают с Flutter-сборкой, поэтому обновление встаёт поверх.
- Первая сборка APK (2026-12-19) вскрыла, что перенос тела `when` был неполным:
  не хватало `when (method)`, часть веток ещё звала `intent` из Activity и
  `methods.invokeMethod` из Flutter-моста, `probeThroughSocks` остался в `MainActivity`.
  Всё это исправлено, сборка зелёная; прогресс обновления теперь идёт событием
  `updateEvent` (`progress` с `done`/`total`, `error` с `message`).
- `minSdk` в `rn_app/android/build.gradle` — 29: меньше не даёт `hev-socks5-tunnel.aar`,
  и это совпадает с Flutter-сборкой. Токен лежит в `EncryptedSharedPreferences`,
  поэтому нужна зависимость `androidx.security:security-crypto`.
- В RN 0.89 `getCurrentActivity()` у модуля `protected` — активность берём как
  `reactContext.currentActivity`.
- `versionCode` RN-сборки — `1000 + номер запуска workflow`. Без смещения APK получал
  код 3 и не вставал поверх Flutter-сборки (у неё код равен номеру запуска `build.yml`,
  сейчас 87–91): Android отказывает в установке более старой версии.
- RN-сборка кладёт APK в prerelease `alphavpn-rn-<versionCode>` — так же, как Flutter
  в `alphavpn-no-account-<номер>`. Дальше публикация на сервер и правка `version.json`
  остаются ручными, как и раньше: CI сервер не трогает.
- Экраны RN: главная, серверы, квесты, настройки — вкладки; аккаунт, вход/регистрация,
  тарифы, исключения, поддержка, журнал, онбординг — поверх вкладок через `src/nav`
  (`push({name})`, `pop()`), без внешней навигации. Новый экран: добавить в `Route`,
  `routeTitle` и `src/nav/Routes.tsx`.
- `last_link` отдаёт ссылку узла (`last_source_link`), а `last_config` — собранный
  Xray-конфиг: их нельзя путать, иначе выбранный сервер не отмечается, а «Подключить»
  на чистой установке падает с «Нет сохранённого сервера».
- `useAccount` — общий стор с подписчиками: оплата, вход и выход видны всем экранам сразу.
- В манифесте обязателен `<queries>` для ACTION_MAIN/LAUNCHER, иначе Android 11+
  показывает в «Исключениях» почти пустой список приложений.
- Данные подписки берутся из `refresh` (не из `bootstrap`: там только `connected`).
- Ответы моста конвертируются `resolveAny`; неподдерживаемые типы (ByteArray, Set)
  приводятся к строке/списку, чтобы не ронять процесс.
- Публикация RN-сборки на сайт — `ci/publish_rn_release.sh <tag>`: кладёт arm64 в
  `alphavpn.apk`, armv7 в `alphavpn-armv7.apk`, сверяет sha256 и переписывает `version.json`.
  Только после этого обновление приходит в приложение само. `DRY_RUN=1` показывает план,
  `REQUIRED=false` делает обновление необязательным.
- Проверка обновлений — `src/update/`: манифест `https://alphavpnshop.ru/download/version.json`
  и `app-config.json`, сравнение с `app_version`, выбор 32-битного файла по ABI,
  предзагрузка через `update_prefetch`, установка через `update_install`.
  Прогресс приходит событием `updateEvent`. Манифест публикуется отдельно от CI,
  поэтому новая сборка в манифест сама не попадает.
- Добавляя команду, правьте `VpnBridge.kt` и перегенерируйте `src/native/methods.ts`.
- `promise.resolve` не принимает Kotlin `Map`/`List`: падает с
  `Cannot convert argument of type class java.util.LinkedHashMap` и роняет процесс
  на вызывающем потоке (было причиной мгновенного закрытия приложения). В мосту
  используйте `resolveAny()` из `PromiseResolve.kt` — она конвертирует в нативные структуры.
- Один APK на все ABI весил 205 МБ: Xray тянет ~34 МБ `.so` на каждую архитектуру.
  Сборка идёт `splits.abi` по `arm64-v8a` и `armeabi-v7a` (`universalApk false`),
  `reactNativeArchitectures` в `gradle.properties` — те же две.
- Падение до первого экрана разбирается по `Download/alphavpn-crash.txt`: `CrashDump`
  пишет метки фаз (`application.onCreate`, `react native загружен`, `activity.onCreate`)
  и стектрейс; JS вызывает `boot_ok` после первого рендера и `boot_fail` при падении.
- Deep link `alphavpn://` объявлен в манифесте; разбор — `VpnBridge.handleDeepLink`,
  из JS вызывается как `handle_deep_link` с `{url}`.

## Реклама в клиенте

Start.io (`com.startapp:inapp-sdk:5.5.2`) — только ролик за вознаграждение по кнопке
пользователя, квесты. Splash и return-ads выключены в манифесте (`RETURN_ADS_ENABLED=false`),
App ID `211383286` лежит там же как `com.startapp.sdk.APPLICATION_ID`.
Мост: `ads_init`, `ads_available`, `ads_load_rewarded`, `ads_show_rewarded`, `ads_ready`;
награда подтверждается событием `adEvent: completed` из `VideoListener.onVideoCompleted`.

## Темы оформления

Выбран вариант 4 («смешанный»): тёмная тема с красным акцентом и светлая, обе в
`src/theme/theme.ts`. Переключение — `useTheme()` из `src/theme/ThemeProvider.tsx`,
запись идёт в `theme_id` SharedPreferences «alphavpn_ui»: `0` — тёмная, `1` — светлая.
Отдельного списка палитр больше нет: два значения заменяют восемь «техно».

## Варианты дизайна

Прототипы лежат в `rn_app/design/`: `techno/` — вариант 1 (приборный, 8 палитр),
`clean/` — вариант 2 (спокойный, две темы), `green/` — вариант 3 (по мотивам Jump VPN:
белый фон, зелёный акцент, плоские серые карточки, крупный круг, нижнее меню с
«таблеткой» у активной вкладки) и `mix/` — вариант 4, смесь Jump (структура экранов,
светлая тема, чипы) и HIRO VPN (тёмный фон, красный акцент, тонкое кольцо, широкий
заголовочный шрифт, белая рекламная карточка, секции с линейкой). Корень `design/` —
страница выбора варианта. Все варианты — статические страницы, открываются через
`python3 -m http.server`; параметр `?theme=` переключает тему сразу.

Вариант 4 перенесён в приложение:

- `App.tsx` — четыре вкладки и нижнее меню, тема и счётчик квестов;
- `src/screens/` — `MainScreen`, `ServersScreen`, `QuestsScreen`, `SettingsScreen`;
- `src/ui/kit.tsx` — карточки, строки, теги, кнопки, переключатель, полоса трафика,
  иконки собраны из простых фигур (без сторонних библиотек);
- `src/vpn/useVpn.ts` — опрос `vpn_status` раз в две секунды, события ядра,
  подключение через `vpn_reconnect` и `disconnect`;
- `src/theme/theme.ts` — токены и `DISPLAY_FONT` (`sans-serif-condensed` на Android);
- `src/data/servers.ts` — заглушка списка серверов до появления нативного метода.

Экраны покрыты `__tests__/Screens.test.tsx`: монтируются без нативного ядра и не падают,
когда бридж отвечает ошибкой.

### Deep links (RN)

Парсер `alphavpn://add`, `alphavpn://ref`, `alphavpn://email-verified` живёт в
`VpnBridge.handleDeepLink`. Точки входа:

- `MainActivity.onCreate` — холодный старт по ссылке: URI кладётся в `VpnBridge.pendingLink`;
- `MainActivity.onNewIntent` + `VpnModule.onNewIntent` — ссылка в работающем приложении;
- JS вызывает `take_deep_link` при старте и при `AppState` → `active`, забирая `pendingLink`.

Без этих трёх мест ссылки из письма и кабинета открывали приложение и ничего не делали.

### Прочее в App.tsx

- `app-config.json` → `maintenance` рисуется баннером над вкладками (`useUpdate()`), как в Flutter.
- Тумблер «Автоподключение» реально поднимает туннель при запуске (`auto_connect_get` + `last_link` + `connect`).
- `take_deep_link` и `auto_connect_get` — часть контракта моста, см. `src/native/methods.ts`.

### Квесты: как они реально работают

Сервер (`/api/quests`, `/api/quests/claim`) начисляет часы **только к активному доступу**:
у гостя без пробного доступа любой `claim` отвечает 409 «Сначала активируйте подписку или
пробный доступ». Поэтому экран квестов обязан предлагать `guest` (пробный доступ на 3 дня),
иначе кнопки «выполнить» ведут в ошибку.

Каждый квест выполняется действием, как во Flutter:

- `ad` → `ads_show_rewarded` → ждём событие `{adEvent: 'completed'}` → `quest_claim`;
- `share` → `share_text` → `quest_claim`;
- `telegram` → `open_url` на `t.me/alphavpnshop` → `quest_claim`;
- `review` → `open_url` на `market://details?id=com.alphavpn.app` → `quest_claim`;
- остальные (например `daily`) → сразу `quest_claim`.

`ads_show_rewarded` резолвится, когда показ **начался**, а не когда ролик досмотрен:
награду выдаём только по событию `completed` (иначе закрытый на второй секунде ролик
приносил часы или ошибку сервера).

### Start.io

`StartAppSDK.init` вызывается только с главного потока (`host.runOnUi`): из потока JS
инициализация падала в catch, и реклама не грузилась никогда. `ads_init` резолвится после
инициализации, `AdsBridge.init` идемпотентен. `StartAppAd` создаётся с контекстом Activity
(`host.activity()`), иначе SDK не может открыть экран ролика.

Каждый шаг (`инициализирован`, `ролик загружен`, `не загрузился: <причина>`, `показ начался`)
пишется в журнал событий приложения. Пустое заполнение повторяется до трёх раз с паузой.
Перед показом JS ждёт `loaded`/`failed` до 15 секунд (`AD_LOAD_TIMEOUT_MS`), поэтому нажатие
на квест «ролик» больше не упирается в «Ролик ещё не загружен».

### Квесты и сессия

`/api/quests` считает гостём любого, чей токен не прошёл `auth.get_session_user`
(истёк срок, почта не подтверждена, аккаунт заблокирован). `quest_quests` поэтому возвращает
`has_token`: если токен есть, а `signed_in=false`, экран квестов показывает плашку «сессия
истекла» и кнопку «Войти заново» (`logout` → вход), а не тупиковое «войдите в аккаунт».

### Флаги стран

`describeServer` отдаёт `flag` — эмодзи-флаг из имени узла, либо собранный из кода страны
(«DE · Франкфурт» → 🇩🇪). Раньше флаг вырезался, и в списке серверов оставались буквы «SE».

### Тест-обход кнопок

`rn_app/__tests__/Sweep.test.tsx` открывает все вкладки, нажимает каждую кнопку/тумблер
(больше 100 нажатий) и падает, если нажатие бросило исключение или вызвало метод без имени.
Это ловит «кнопки в никуда» без ручного тыканья.
