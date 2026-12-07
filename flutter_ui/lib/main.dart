import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:ui' show FontFeature;

void main() => runApp(const AlphaVpnApp());

const native = MethodChannel('alphavpn/native');
const bg = Color(0xFF070A12), panel = Color(0xFF111827), cyan = Color(0xFF72F0E2), muted = Color(0xFF9BAAC0), violet = Color(0xFF9B8CFF), line = Color(0xFF273349);

class AlphaVpnApp extends StatelessWidget {
  const AlphaVpnApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'AlphaVPN',
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: bg, fontFamily: 'Roboto',
      navigationBarTheme: const NavigationBarThemeData(height: 72, backgroundColor: Color(0xFF0B1020), indicatorColor: Color(0xFF1A3442), labelTextStyle: MaterialStatePropertyAll(TextStyle(fontSize: 10, fontWeight: FontWeight.w800))),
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

class _HomeState extends State<Home> {
  static const events = EventChannel('alphavpn/events');
  bool loading = true, busy = false, connected = false, guest = false, loggedOut = false, showPassword = false;
  String access = 'Проверяем доступ…', traffic = '—', usage = '—', expiry = '—', accountEmail = '';
  String? error;
  int tab = 0, selected = 0;
  int? latency;
  Set<String> favorites = {};
  bool showFavoritesOnly = false;
  Stopwatch? sessionClock;
  Timer? sessionTicker;
  Duration sessionDuration = Duration.zero;
  List<Map<String, dynamic>> servers = [];
  final email = TextEditingController(), password = TextEditingController(), serverSearch = TextEditingController();
  StreamSubscription<dynamic>? vpnEvents;

  @override
  void initState() {
    super.initState();
    vpnEvents = events.receiveBroadcastStream().listen((e) {
      if (!mounted || e is! Map) return;
      final active = e['connected'] == true;
      if (active) startSessionClock(); else stopSessionClock();
      setState(() {
        connected = active;
        if (e['error'] != null) error = e['error'].toString();
      });
    }, onError: (Object e) {
      if (mounted) setState(() { connected = false; error = 'Ошибка связи с VPN-службой: $e'; });
    });
    loadFavorites();
    bootstrap();
  }

  @override
  void dispose() {
    vpnEvents?.cancel();
    sessionTicker?.cancel();
    email.dispose();
    password.dispose();
    serverSearch.dispose();
    super.dispose();
  }

