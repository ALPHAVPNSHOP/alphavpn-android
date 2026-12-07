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
      navigationBarTheme: const NavigationBarThemeData(labelTextStyle: MaterialStatePropertyAll(TextStyle(fontSize: 10, fontWeight: FontWeight.w700))),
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
    padding: const EdgeInsets.fromLTRB(2, 7, 0, 7),
    child: Row(children: [
      Container(width: 42, height: 42, decoration: BoxDecoration(
        gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color(0xFF55E2D6), Color(0xFF17658A)]),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: cyan.withOpacity(.2), blurRadius: 16, offset: const Offset(0, 4))]),
        child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 27)),
      const SizedBox(width: 10),
      const Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('ALPHA VPN', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
        Text('PRIVATE NETWORK', style: TextStyle(fontSize: 8, color: muted, letterSpacing: 2.0)),
      ]),
      const Spacer(),
      IconButton(onPressed: refresh, tooltip: 'Обновить',
        icon: const Icon(Icons.sync_rounded, color: muted, size: 22)),
    ]),
  );

  Widget dashboard() => LayoutBuilder(builder: (context, constraints) {
    final h = constraints.maxHeight;
    final dial = h < 600 ? 148.0 : h < 700 ? 166.0 : 184.0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(17, 0, 17, 10),
      child: Column(
        children: [
          header(),
          const SizedBox(height: 7),
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(connected ? 'Защита активна' : 'Интернет. По-новому.',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -.6)),
              const SizedBox(height: 4),
              Text(connected ? 'Ваше соединение зашифровано' : 'Приватность начинается здесь',
                style: const TextStyle(color: muted, fontSize: 12)),
            ])),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: connected ? const Color(0xFF103A35) : const Color(0xFF182B3D),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: connected ? const Color(0xFF3FC99A) : const Color(0xFF31536B))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.circle, size: 7, color: connected ? const Color(0xFF65E6B0) : const Color(0xFF8297AC)),
                const SizedBox(width: 6),
                Text(connected ? 'ЗАЩИЩЕНО' : 'НЕ ПОДКЛЮЧЕНО',
                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: .5,
                    color: connected ? const Color(0xFF65E6B0) : muted)),
              ]),
            ),
          ]),
          Expanded(child: Center(child: GestureDetector(
            onTap: busy ? null : toggle,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 400),
              width: dial, height: dial,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  radius: .82,
                  colors: connected
                    ? [const Color(0xFF36C99B), const Color(0xFF12483F), const Color(0xFF0B1722)]
                    : [const Color(0xFF42C9D0), const Color(0xFF17445A), const Color(0xFF0B1722)]),
                border: Border.all(color: connected ? const Color(0xFF6AF0B9) : cyan.withOpacity(.8), width: 2),
                boxShadow: [BoxShadow(
                  color: (connected ? const Color(0xFF48D9A6) : cyan).withOpacity(.22),
                  blurRadius: 34, spreadRadius: 4)],
              ),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(connected ? Icons.lock_rounded : Icons.power_settings_new_rounded,
                  size: dial * .27, color: Colors.white),
                const SizedBox(height: 8),
                Text(connected ? 'ОТКЛЮЧИТЬ' : 'ПОДКЛЮЧИТЬ',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: 1)),
                const SizedBox(height: 4),
                Text(connected ? sessionLabel : 'ALPHA • SECURE',
                  style: const TextStyle(fontSize: 10, color: Color(0xFFC2D6E4), letterSpacing: .7)),
              ]),
            ),
          ))),
          Row(children: [
            Expanded(child: metric('ЛОКАЦИЯ', servers.isEmpty ? 'Не выбрана' :
              (servers[selected]['name']?.toString() ?? 'Сервер'), Icons.public_rounded,
              () => setState(() => tab = 1))),
            const SizedBox(width: 10),
            Expanded(child: metric('ОТКЛИК API', latency == null ? 'Проверить' : latency.toString() + ' мс',
              Icons.speed_rounded, ping)),
          ]),
          const SizedBox(height: 9),
          card(Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('СТАТУС ДОСТУПА', style: TextStyle(fontSize: 9, color: muted,
                fontWeight: FontWeight.w900, letterSpacing: 1.1)),
              const SizedBox(height: 5),
              Text(access, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('Трафик: ' + traffic + '  •  Остаток: ' + usage,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10, color: muted)),
            ])),
            Container(width: 1, height: 43, color: const Color(0xFF30485D)),
            const SizedBox(width: 13),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              const Text('СЕССИЯ', style: TextStyle(fontSize: 9, color: muted,
                fontWeight: FontWeight.w900, letterSpacing: 1)),
              const SizedBox(height: 7),
              Text(connected ? sessionLabel : '00:00:00',
                style: const TextStyle(fontSize: 16, color: cyan, fontWeight: FontWeight.w900)),
            ]),
          ])),
          if (servers.isEmpty) ...[
            const SizedBox(height: 8),
            SizedBox(width: double.infinity, height: 42, child: FilledButton.icon(
              onPressed: busy ? null : (guest ? retryGuest : activateGuest),
              icon: Icon(guest ? Icons.refresh_rounded : Icons.card_giftcard_rounded, size: 18),
              label: Text(guest ? 'ПОВТОРИТЬ ЗАГРУЗКУ' : 'ПОЛУЧИТЬ БЕСПЛАТНЫЙ ДОСТУП',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: .4)),
            )),
          ],
          if (error != null) Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Text(error!, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFFFFA0B1), fontSize: 10)),
          ),
        ],
      ),
    );
  });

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
          onTap: connected ? null : () => setState(() => selected = i),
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
      const SizedBox(height: 7), const Text('Время ответа API AlphaVPN. Это не пинг выбранной VPN-локации.', style: TextStyle(color: muted, fontSize: 13)),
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
