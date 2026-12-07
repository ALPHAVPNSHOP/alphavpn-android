import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const AlphaVpnApp());

const native = MethodChannel('alphavpn/native');
const bg = Color(0xFF070D16), panel = Color(0xFF111D2B), cyan = Color(0xFF62E7E2), muted = Color(0xFF91A4BA);

class AlphaVpnApp extends StatelessWidget {
  const AlphaVpnApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'AlphaVPN',
    theme: ThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: bg,
      colorScheme: const ColorScheme.dark(primary: cyan, surface: panel), useMaterial3: true),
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
      height: 72, backgroundColor: const Color(0xFF0B1521), indicatorColor: const Color(0xFF1A3A48),
      selectedIndex: tab, onDestinationSelected: (v) => setState(() => tab = v),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Главная'),
        NavigationDestination(icon: Icon(Icons.public_rounded), label: 'Серверы'),
        NavigationDestination(icon: Icon(Icons.shield_rounded), label: 'Доступ'),
        NavigationDestination(icon: Icon(Icons.person_rounded), label: 'Профиль'),
      ]),
  );

  Widget header() => Padding(
    padding: const EdgeInsets.fromLTRB(21, 17, 15, 12),
    child: Row(children: [
      Container(width: 48, height: 48, decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2AB8B0), Color(0xFF164C69)]),
        borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: cyan.withOpacity(.22), blurRadius: 18, offset: const Offset(0, 5))]),
        child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 30)),
      const SizedBox(width: 12),
      const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('ALPHA', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900, letterSpacing: 3)),
        Text('VPN  •  PRIVATE NETWORK', style: TextStyle(fontSize: 9, color: muted, letterSpacing: 1.7)),
      ]),
      const Spacer(), IconButton(onPressed: refresh, icon: const Icon(Icons.refresh_rounded, color: muted)),
    ]),
  );

  Widget dashboard() => ListView(padding: EdgeInsets.zero, children: [
    header(),
    Padding(padding: const EdgeInsets.fromLTRB(20, 15, 20, 13), child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(connected ? 'Вы под защитой' : 'Добро пожаловать', style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w900, letterSpacing: -.4)),
        const SizedBox(height: 4), Text(connected ? 'Ваш трафик проходит через VPN' : 'Подключитесь к защищённой сети', style: const TextStyle(color: muted, fontSize: 12)),
      ])),
      Container(padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8), decoration: BoxDecoration(
        color: connected ? const Color(0xFF123C35) : const Color(0xFF263342), borderRadius: BorderRadius.circular(22),
        border: Border.all(color: connected ? const Color(0xFF287C68) : const Color(0xFF3B4D60))),
        child: Row(children: [Icon(Icons.circle, size: 7, color: connected ? const Color(0xFF65E6B0) : muted), const SizedBox(width: 7),
          Text(connected ? 'ЗАЩИЩЕНО' : 'ОТКЛЮЧЕНО', style: TextStyle(color: connected ? const Color(0xFF65E6B0) : muted, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: .6))])),
    ])),
    Center(child: GestureDetector(onTap: busy ? null : toggle, child: AnimatedContainer(
      duration: const Duration(milliseconds: 450), width: 232, height: 232,
      decoration: BoxDecoration(shape: BoxShape.circle,
        gradient: RadialGradient(colors: connected ? [const Color(0xFF1D806E), const Color(0xFF102C30), bg] : [const Color(0xFF245A6C), const Color(0xFF142A3D), bg]),
        border: Border.all(color: connected ? const Color(0xFF63E7B2) : cyan.withOpacity(.7), width: 2),
        boxShadow: [BoxShadow(color: (connected ? const Color(0xFF63E7B2) : cyan).withOpacity(.22), blurRadius: 48, spreadRadius: 7)]),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(connected ? Icons.lock_rounded : Icons.power_settings_new_rounded, size: 55, color: cyan),
        const SizedBox(height: 12), Text(connected ? 'ОТКЛЮЧИТЬ' : 'ПОДКЛЮЧИТЬ', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, letterSpacing: 1)),
        const SizedBox(height: 5), Text(connected ? 'VPN АКТИВЕН' : 'VPN НЕ АКТИВЕН', style: const TextStyle(fontSize: 11, color: muted)),
      ]),
    ))),
    const SizedBox(height: 24),
    Padding(padding: const EdgeInsets.symmetric(horizontal: 18), child: Row(children: [
      Expanded(child: metric('ЛОКАЦИЯ', servers.isEmpty ? 'Не выбрана' : (servers[selected]['name']?.toString() ?? 'Сервер'), Icons.public)),
      const SizedBox(width: 10),
      Expanded(child: metric('ЗАДЕРЖКА API', latency == null ? 'Проверить' : latency.toString() + ' мс', Icons.speed, ping)),
    ])),
    Padding(padding: const EdgeInsets.fromLTRB(18, 10, 18, 4), child: card(Row(children: [
      const Icon(Icons.timer_outlined, color: cyan, size: 23), const SizedBox(width: 12),
      const Expanded(child: Text('ВРЕМЯ СЕССИИ', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1))),
      Text(connected ? sessionLabel : 'Не подключено', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: cyan)),
    ]))),
    Padding(padding: const EdgeInsets.fromLTRB(18, 12, 18, 4), child: card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('СТАТУС ПОДПИСКИ', style: TextStyle(fontSize: 11, letterSpacing: 1.1, color: muted, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8), Text(access, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      const SizedBox(height: 8), Row(children: [Expanded(child: Text('Трафик: ' + traffic, style: const TextStyle(fontSize: 13, color: muted))), Text(usage, style: const TextStyle(fontSize: 14, color: cyan, fontWeight: FontWeight.bold))]),
    ]))),
    if (error != null) errorBox(),
    if (servers.isEmpty) Padding(padding: const EdgeInsets.all(18), child: SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: busy ? null : (guest ? retryGuest : activateGuest), icon: Icon(guest ? Icons.refresh_rounded : Icons.card_giftcard_rounded), label: Text(guest ? 'ПОВТОРИТЬ ЗАГРУЗКУ ДОСТУПА' : 'ПОЛУЧИТЬ БЕСПЛАТНЫЙ ДОСТУП')))),
    const SizedBox(height: 18),
  ]);

  Widget serverPage() {
    final filtered = servers.asMap().entries.where((e) {
      final name = e.value['name']?.toString() ?? '';
      final matchesSearch = name.toLowerCase().contains(serverSearch.text.trim().toLowerCase());
      return matchesSearch && (!showFavoritesOnly || favorites.contains(name));
    }).toList();
    return ListView(children: [
      header(),
      Padding(padding: const EdgeInsets.fromLTRB(20, 15, 20, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('ЛОКАЦИИ', style: TextStyle(color: cyan, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 2)),
        const SizedBox(height: 5), const Text('Выбор сервера', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
        const SizedBox(height: 5), Text('${servers.length} доступно • выберите точку подключения', style: const TextStyle(color: muted, fontSize: 13)),
        const SizedBox(height: 16),
        Row(children: [
          ChoiceChip(label: Text('Все • ${servers.length}'), selected: !showFavoritesOnly,
            onSelected: (_) => setState(() => showFavoritesOnly = false)),
          const SizedBox(width: 8),
          ChoiceChip(label: Text('Избранное • ${favorites.length}'), selected: showFavoritesOnly,
            avatar: const Icon(Icons.star_rounded, size: 17), onSelected: (_) => setState(() => showFavoritesOnly = true)),
        ]),
        const SizedBox(height: 12),
        TextField(controller: serverSearch, onChanged: (_) => setState(() {}),
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: 'Поиск локации',
            filled: true, fillColor: panel, contentPadding: const EdgeInsets.symmetric(vertical: 14),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none))),
      ])),
      if (servers.isEmpty) empty(guest ? 'Гостевой доступ ещё загружается. Можно повторить запрос.' : 'Войдите в аккаунт или получите бесплатный доступ'),
      ...filtered.map((entry) {
        final i = entry.key; final name = entry.value['name']?.toString() ?? 'Сервер'; final chosen = i == selected;
        return Padding(padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 5), child: card(ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: chosen ? cyan.withOpacity(.15) : const Color(0xFF1B3445), borderRadius: BorderRadius.circular(14)),
            child: Icon(Icons.public_rounded, color: chosen ? cyan : muted)),
          title: Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          subtitle: Text(chosen ? 'Выбран для подключения' : 'Нажмите, чтобы выбрать', style: const TextStyle(color: muted)),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(onPressed: () => toggleFavorite(name),
              icon: Icon(favorites.contains(name) ? Icons.star_rounded : Icons.star_border_rounded,
                color: favorites.contains(name) ? const Color(0xFFFFD166) : muted)),
            Icon(chosen ? Icons.check_circle_rounded : Icons.radio_button_unchecked, color: chosen ? cyan : muted),
          ]),
          onTap: () => setState(() => selected = i),
        )));
      }),
      if (error != null) errorBox(),
    ]);
  }

  Widget accessPage() => ListView(children: [
    header(), const Padding(padding: EdgeInsets.all(21), child: Text('ВАШ ДОСТУП', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900))),
    Padding(padding: const EdgeInsets.symmetric(horizontal: 17), child: card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Icon(Icons.shield_outlined, color: cyan, size: 38), const SizedBox(height: 14),
      Text(access, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
      const SizedBox(height: 12), Text('Использовано: ' + traffic, style: const TextStyle(color: muted, fontSize: 14)),
      const SizedBox(height: 8), Text('Остаток: ' + usage, style: const TextStyle(color: cyan, fontSize: 15, fontWeight: FontWeight.bold)),
      if (usage.endsWith('%')) ...[
        const SizedBox(height: 10),
        ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: (1 - ((double.tryParse(usage.replaceAll('%', '')) ?? 0) / 100)).clamp(0.0, 1.0), minHeight: 8, backgroundColor: const Color(0xFF263B50), color: cyan)),
      ],
      const SizedBox(height: 8), Text('Действует до: ' + expiry, style: const TextStyle(color: muted, fontSize: 14)),
      const SizedBox(height: 14),
      Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: const Color(0xFF0B1724), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          const Icon(Icons.timer_outlined, color: cyan), const SizedBox(width: 10),
          const Expanded(child: Text('Текущая сессия', style: TextStyle(color: muted, fontSize: 13))),
          Text(connected ? sessionLabel : '—', style: const TextStyle(color: cyan, fontSize: 16, fontWeight: FontWeight.w900)),
        ])),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: refresh, icon: const Icon(Icons.sync), label: const Text('ОБНОВИТЬ'))),
        const SizedBox(width: 10),
        Expanded(child: OutlinedButton.icon(onPressed: () => setState(() => tab = 1), icon: const Icon(Icons.public), label: const Text('СЕРВЕРЫ'))),
      ]),
    ]))),
    if (guest) Padding(padding: const EdgeInsets.all(17), child: card(const Text('Вы используете бесплатный гостевой доступ. Для управления покупками войдите в аккаунт.', style: TextStyle(fontSize: 14, color: muted)))),
    Padding(padding: const EdgeInsets.fromLTRB(17, 0, 17, 12), child: card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('ДИАГНОСТИКА', style: TextStyle(color: cyan, fontWeight: FontWeight.w900, letterSpacing: 1.3, fontSize: 11)),
      const SizedBox(height: 7), const Text('Проверка доступности API AlphaVPN', style: TextStyle(color: muted, fontSize: 13)),
      const SizedBox(height: 10), SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: busy ? null : ping, icon: const Icon(Icons.speed_rounded), label: Text(latency == null ? 'ПРОВЕРИТЬ СОЕДИНЕНИЕ' : 'ПОВТОРИТЬ • ' + latency.toString() + ' мс'))),
    ]))),
    if (error != null) errorBox(),
  ]);

  Widget profilePage() => ListView(children: [
    header(), const Padding(padding: EdgeInsets.all(21), child: Text('ПРОФИЛЬ', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900))),
    Padding(padding: const EdgeInsets.symmetric(horizontal: 17), child: card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Icon(Icons.account_circle_outlined, size: 44, color: cyan), const SizedBox(height: 12),
      Row(children: [
        const CircleAvatar(radius: 23, backgroundColor: Color(0xFF1D394A), child: Icon(Icons.person_rounded, color: cyan, size: 27)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(loggedOut ? 'Вы вышли из аккаунта' : (guest ? 'Гостевой режим' : 'Аккаунт AlphaVPN'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          if (accountEmail.isNotEmpty) Text(accountEmail, style: const TextStyle(fontSize: 13, color: muted)),
          if (guest) const Text('Бесплатный доступ', style: TextStyle(fontSize: 12, color: cyan)),
        ])),
        if (accountEmail.isNotEmpty) IconButton(onPressed: () {
          Clipboard.setData(ClipboardData(text: accountEmail));
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Email скопирован')));
        }, icon: const Icon(Icons.copy_rounded, color: muted)),
      ]),
      const SizedBox(height: 6), const Text('Управление доступом и подключением', style: TextStyle(color: muted, fontSize: 13)),
      const SizedBox(height: 14), SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: logout, icon: const Icon(Icons.logout), label: const Text('ВЫЙТИ / СМЕНИТЬ АККАУНТ'))),
    ]))),
    if (guest || loggedOut) Padding(padding: const EdgeInsets.fromLTRB(17, 12, 17, 0), child: card(Column(children: [
      const Align(alignment: Alignment.centerLeft, child: Text('ВХОД В АККАУНТ', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
      const SizedBox(height: 12), TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', filled: true)),
      const SizedBox(height: 10), TextField(controller: password, obscureText: !showPassword, decoration: InputDecoration(labelText: 'Пароль', filled: true,
        suffixIcon: IconButton(onPressed: () => setState(() => showPassword = !showPassword),
          icon: Icon(showPassword ? Icons.visibility_off_rounded : Icons.visibility_rounded)))),
      const SizedBox(height: 14), SizedBox(width: double.infinity, child: FilledButton(onPressed: busy ? null : login, child: const Text('ВОЙТИ'))),
    ]))),
    if (error != null) errorBox(),
  ]);

  Widget metric(String title, String value, IconData icon, [VoidCallback? onTap]) => card(InkWell(
    onTap: onTap, borderRadius: BorderRadius.circular(18), child: Padding(padding: const EdgeInsets.all(4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: cyan, size: 24), const SizedBox(height: 12),
      Text(title, style: const TextStyle(fontSize: 10, color: muted, letterSpacing: 1, fontWeight: FontWeight.bold)),
      const SizedBox(height: 5), Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
    ]))));
  Widget card(Widget child) => Container(padding: const EdgeInsets.all(16), decoration: BoxDecoration(gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF17283A), Color(0xFF101B29)]), borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFF2A4359)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(.12), blurRadius: 16, offset: const Offset(0, 7))]), child: child);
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