  Future<void> bootstrap() async {
    try {
      final s = await native.invokeMapMethod<String, dynamic>('bootstrap') ?? {};
      connected = s['connected'] == true;
      if (connected) startSessionClock();
      await refresh();
    } catch (e) { if (mounted) setState(() { error = e.toString(); loading = false; }); }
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
    if (connected) { await native.invokeMethod('disconnect'); setState(() => connected = false); stopSessionClock(); return; }
    if (servers.isEmpty) throw Exception('Сначала войдите или получите бесплатный доступ');
    final response = await native.invokeMethod('connect', {'link': servers[selected]['link']});
    if (response == 'permission_required') return;
    // The VPN service emits the connected event only after the tunnel is established.
    // Do not display a false-positive connected state just because startService returned.
  });
  Future<void> ping() => run(() async {
    final ms = await native.invokeMethod<int>('ping');
    if (mounted) setState(() => latency = ms);
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Container(
      decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [Color(0xFF0D1B2A), Color(0xFF070D16), Color(0xFF090F1B)])),
      child: SafeArea(child: loading && servers.isEmpty
        ? const Center(child: CircularProgressIndicator(color: cyan))
        : IndexedStack(index: tab, children: [dashboard(), serverPage(), accessPage(), profilePage()])),
    ),
    bottomNavigationBar: NavigationBar(
      height: 66, backgroundColor: const Color(0xFF09131F), indicatorColor: const Color(0xFF164353), elevation: 0,
      selectedIndex: tab, onDestinationSelected: (v) => setState(() => tab = v),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Главная'),
        NavigationDestination(icon: Icon(Icons.public_rounded), label: 'Серверы'),
        NavigationDestination(icon: Icon(Icons.shield_rounded), label: 'Доступ'),
        NavigationDestination(icon: Icon(Icons.person_rounded), label: 'Профиль'),
      ]),
  );

  Widget header() => Padding(
    padding: const EdgeInsets.fromLTRB(2, 8, 2, 13),
    child: Row(children: [
      Container(width: 46, height: 46, decoration: BoxDecoration(borderRadius: BorderRadius.circular(15),
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [cyan, Color(0xFF3678C8), violet]),
        boxShadow: [BoxShadow(color: cyan.withOpacity(.22), blurRadius: 22, offset: const Offset(0, 7))]),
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
    final compact = constraints.maxWidth < 370;
    return ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 18), children: [
      header(), const SizedBox(height: 6),
      Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(connected ? 'Вы под защитой' : 'Свобода. Без границ.', style: TextStyle(fontSize: compact ? 22 : 25, fontWeight: FontWeight.w900, letterSpacing: -.8)),
          const SizedBox(height: 5), Text(connected ? 'Ваш трафик проходит через VPN' : 'Ваш цифровой мир — под контролем', style: const TextStyle(fontSize: 11, color: muted)),
        ])), _statusBadge(),
      ]),
      const SizedBox(height: 24),
      Center(child: GestureDetector(onTap: busy ? null : toggle, child: AnimatedContainer(
        duration: const Duration(milliseconds: 450), width: compact ? 202 : 226, height: compact ? 202 : 226,
        decoration: BoxDecoration(shape: BoxShape.circle,
          gradient: RadialGradient(radius: .88, colors: connected ? [const Color(0xFF45E6B0), const Color(0xFF176B5B), const Color(0xFF101A28)] : [const Color(0xFF71F0E2), const Color(0xFF216A82), const Color(0xFF111A2B)]),
          border: Border.all(color: connected ? const Color(0xFF70F4C4) : cyan, width: 1.7),
          boxShadow: [BoxShadow(color: (connected ? const Color(0xFF45E6B0) : cyan).withOpacity(.25), blurRadius: 42, spreadRadius: 4)]),
        child: Container(margin: const EdgeInsets.all(11), decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withOpacity(.14))),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(connected ? Icons.lock_rounded : Icons.power_settings_new_rounded, size: 48, color: Colors.white),
            const SizedBox(height: 10), Text(connected ? 'ОТКЛЮЧИТЬ' : 'ПОДКЛЮЧИТЬ', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 1.4)),
            const SizedBox(height: 5), Text(connected ? sessionLabel : 'ЗАЩИТИТЬ СОЕДИНЕНИЕ', style: const TextStyle(fontSize: 8, color: Color(0xFFD4E5F0), letterSpacing: 1)),
          ])),
      ))),
      const SizedBox(height: 24),
      Row(children: [
        Expanded(child: _metricTile('ВЫБРАННАЯ ЛОКАЦИЯ', servers.isEmpty ? 'Нет сервера' : (servers[selected]['name']?.toString() ?? 'Сервер'), Icons.public_rounded, () => setState(() => tab = 1))),
        const SizedBox(width: 10), Expanded(child: _metricTile('ОТКЛИК API', latency == null ? '—' : '$latency мс', Icons.speed_rounded, ping, foot: 'Проверить')),
      ]),
      const SizedBox(height: 12),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [const Icon(Icons.shield_moon_rounded, color: cyan, size: 19), const SizedBox(width: 8),
          const Expanded(child: Text('ВАШ ПЛАН', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.3, color: muted))),
          Text(connected ? 'АКТИВНАЯ СЕССИЯ' : 'ALPHA PROTECTION', style: TextStyle(fontSize: 8, color: connected ? cyan : violet, fontWeight: FontWeight.w900, letterSpacing: .5))]),
        const SizedBox(height: 12), Text(access, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 9),
        Row(children: [Expanded(child: _miniStat('ИСПОЛЬЗОВАНО', traffic)), Container(width: 1, height: 31, color: line), Expanded(child: Padding(padding: const EdgeInsets.only(left: 14), child: _miniStat('ОСТАЛОСЬ', usage)))]),
      ])),
      const SizedBox(height: 12),
      _surface(Row(children: [const Icon(Icons.timer_outlined, color: cyan, size: 20), const SizedBox(width: 10),
        const Expanded(child: Text('Время подключения', style: TextStyle(color: muted, fontSize: 12, fontWeight: FontWeight.w600))),
        Text(connected ? sessionLabel : '00:00:00', style: const TextStyle(fontSize: 16, color: cyan, fontWeight: FontWeight.w900, fontFeatures: [FontFeature.tabularFigures()]))])),
      if (servers.isEmpty) ...[
        const SizedBox(height: 12), SizedBox(height: 50, child: FilledButton.icon(onPressed: busy ? null : (guest ? retryGuest : activateGuest),
          icon: Icon(guest ? Icons.refresh_rounded : Icons.card_giftcard_rounded),
          label: Text(guest ? 'ПОВТОРИТЬ ЗАГРУЗКУ' : 'ПОЛУЧИТЬ БЕСПЛАТНЫЙ ДОСТУП', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: .5)),
          style: FilledButton.styleFrom(backgroundColor: cyan, foregroundColor: const Color(0xFF07131C), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))))),
      ],
      if (error != null) _errorPanel(),
    ]);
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

  Widget profilePage() => ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 20), children: [
    header(), const SizedBox(height: 8), _eyebrow('ACCOUNT CENTER'), const SizedBox(height: 5),
    const Text('Профиль', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -.7)), const SizedBox(height: 16),
    _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(width: 54, height: 54, decoration: BoxDecoration(gradient: const LinearGradient(colors: [cyan, violet]), borderRadius: BorderRadius.circular(18)), child: const Icon(Icons.person_rounded, color: Color(0xFF08131D), size: 30)),
        const SizedBox(width: 13), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(loggedOut ? 'Сессия завершена' : (guest ? 'Гостевой режим' : 'Аккаунт AlphaVPN'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4), Text(accountEmail.isNotEmpty ? accountEmail : (guest ? 'Бесплатный доступ' : 'Управление аккаунтом'), style: const TextStyle(fontSize: 11, color: muted)),
        ])),
        if (accountEmail.isNotEmpty) IconButton(onPressed: () { Clipboard.setData(ClipboardData(text: accountEmail)); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Email скопирован'))); }, icon: const Icon(Icons.copy_rounded, color: muted)),
      ]),
      const SizedBox(height: 17), Container(height: 1, color: line), const SizedBox(height: 12),
      const Row(children: [Icon(Icons.lock_outline_rounded, color: cyan, size: 18), SizedBox(width: 9), Expanded(child: Text('Ваш аккаунт защищён', style: TextStyle(color: muted, fontSize: 12)))]),
      const SizedBox(height: 12), SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: logout, icon: const Icon(Icons.logout_rounded), label: const Text('ВЫЙТИ / СМЕНИТЬ АККАУНТ'))),
    ])),
    if (guest || loggedOut) ...[
      const SizedBox(height: 12), _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Вход в аккаунт', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
        const SizedBox(height: 5), const Text('Авторизуйтесь, чтобы управлять подпиской.', style: TextStyle(fontSize: 11, color: muted)),
        const SizedBox(height: 14), TextField(controller: email, keyboardType: TextInputType.emailAddress, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.alternate_email_rounded))),
        const SizedBox(height: 10), TextField(controller: password, obscureText: !showPassword, onSubmitted: (_) => login(), decoration: InputDecoration(labelText: 'Пароль', prefixIcon: const Icon(Icons.lock_outline_rounded), suffixIcon: IconButton(onPressed: () => setState(() => showPassword = !showPassword), icon: Icon(showPassword ? Icons.visibility_off_rounded : Icons.visibility_rounded)))),
        const SizedBox(height: 14), SizedBox(width: double.infinity, height: 48, child: FilledButton(onPressed: busy ? null : login, style: FilledButton.styleFrom(backgroundColor: cyan, foregroundColor: const Color(0xFF07131C), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))), child: const Text('ВОЙТИ В АККАУНТ', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: .5)))),
      ])),
    ],
    if (error != null) _errorPanel(),
  ]);

  Widget _eyebrow(String text) => Text(text, style: const TextStyle(color: cyan, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 2));

  Widget _surface(Widget child) => Container(padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF18263A), Color(0xFF101827)]),
      borderRadius: BorderRadius.circular(19), border: Border.all(color: const Color(0xFF293950)),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(.18), blurRadius: 18, offset: const Offset(0, 7))]), child: child);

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
