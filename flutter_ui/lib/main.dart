import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'account_center.dart'; // 3.5.0 in-app account

void main() => runApp(const AlphaVpnApp());

const native = MethodChannel('alphavpn/native');
const bg = Color(0xFF11151B), panel = Color(0xFF1B222B), cyan = Color(0xFF9AAFC2), muted = Color(0xFFADB7C2), violet = Color(0xFF8F9EAE), line = Color(0xFF303A45);

class AlphaVpnApp extends StatelessWidget {
  const AlphaVpnApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'AlphaVPN',
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: bg, fontFamily: 'Roboto',
      navigationBarTheme: const NavigationBarThemeData(height: 72, backgroundColor: Color(0xFF171D25), indicatorColor: Color(0xFF344252), labelTextStyle: MaterialStatePropertyAll(TextStyle(fontSize: 10, fontWeight: FontWeight.w800))),
      inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: Color(0xFF111827), hintStyle: TextStyle(color: muted), labelStyle: TextStyle(color: muted), enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(16)), borderSide: BorderSide(color: line)), focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(16)), borderSide: BorderSide(color: cyan, width: 1.4))),
      colorScheme: const ColorScheme.dark(primary: cyan, secondary: violet, surface: panel), useMaterial3: true),
    home: const Home(),
  );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  static const events = EventChannel('alphavpn/events');
  bool loading = true, busy = false, connected = false, guest = false, loggedOut = false, showPassword = false;
  String access = 'Проверяем доступ…', traffic = '—', usage = '—', expiry = '—', accountEmail = '';
  String? error;
  int tab = 0, selected = 0;
  int? latency;
  Set<String> favorites = {};
  bool showFavoritesOnly = false;
  bool killAlwaysOn = false, killLockdown = false;
  String logs = 'Загрузка журнала…';
  Stopwatch? sessionClock;
  Timer? sessionTicker;
  Duration sessionDuration = Duration.zero;
  List<Map<String, dynamic>> servers = [];
  final email = TextEditingController(), password = TextEditingController(), serverSearch = TextEditingController();
  StreamSubscription<dynamic>? vpnEvents;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    vpnEvents = events.receiveBroadcastStream().listen((e) {
      if (!mounted || e is! Map) return;
      final active = e['connected'] == true;
      if (active) startSessionClock(); else stopSessionClock();
      setState(() {
        connected = active;
        if (e['emailVerified'] == true) tab = 3;
        if (e['error'] != null) error = e['error'].toString();
      });
    }, onError: (Object e) {
      if (mounted) setState(() { connected = false; error = 'Ошибка связи с VPN-службой: $e'; });
    });
    loadFavorites();
    refreshSecurityStatus();
    refreshLogs();
    bootstrap();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      syncVpnState();
    }
  }

  Future<void> syncVpnState() async {
    try {
      final status = await native.invokeMapMethod<String, dynamic>('vpn_status') ?? {};
      final active = status['connected'] == true;
      if (active) {
        startSessionClock();
      } else {
        stopSessionClock();
      }
      if (mounted && connected != active) setState(() => connected = active);
    } catch (e) {
      if (mounted) setState(() => error = 'Не удалось проверить состояние VPN: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    vpnEvents?.cancel();
    sessionTicker?.cancel();
    email.dispose();
    password.dispose();
    serverSearch.dispose();
    super.dispose();
  }

  Future<void> bootstrap() async {
    try {
      // Android 13+ asks once so the ongoing VPN notification can appear in the drawer.
      await native.invokeMethod('request_notification_permission');
      final s = await native.invokeMapMethod<String, dynamic>('bootstrap') ?? {};
      connected = s['connected'] == true;
      if (connected) startSessionClock();
      await refresh();
      await showFirstRunGuide();
    } catch (e) { if (mounted) setState(() { error = e.toString(); loading = false; }); }
  }

  Future<void> showFirstRunGuide() async {
    try {
      final seen = await native.invokeMethod<bool>('onboarding_seen') ?? false;
      final verified = await native.invokeMethod<bool>('verification_link') ?? false;
      if (verified && mounted) {
        setState(() { tab = 3; });
      }
      if (seen || !mounted) return;
      const pages = <Map<String, String>>[
        {'title': 'Добро пожаловать в AlphaVPN', 'body': 'Это короткая инструкция. Покажем, как получить доступ и подключиться к защищённой сети.'},
        {'title': 'Получите доступ', 'body': 'Можно начать с бесплатного гостевого доступа или создать аккаунт в разделе «Кабинет». Для покупки подписки сначала подтвердите email.'},
        {'title': 'Выберите сервер', 'body': 'Откройте раздел «Серверы» и выберите подходящую локацию. Избранные серверы можно сохранить.'},
        {'title': 'Подключитесь', 'body': 'На главном экране нажмите единственную кнопку подключения и разрешите создание VPN-подключения Android.'},
        {'title': 'Готово', 'body': 'Состояние VPN, длительность сессии и трафик доступны на главном экране. Настройки и журнал находятся в соответствующих разделах.'},
      ];
      var index = 0;
      await showDialog<void>(context: context, barrierDismissible: false, builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          backgroundColor: panel,
          title: Text(pages[index]['title']!, style: const TextStyle(fontWeight: FontWeight.w800)),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ШАГ ${index + 1} ИЗ ${pages.length}', style: const TextStyle(color: cyan, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1)),
            const SizedBox(height: 12),
            Text(pages[index]['body']!, style: const TextStyle(color: muted, height: 1.45)),
            const SizedBox(height: 18),
            Row(children: List.generate(pages.length, (i) => Expanded(child: Container(
              height: 4, margin: const EdgeInsets.only(right: 4),
              decoration: BoxDecoration(color: i <= index ? cyan : line, borderRadius: BorderRadius.circular(4)),
            )))),
          ]),
          actions: [
            TextButton(onPressed: () async {
              await native.invokeMethod('onboarding_mark_seen');
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            }, child: const Text('Пропустить')),
            if (index > 0) TextButton(onPressed: () => update(() => index--), child: const Text('Назад')),
            FilledButton(onPressed: () async {
              if (index < pages.length - 1) { update(() => index++); }
              else {
                await native.invokeMethod('onboarding_mark_seen');
                if (dialogContext.mounted) Navigator.pop(dialogContext);
              }
            }, child: Text(index == pages.length - 1 ? 'Начать' : 'Далее')),
          ],
        ),
      ));
    } catch (_) {}
  }

  Future<void> refreshSecurityStatus() async {
    try {
      final status = await native.invokeMapMethod<String, dynamic>('kill_switch_status') ?? {};
      if (!mounted) return;
      setState(() {
        killAlwaysOn = status['alwaysOn'] == true;
        killLockdown = status['lockdown'] == true;
      });
    } catch (_) {}
  }

  Future<void> openKillSwitchSettings() async {
    try {
      await native.invokeMethod('open_kill_switch_settings');
    } catch (e) {
      if (mounted) setState(() => error = 'Не удалось открыть настройки Android: $e');
    }
  }

  Future<void> refreshLogs() async {
    try {
      final value = await native.invokeMethod<String>('logs_get');
      if (mounted) setState(() => logs = value ?? 'Журнал пуст.');
    } catch (e) {
      if (mounted) setState(() => logs = 'Не удалось загрузить журнал: $e');
    }
  }

  Future<void> clearLogs() async {
    await native.invokeMethod('logs_clear');
    await refreshLogs();
  }

  Future<void> loadFavorites() async {
    try {
      final values = await native.invokeListMethod<String>('favorites_get') ?? [];
      if (mounted) setState(() => favorites = values.toSet());
    } catch (_) {}
  }

  Future<void> toggleFavorite(String name) async {
    final next = Set<String>.from(favorites);
    if (!next.add(name)) next.remove(name);
    setState(() => favorites = next);
    try { await native.invokeMethod('favorites_set', {'values': next.toList()}); }
    catch (e) { if (mounted) setState(() => error = 'Не удалось сохранить избранное: $e'); }
  }

  void startSessionClock() {
    if (sessionClock != null) return;
    sessionClock = Stopwatch()..start();
    sessionTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && sessionClock != null) setState(() => sessionDuration = sessionClock!.elapsed);
    });
  }

  void stopSessionClock() {
    sessionClock?.stop();
    sessionClock = null;
    sessionTicker?.cancel();
    sessionTicker = null;
    if (mounted) setState(() => sessionDuration = Duration.zero);
  }

  String get sessionLabel {
    final h = sessionDuration.inHours.toString().padLeft(2, '0');
    final m = (sessionDuration.inMinutes % 60).toString().padLeft(2, '0');
    final sec = (sessionDuration.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$sec';
  }

  Future<void> refresh() async {
    if (mounted) setState(() { loading = true; error = null; });
    try {
      final d = await native.invokeMapMethod<String, dynamic>('refresh') ?? {};
      if (!mounted) return;
      final isActive = d['connected'] == true;
      if (isActive) startSessionClock(); else stopSessionClock();
      setState(() {
        servers = (d['servers'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        if (selected >= servers.length) selected = 0;
        access = d['access']?.toString() ?? 'Доступ не загружен';
        traffic = d['traffic']?.toString() ?? '—'; usage = d['usage']?.toString() ?? '—';
        expiry = d['expiry']?.toString() ?? '—'; accountEmail = d['email']?.toString() ?? ''; guest = d['guest'] == true; loggedOut = false;
        connected = isActive; loading = false;
      });
    } catch (e) { if (mounted) setState(() { error = e.toString(); access = 'Доступ не загружен'; loading = false; }); }
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() { busy = true; error = null; });
    try { await task(); } catch (e) { if (mounted) setState(() => error = e.toString()); }
    if (mounted) setState(() => busy = false);
  }

  Future<void> login() => run(() async {
    await native.invokeMethod('login', {'email': email.text.trim(), 'password': password.text});
    await refresh();
  });
  Future<void> activateGuest() => run(() async { await native.invokeMethod('guest'); if (mounted) setState(() { guest = true; loggedOut = false; }); await refresh(); });
  Future<void> retryGuest() => run(() async { await refresh(); });
  Future<void> logout() => run(() async {
    await native.invokeMethod('logout');
    if (!mounted) return;
    setState(() {
      tab = 0;
      connected = false;
      guest = false;
      loggedOut = true;
      accountEmail = '';
      servers = [];
      access = 'Войдите в аккаунт или получите бесплатный доступ';
      traffic = '—';
      usage = '—';
      expiry = '—';
      loading = false;
      error = null;
    });
  });
  Future<void> toggle() => run(() async {
    // Do not trust a possibly stale Flutter flag: the foreground VPN service
    // is the source of truth, especially after returning from Android notifications.
    final status = await native.invokeMapMethod<String, dynamic>('vpn_status') ?? {};
    final serviceActive = status['connected'] == true;
    if (mounted && connected != serviceActive) setState(() => connected = serviceActive);
    if (serviceActive) {
      await native.invokeMethod('disconnect');
      if (mounted) setState(() => connected = false);
      stopSessionClock();
      return;
    }
    if (servers.isEmpty) throw Exception('Сначала войдите или получите бесплатный доступ');
    final response = await native.invokeMethod('connect', {'link': servers[selected]['link']});
    if (response == 'permission_required') return;
    // The service event changes the UI only after the TUN tunnel is established.
  });
  Future<void> ping() => run(() async {
    final ms = await native.invokeMethod<int>('ping');
    if (mounted) setState(() => latency = ms);
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Container(
      decoration: const BoxDecoration(color: bg),
      child: SafeArea(child: loading && servers.isEmpty
        ? const Center(child: CircularProgressIndicator(color: cyan))
        : IndexedStack(index: tab, children: [dashboard(), serverPage(), accessPage(), profilePage(), settingsPage()])),
    ),
    bottomNavigationBar: NavigationBar(
      height: 66, backgroundColor: const Color(0xFF171D25), indicatorColor: const Color(0xFF344252), elevation: 0,
      selectedIndex: tab, onDestinationSelected: (v) => setState(() => tab = v),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Главная'),
        NavigationDestination(icon: Icon(Icons.public_rounded), label: 'Серверы'),
        NavigationDestination(icon: Icon(Icons.shield_rounded), label: 'Доступ'),
        NavigationDestination(icon: Icon(Icons.person_rounded), label: 'Кабинет'),
        NavigationDestination(icon: Icon(Icons.settings_rounded), label: 'Настройки'),
      ]),
  );

  Widget header() => Padding(
    padding: const EdgeInsets.fromLTRB(2, 8, 2, 13),
    child: Row(children: [
      Container(width: 46, height: 46, decoration: BoxDecoration(borderRadius: BorderRadius.circular(15),
        color: const Color(0xFF2A3541)),
        child: const Icon(Icons.bolt_rounded, color: Color(0xFF06121B), size: 29)),
      const SizedBox(width: 12),
      const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('ALPHA VPN', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, letterSpacing: 1.8)),
        SizedBox(height: 2), Text('YOUR PRIVATE NETWORK', style: TextStyle(fontSize: 8, color: muted, letterSpacing: 2.0, fontWeight: FontWeight.w700)),
      ])),
      Container(decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(13), border: Border.all(color: line)),
        child: IconButton(onPressed: refresh, tooltip: 'Обновить', icon: const Icon(Icons.refresh_rounded, color: muted, size: 20))),
    ]),
  );

  Widget dashboard() => LayoutBuilder(builder: (context, constraints) {
    final compact = constraints.maxWidth < 370 || constraints.maxHeight < 620;
    final buttonSize = (constraints.maxHeight * (compact ? .27 : .30)).clamp(132.0, 174.0).toDouble();
    return Padding(
      padding: EdgeInsets.fromLTRB(18, compact ? 4 : 9, 18, compact ? 5 : 10),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          header(),
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(connected ? 'Вы под защитой' : 'Безопасное подключение',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: compact ? 19 : 22, fontWeight: FontWeight.w800, letterSpacing: -.4)),
              const SizedBox(height: 3),
              Text(connected ? 'VPN-туннель активен' : 'Подключитесь к частной сети',
                style: const TextStyle(fontSize: 11, color: muted)),
            ])),
            _statusBadge(),
          ]),
          Center(child: GestureDetector(
            onTap: busy ? null : toggle,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: buttonSize, height: buttonSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: connected ? const Color(0xFF263B38) : const Color(0xFF263341),
                border: Border.all(color: connected ? const Color(0xFF6D9A88) : const Color(0xFF60778D), width: 1.5),
              ),
              child: Container(
                margin: const EdgeInsets.all(9),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withOpacity(.10))),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(connected ? Icons.lock_rounded : Icons.power_settings_new_rounded,
                    size: compact ? 36 : 42, color: const Color(0xFFE5EBF0)),
                  const SizedBox(height: 8),
                  Text(connected ? 'ОТКЛЮЧИТЬ' : 'ПОДКЛЮЧИТЬ',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .7)),
                  if (connected) ...[
                    const SizedBox(height: 4),
                    Text(sessionLabel, style: const TextStyle(fontSize: 10, color: muted)),
                  ],
                ]),
              ),
            ),
          )),
          Row(children: [
            Expanded(child: _metricTile('ЛОКАЦИЯ', servers.isEmpty ? 'Нет сервера' :
              (servers[selected]['name']?.toString() ?? 'Сервер'), Icons.public_rounded,
              () => setState(() => tab = 1))),
            const SizedBox(width: 9),
            Expanded(child: _metricTile('ОТКЛИК API', latency == null ? '—' : '$latency мс',
              Icons.speed_rounded, ping)),
          ]),
          _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: Text('ВАШ ДОСТУП', style: TextStyle(fontSize: 10, color: muted, fontWeight: FontWeight.w800, letterSpacing: .8))),
              Text(connected ? 'СЕССИЯ АКТИВНА' : 'ALPHAVPN',
                style: const TextStyle(fontSize: 9, color: muted, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 8),
            Text(access, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: _miniStat('ТРАФИК', traffic)),
              Container(width: 1, height: 28, color: line),
              Expanded(child: Padding(padding: const EdgeInsets.only(left: 12), child: _miniStat('ОСТАТОК', usage))),
            ]),
          ])),
          if (servers.isEmpty)
            SizedBox(width: double.infinity, height: 42,
              child: FilledButton(onPressed: busy ? null : (guest ? retryGuest : activateGuest),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFF526B80), foregroundColor: Colors.white),
                child: Text(guest ? 'ПОВТОРИТЬ ЗАГРУЗКУ' : 'ПОЛУЧИТЬ БЕСПЛАТНЫЙ ДОСТУП'))),
          if (error != null)
            Text(error!, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFFFB8C0), fontSize: 10)),
        ],
      ),
    );
  });

  Widget _statusBadge() => Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(color: connected ? const Color(0xFF12392F) : const Color(0xFF1B2435), borderRadius: BorderRadius.circular(30), border: Border.all(color: connected ? const Color(0xFF3BD9A4) : line)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.circle, size: 7, color: connected ? const Color(0xFF62E6B2) : const Color(0xFF8493A8)), const SizedBox(width: 6),
      Text(connected ? 'ЗАЩИЩЕНО' : 'OFFLINE', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: .6, color: connected ? const Color(0xFF62E6B2) : muted)),
    ]));

  Widget _metricTile(String label, String value, IconData icon, VoidCallback action, {String? foot}) => _surface(
    InkWell(onTap: action, borderRadius: BorderRadius.circular(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: cyan, size: 20), const SizedBox(height: 12),
      Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 8, color: muted, fontWeight: FontWeight.w900, letterSpacing: .7)),
      const SizedBox(height: 5), Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
      if (foot != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text(foot, style: const TextStyle(fontSize: 9, color: cyan))),
    ])));

  Widget _miniStat(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: const TextStyle(fontSize: 8, color: muted, fontWeight: FontWeight.w800, letterSpacing: .7)),
    const SizedBox(height: 5), Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
  ]);

  Widget serverPage() {
    final filtered = servers.asMap().entries.where((e) {
      final name = e.value['name']?.toString() ?? '';
      return name.toLowerCase().contains(serverSearch.text.trim().toLowerCase()) && (!showFavoritesOnly || favorites.contains(name));
    }).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 18), children: [
      header(), const SizedBox(height: 8), _eyebrow('PRIVATE NETWORK'), const SizedBox(height: 5),
      const Text('Выберите локацию', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: -.7)),
      const SizedBox(height: 6), Text('${servers.length} серверов доступно для подключения', style: const TextStyle(color: muted, fontSize: 12)),
      const SizedBox(height: 18),
      TextField(controller: serverSearch, onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded, color: cyan), hintText: 'Страна или название сервера', contentPadding: EdgeInsets.symmetric(vertical: 15))),
      const SizedBox(height: 12),
      Row(children: [
        ChoiceChip(label: Text('Все ${servers.length}'), selected: !showFavoritesOnly, onSelected: (_) => setState(() => showFavoritesOnly = false)),
        const SizedBox(width: 8), ChoiceChip(label: Text('Избранное ${favorites.length}'), selected: showFavoritesOnly, avatar: const Icon(Icons.star_rounded, size: 16), onSelected: (_) => setState(() => showFavoritesOnly = true)),
      ]),
      const SizedBox(height: 10),
      if (connected) _surface(const Row(children: [Icon(Icons.info_outline_rounded, color: cyan, size: 18), SizedBox(width: 9), Expanded(child: Text('Чтобы сменить локацию, сначала отключите VPN.', style: TextStyle(color: muted, fontSize: 11)))])),
      if (servers.isEmpty) _surface(Column(children: [
        const Icon(Icons.public_off_rounded, color: muted, size: 32), const SizedBox(height: 10),
        Text(guest ? 'Загружаем гостевые локации…' : 'Сначала войдите или получите бесплатный доступ', textAlign: TextAlign.center, style: const TextStyle(color: muted, fontSize: 13)),
        const SizedBox(height: 10), OutlinedButton(onPressed: refresh, child: const Text('ОБНОВИТЬ')),
      ])),
      if (filtered.isEmpty && servers.isNotEmpty) _surface(const Text('Ничего не найдено. Измените запрос или фильтр.', style: TextStyle(color: muted, fontSize: 13))),
      ...filtered.map((entry) {
        final i = entry.key, name = entry.value['name']?.toString() ?? 'Сервер', chosen = i == selected;
        return Padding(padding: const EdgeInsets.only(bottom: 9), child: _surface(InkWell(
          onTap: connected ? null : () => setState(() => selected = i), borderRadius: BorderRadius.circular(17),
          child: Row(children: [
            Container(width: 48, height: 48, decoration: BoxDecoration(color: chosen ? cyan.withOpacity(.13) : const Color(0xFF1B2639), borderRadius: BorderRadius.circular(15), border: Border.all(color: chosen ? cyan.withOpacity(.5) : line)), child: Icon(Icons.language_rounded, color: chosen ? cyan : muted, size: 24)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4), Text(chosen ? 'ТЕКУЩИЙ ВЫБОР' : (connected ? 'ОТКЛЮЧИТЕ VPN ДЛЯ СМЕНЫ' : 'ДОСТУПЕН'), style: TextStyle(fontSize: 8, letterSpacing: .7, color: chosen ? cyan : muted, fontWeight: FontWeight.w800)),
            ])),
            IconButton(onPressed: () => toggleFavorite(name), icon: Icon(favorites.contains(name) ? Icons.star_rounded : Icons.star_border_rounded, color: favorites.contains(name) ? const Color(0xFFFFD166) : muted)),
            Icon(chosen ? Icons.check_circle_rounded : Icons.chevron_right_rounded, color: chosen ? cyan : muted),
          ]),
        )));
      }),
      if (error != null) _errorPanel(),
    ]);
  }

  Widget accessPage() => ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 20), children: [
    header(), const SizedBox(height: 8), _eyebrow('SUBSCRIPTION'), const SizedBox(height: 5),
    const Text('Ваш доступ', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -.7)), const SizedBox(height: 16),
    _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Container(width: 42, height: 42, decoration: BoxDecoration(color: cyan.withOpacity(.13), borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.verified_user_rounded, color: cyan)), const SizedBox(width: 11), Expanded(child: Text(access, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)))]),
      const SizedBox(height: 18), Row(children: [Expanded(child: _miniStat('ИСПОЛЬЗОВАНО', traffic)), Expanded(child: _miniStat('ОСТАТОК', usage))]),
      const SizedBox(height: 16),
      if (usage.endsWith('%')) ...[
        ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: (1 - ((double.tryParse(usage.replaceAll('%', '')) ?? 0) / 100)).clamp(0.0, 1.0), minHeight: 8, backgroundColor: line, color: cyan)),
        const SizedBox(height: 15),
      ],
      Container(height: 1, color: line), const SizedBox(height: 14),
      Row(children: [const Icon(Icons.event_available_rounded, color: cyan, size: 19), const SizedBox(width: 9), const Expanded(child: Text('Действует до', style: TextStyle(color: muted, fontSize: 12))), Flexible(child: Text(expiry, textAlign: TextAlign.end, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)))]),
      const SizedBox(height: 13), Row(children: [const Icon(Icons.timer_outlined, color: cyan, size: 19), const SizedBox(width: 9), const Expanded(child: Text('Время текущей сессии', style: TextStyle(color: muted, fontSize: 12))), Text(connected ? sessionLabel : '—', style: const TextStyle(color: cyan, fontWeight: FontWeight.w900))]),
      const SizedBox(height: 16), Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: refresh, icon: const Icon(Icons.refresh_rounded, size: 17), label: const Text('ОБНОВИТЬ'))),
        const SizedBox(width: 9), Expanded(child: OutlinedButton.icon(onPressed: () => setState(() => tab = 1), icon: const Icon(Icons.public_rounded, size: 17), label: const Text('СЕРВЕРЫ'))),
      ]),
    ])),
    if (guest) ...[const SizedBox(height: 12), _surface(const Row(children: [Icon(Icons.card_giftcard_rounded, color: cyan), SizedBox(width: 10), Expanded(child: Text('Вы используете бесплатный гостевой доступ. Войдите в аккаунт для управления покупками.', style: TextStyle(color: muted, fontSize: 12)))]))],
    const SizedBox(height: 12), _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _eyebrow('CONNECTION CHECK'), const SizedBox(height: 8), const Text('Диагностика API', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      const SizedBox(height: 5), const Text('Время ответа API AlphaVPN. Это не пинг выбранной VPN-локации.', style: TextStyle(color: muted, fontSize: 11)),
      const SizedBox(height: 10), SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: busy ? null : ping, icon: const Icon(Icons.speed_rounded), label: Text(latency == null ? 'ПРОВЕРИТЬ API' : 'ПОВТОРИТЬ • $latency мс'))),
    ])),
    if (error != null) _errorPanel(),
  ]);

  Widget profilePage() => AccountCenter(email: accountEmail, guest: guest, connected: connected, hasSubscription: !guest && servers.isNotEmpty, onAccountChanged: refresh);

  Widget settingsPage() => ListView(
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
    children: [
      header(),
      const SizedBox(height: 8),
      const Text('Настройки', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
      const SizedBox(height: 14),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.shield_outlined, color: cyan, size: 25),
          const SizedBox(width: 10),
          const Expanded(child: Text('Kill Switch Android', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          Icon(killAlwaysOn && killLockdown ? Icons.verified_rounded : Icons.info_outline_rounded,
            color: killAlwaysOn && killLockdown ? const Color(0xFF7DB69B) : muted),
        ]),
        const SizedBox(height: 9),
        Text(killAlwaysOn && killLockdown
          ? 'Постоянный VPN и блокировка трафика без VPN включены.'
          : 'Системная защита пока не подтверждена. Включите обе опции в настройках Android.',
          style: const TextStyle(color: muted, fontSize: 12)),
        const SizedBox(height: 12),
        _securityLine('Постоянно включённый VPN', killAlwaysOn),
        const SizedBox(height: 7),
        _securityLine('Блокировать соединения без VPN', killLockdown),
        const SizedBox(height: 12),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: openKillSwitchSettings,
          icon: const Icon(Icons.open_in_new_rounded),
          label: const Text('ОТКРЫТЬ НАСТРОЙКИ ANDROID'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF526B80), foregroundColor: Colors.white),
        )),
        SizedBox(width: double.infinity, child: TextButton.icon(
          onPressed: refreshSecurityStatus,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Проверить статус'),
        )),
        const Text('В системных настройках выберите AlphaVPN как постоянный VPN и включите блокировку соединений без VPN. Названия пунктов могут отличаться в зависимости от версии Android.',
          style: TextStyle(color: muted, fontSize: 11)),
      ])),
      const SizedBox(height: 12),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.receipt_long_rounded, color: cyan, size: 24),
          const SizedBox(width: 10),
          const Expanded(child: Text('Журнал событий', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          IconButton(onPressed: refreshLogs, tooltip: 'Обновить', icon: const Icon(Icons.refresh_rounded)),
        ]),
        const Text('Записи о подключении, отключении и ошибках. Секреты и ссылки доступа не сохраняются.',
          style: TextStyle(color: muted, fontSize: 11)),
        const SizedBox(height: 10),
        Container(
          width: double.infinity, constraints: const BoxConstraints(maxHeight: 250),
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: line)),
          child: SingleChildScrollView(child: SelectableText(logs,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 10, height: 1.4, color: Color(0xFFD0D8E0)))),
        ),
        const SizedBox(height: 9),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: logs));
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Журнал скопирован')));
            },
            icon: const Icon(Icons.copy_rounded, size: 17), label: const Text('КОПИРОВАТЬ'),
          )),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(
            onPressed: () async {
              final confirm = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
                title: const Text('Очистить журнал?'),
                content: const Text('Все сохранённые записи будут удалены.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ОТМЕНА')),
                  FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('ОЧИСТИТЬ')),
                ],
              ));
              if (confirm == true) await clearLogs();
            },
            icon: const Icon(Icons.delete_outline_rounded, size: 17), label: const Text('ОЧИСТИТЬ'),
          )),
        ]),
      ])),
      const SizedBox(height: 10),
      const Text('AlphaVPN • локальная диагностика на этом устройстве',
        textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 10)),
    ],
  );

  Widget _securityLine(String title, bool enabled) => Row(children: [
    Icon(enabled ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
      color: enabled ? const Color(0xFF7DB69B) : muted, size: 18),
    const SizedBox(width: 8),
    Expanded(child: Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
    Text(enabled ? 'ВКЛЮЧЕНО' : 'НЕ ВКЛЮЧЕНО',
      style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800,
        color: enabled ? const Color(0xFF7DB69B) : muted)),
  ]);

  Widget _eyebrow(String text) => Text(text, style: const TextStyle(color: cyan, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 2));

  Widget _surface(Widget child) => Container(padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: panel,
      borderRadius: BorderRadius.circular(17), border: Border.all(color: line)), child: child);

  Widget _errorPanel() => Padding(padding: const EdgeInsets.only(top: 12), child: Container(padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: const Color(0xFF351D2A), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF754054))),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Icon(Icons.warning_amber_rounded, color: Color(0xFFFFA4B8), size: 20), const SizedBox(width: 9),
      Expanded(child: Text(error!, style: const TextStyle(color: Color(0xFFFFC2CE), fontSize: 12))),
      if (guest && servers.isEmpty) IconButton(onPressed: busy ? null : retryGuest, icon: const Icon(Icons.refresh_rounded, color: cyan)),
    ])));

  Widget metric(String title, String value, IconData icon, [VoidCallback? onTap]) => card(InkWell(
    onTap: onTap, borderRadius: BorderRadius.circular(18), child: Padding(padding: const EdgeInsets.all(4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: cyan, size: 24), const SizedBox(height: 12),
      Text(title, style: const TextStyle(fontSize: 10, color: muted, letterSpacing: 1, fontWeight: FontWeight.bold)),
      const SizedBox(height: 5), Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
    ]))));
  Widget card(Widget child) => Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF192F43), Color(0xFF101C2B)]), borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0xFF29485F)), boxShadow: [BoxShadow(color: const Color(0xFF02070D).withOpacity(.24), blurRadius: 18, offset: const Offset(0, 7))]), child: child);
  Widget empty(String text) => Padding(padding: const EdgeInsets.all(18), child: card(Text(text, style: const TextStyle(color: muted, fontSize: 15))));
  Widget errorBox() => Padding(padding: const EdgeInsets.all(16), child: Container(width: double.infinity, padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: const Color(0xFF3A1D29), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF794052))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Row(children: [Icon(Icons.warning_amber_rounded, color: Color(0xFFFFA0B1), size: 19), SizedBox(width: 8),
        Text('СООБЩЕНИЕ', style: TextStyle(color: Color(0xFFFFA0B1), fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1))]),
      const SizedBox(height: 8), Text(error!, style: const TextStyle(color: Color(0xFFFFC1CB), fontSize: 13)),
      if (guest && servers.isEmpty) Align(alignment: Alignment.centerRight, child: TextButton.icon(
        onPressed: busy ? null : retryGuest, icon: const Icon(Icons.refresh_rounded), label: const Text('ПОВТОРИТЬ')),
      ),
    ])));
}
