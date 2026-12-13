# ALPHAVPN для Android

Нативный клиент: вход по email/паролю сайта → подписка Remnawave (с заголовками HWID) → VPN через Xray + hev-socks5-tunnel.

## Как получить APK
1. Создайте репозиторий на GitHub и загрузите в него **содержимое** этой папки (скрытая папка `.github` обязательна).
2. Вкладка **Actions → Build APK → Run workflow** (или просто push).
3. Через 8–15 минут в Artifacts появится `AlphaVPN-debug-apk` — внутри `.apk`. Установите на телефон.
4. Если сборка красная — откройте лог упавшего шага и пришлите его.

## Как это работает
- `Api.kt` — `/api/auth/login`, `/api/account/orders`, загрузка подписки (x-hwid, x-device-os, x-ver-os, x-device-model).
- `XrayConfig.kt` — vless-ссылка → JSON-конфиг Xray (tcp/ws/grpc/xhttp/httpupgrade, tls/reality).
- `AlphaVpnService.kt` — `VpnService`: Xray (SOCKS 127.0.0.1:10808) + hev-socks5-tunnel читает TUN.
- Каждая установка занимает один слот лимита устройств; лишнее удаляется в кабинете на сайте.

## Ограничения первой версии
- Только vless (другие протоколы подписки пропускаются).
- IPv6 не туннелируется.
- Нет уведомления в шторке и автоподключения.
