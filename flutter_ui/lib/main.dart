import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'account_center.dart'; // 3.5.0 in-app account
import 'brand.dart';

String _adSdkInitDetails = 'SDK ещё не инициализирован';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final status = await MobileAds.instance.initialize();
    _adSdkInitDetails = status.adapterStatuses.entries
        .map((entry) => '${entry.key}: ${entry.value.state.name} · ${entry.value.description} · ${entry.value.latency}s')
        .join('\n');
    if (_adSdkInitDetails.isEmpty) _adSdkInitDetails = 'SDK инициализирован; адаптеры не зарегистрированы';
  } catch (e) {
    _adSdkInitDetails = 'Ошибка инициализации SDK: $e';
  }
  runApp(AlphaVpnApp());
}

const native = MethodChannel('alphavpn/native');
class _AlphaPalette {
  final String name;
  final Color background, panel, accent, muted, secondary, line;
  final Brightness brightness;
  const _AlphaPalette(this.name, this.background, this.panel, this.accent, this.muted, this.secondary, this.line, this.brightness);
}

const _alphaPalettes = <_AlphaPalette>[
  _AlphaPalette('Графит', Color(0xFF171716), Color(0xFF242321), Color(0xFFD58A68), Color(0xFFB7B0A8), Color(0xFFB98D76), Color(0xFF403B36), Brightness.dark),
  _AlphaPalette('Океан', Color(0xFF081923), Color(0xFF102B3A), Color(0xFF58C7D9), Color(0xFFA8C4CE), Color(0xFF4D9EB5), Color(0xFF245064), Brightness.dark),
  _AlphaPalette('Аметист', Color(0xFF171321), Color(0xFF241D32), Color(0xFFB7A0E8), Color(0xFFC5BBD4), Color(0xFF8F79C2), Color(0xFF44365A), Brightness.dark),
  _AlphaPalette('Светлая', Color(0xFFF1F4F7), Color(0xFFFFFFFF), Color(0xFF315D80), Color(0xFF647384), Color(0xFF527A9A), Color(0xFFD4DDE5), Brightness.light),
];
final ValueNotifier<int> appThemeNotifier = ValueNotifier<int>(0);
_AlphaPalette get _palette => _alphaPalettes[appThemeNotifier.value.clamp(0, 3).toInt()];
Color get bg => _palette.background;
Color get panel => _palette.panel;
Color get cyan => _palette.accent;
Color get muted => _palette.muted;
Color get violet => _palette.secondary;
Color get line => _palette.line;

class AlphaVpnApp extends StatelessWidget {
  AlphaVpnApp({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: appThemeNotifier,
    builder: (context, themeId, _) {
      final palette = _alphaPalettes[themeId.clamp(0, 3).toInt()];
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'AlphaVPN',
        theme: ThemeData(
          brightness: palette.brightness,
          scaffoldBackgroundColor: palette.background,
          fontFamily: 'Roboto',
          visualDensity: VisualDensity.standard,
          splashFactory: InkSparkle.splashFactory,
          colorScheme: ColorScheme.fromSeed(
            seedColor: palette.accent,
            brightness: palette.brightness,
            surface: palette.panel,
          ).copyWith(
            primary: palette.accent,
            secondary: palette.secondary,
            surface: palette.panel,
            outline: palette.line,
            outlineVariant: palette.line.withOpacity(.72),
          ),
          textTheme: ThemeData(brightness: palette.brightness).textTheme.apply(
            bodyColor: palette.brightness == Brightness.dark ? const Color(0xFFE7EDF3) : const Color(0xFF1A2632),
            displayColor: palette.brightness == Brightness.dark ? const Color(0xFFF2F5F8) : const Color(0xFF172330),
            fontFamily: 'Roboto',
          ),
          navigationBarTheme: NavigationBarThemeData(
            height: 68,
            backgroundColor: palette.panel,
            elevation: 0,
            indicatorColor: palette.accent.withOpacity(.16),
            labelTextStyle: MaterialStatePropertyAll(TextStyle(
              fontSize: 10, fontWeight: FontWeight.w700, color: palette.muted,
            )),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Color.lerp(palette.panel, palette.background, .18),
            hintStyle: TextStyle(color: palette.muted),
            labelStyle: TextStyle(color: palette.muted),
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(15),
              borderSide: BorderSide(color: palette.line.withOpacity(.8)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(15),
              borderSide: BorderSide(color: palette.accent, width: 1.4),
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              backgroundColor: palette.accent,
              foregroundColor: palette.brightness == Brightness.dark ? const Color(0xFF111A23) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              textStyle: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: .25),
              elevation: 0,
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.accent,
              side: BorderSide(color: palette.line),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            ),
          ),
          dividerColor: palette.line,
          useMaterial3: true,
        ),
        home: Home(),
      );
    },
  );
}

class Home extends StatefulWidget {
  Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  static const events = EventChannel('alphavpn/events');
  bool loading = true, busy = false, connected = false, connecting = false, guest = false, loggedOut = false, showPassword = false;
  String access = 'Проверяем доступ…', traffic = '—', usage = '—', expiry = '—', accountEmail = '';
  String? error;
  int tab = 0, selected = 0, morePage = 0;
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
  static const String _rewardedTestUnitId = 'ca-app-pub-3940256099942544/5224354917';
  RewardedAd? _rewardedAd;
  bool _rewardAdLoading = false;
  bool _rewardAdReady = false;
  String _rewardAdError = '';
  String _rewardAdResponse = '';

  @override
  void initState() {
    super.initState();
    _loadRewardedAd();
    WidgetsBinding.instance.addObserver(this);
    vpnEvents = events.receiveBroadcastStream().listen((e) {
      if (!mounted || e is! Map) return;
      final active = e['connected'] == true;
      final pending = e['connecting'] == true;
      if (active) startSessionClock(); else if (!pending) stopSessionClock();
      setState(() {
        connected = active;
        connecting = pending;
        if (e['emailVerified'] == true) tab = 3;
        if (e['error'] != null) error = e['error'].toString();
      });
    }, onError: (Object e) {
      if (mounted) setState(() { connected = false; connecting = false; error = 'Ошибка связи с VPN-службой: $e'; });
    });
    loadTheme();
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
      final pending = status['connecting'] == true;
      if (active) { startSessionClock(); } else if (!pending) { stopSessionClock(); }
      if (mounted) setState(() { connected = active; connecting = pending; });
    } catch (e) {
      if (mounted) setState(() => error = 'Не удалось проверить состояние VPN: $e');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    vpnEvents?.cancel();
    sessionTicker?.cancel();
    _rewardedAd?.dispose();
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
      connecting = s['connecting'] == true;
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
          title: Text(pages[index]['title']!, style: TextStyle(fontWeight: FontWeight.w800)),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ШАГ ${index + 1} ИЗ ${pages.length}', style: TextStyle(color: cyan, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1)),
            SizedBox(height: 12),
            Text(pages[index]['body']!, style: TextStyle(color: muted, height: 1.45)),
            SizedBox(height: 18),
            Row(children: List.generate(pages.length, (i) => Expanded(child: Container(
              height: 4, margin: EdgeInsets.only(right: 4),
              decoration: BoxDecoration(color: i <= index ? cyan : line, borderRadius: BorderRadius.circular(4)),
            )))),
          ]),
          actions: [
            TextButton(onPressed: () async {
              await native.invokeMethod('onboarding_mark_seen');
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            }, child: Text('Пропустить')),
            if (index > 0) TextButton(onPressed: () => update(() => index--), child: Text('Назад')),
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

  Future<void> loadTheme() async {
    try {
      final value = await native.invokeMethod<int>('theme_get') ?? 0;
      appThemeNotifier.value = value.clamp(0, 3).toInt();
    } catch (_) {}
  }

  Future<void> setTheme(int value) async {
    final safeValue = value.clamp(0, 3).toInt();
    appThemeNotifier.value = safeValue;
    try {
      await native.invokeMethod('theme_set', {'theme': safeValue});
    } catch (e) {
      if (mounted) setState(() => error = 'Не удалось сохранить тему: $e');
    }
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
    sessionTicker = Timer.periodic(Duration(seconds: 1), (_) {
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
  Future<void> waitForVpnStartup() async {
    // Show an immediate connecting state, then poll the native service.
    // Green is reserved for a tunnel the Android service confirms as active.
    for (var attempt = 0; attempt < 120; attempt++) {
      await Future.delayed(const Duration(milliseconds: 500));
      if (!mounted) return;
      final status = await native.invokeMapMethod<String, dynamic>('vpn_status') ?? {};
      final active = status['connected'] == true;
      final pending = status['connecting'] == true;
      if (active) {
        startSessionClock();
        if (mounted) setState(() { connected = true; connecting = false; });
        return;
      }
      if (!pending) {
        if (mounted) setState(() {
          connected = false;
          connecting = false;
          error ??= 'VPN не удалось запустить. Откройте журнал событий для подробностей.';
        });
        return;
      }
    }
    if (mounted) setState(() {
      connected = false;
      connecting = false;
      error = 'Подключение занимает слишком много времени. Проверьте журнал событий.';
    });
  }

  Future<void> toggle() => run(() async {
    final status = await native.invokeMapMethod<String, dynamic>('vpn_status') ?? {};
    final serviceActive = status['connected'] == true;
    if (status['connecting'] == true) {
      if (mounted) setState(() => connecting = true);
      await waitForVpnStartup();
      return;
    }
    if (mounted) setState(() { connected = serviceActive; connecting = false; });
    if (serviceActive) {
      await native.invokeMethod('disconnect');
      if (mounted) setState(() { connected = false; connecting = false; });
      stopSessionClock();
      return;
    }
    if (servers.isEmpty) throw Exception('Сначала войдите или получите бесплатный доступ');
    if (mounted) setState(() { connecting = true; error = null; });
    final response = await native.invokeMethod('connect', {'link': servers[selected]['link']});
    if (response == 'permission_required') {
      // Android will resume the service after the user approves the VPN dialog.
      return;
    }
    await waitForVpnStartup();
  });
  bool pinging = false;

  Future<void> ping() async {
    if (pinging || servers.isEmpty || selected >= servers.length) return;
    setState(() { pinging = true; error = null; });
    try {
      final ms = await native.invokeMethod<int>('ping_server', {
        'link': servers[selected]['link'],
      });
      if (mounted) setState(() => latency = ms);
    } catch (e) {
      if (mounted) setState(() {
        latency = null;
        error = 'Пинг сервера не выполнен: $e';
      });
    } finally {
      if (mounted) setState(() => pinging = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Container(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [bg, Color.lerp(bg, panel, .35)!])),
      child: SafeArea(child: loading && servers.isEmpty
        ? Center(child: CircularProgressIndicator(color: cyan))
        : IndexedStack(index: tab, children: [dashboard(), serverPage(), accessPage(), profilePage(), morePagePage()])),
    ),
    bottomNavigationBar: NavigationBar(
      height: 66, backgroundColor: panel, indicatorColor: cyan.withOpacity(.18), elevation: 0,
      selectedIndex: tab, onDestinationSelected: (v) => setState(() { tab = v; if (v == 4) morePage = 0; }),
      destinations: [
        NavigationDestination(icon: Icon(Icons.home_rounded), label: 'Главная'),
        NavigationDestination(icon: Icon(Icons.public_rounded), label: 'Серверы'),
        NavigationDestination(icon: Icon(Icons.shield_rounded), label: 'Доступ'),
        NavigationDestination(icon: Icon(Icons.person_rounded), label: 'Кабинет'),
        NavigationDestination(icon: Icon(Icons.apps_rounded), label: 'Ещё'),
      ]),
  );

  Widget header() => Padding(
    padding: const EdgeInsets.fromLTRB(2, 8, 2, 12),
    child: Row(children: [
      const AlphaBrandMark(size: 48),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('ALPHAVPN', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 2.0)),
        SizedBox(height: 3),
        Text('PRIVATE NETWORK', style: TextStyle(fontSize: 8, color: muted, letterSpacing: 2.1, fontWeight: FontWeight.w700)),
      ])),
      Container(
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: line),
        ),
        child: IconButton(onPressed: refresh, tooltip: 'Обновить', icon: Icon(Icons.refresh_rounded, color: muted, size: 20)),
      ),
    ]),
  );

  Widget dashboard() => LayoutBuilder(builder: (context, constraints) {
    final compact = constraints.maxWidth < 370 || constraints.maxHeight < 640;
    final buttonSize = (constraints.maxHeight * (compact ? .225 : .255)).clamp(126.0, 158.0).toDouble();
    final activeColor = connected ? const Color(0xFF8EB9A5) : connecting ? const Color(0xFFE0B36A) : cyan;
    final serverName = servers.isEmpty ? 'Сервер не выбран' : (servers[selected]['name']?.toString() ?? 'Сервер');
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [bg, Color.lerp(bg, panel, .26)!]),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, compact ? 2 : 8, 20, compact ? 4 : 10),
        child: Column(children: [
          header(),
          const SizedBox(height: 8),
          Expanded(child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(children: [
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('ВАША ПРИВАТНОСТЬ', style: TextStyle(fontSize: 9, color: cyan, fontWeight: FontWeight.w900, letterSpacing: 2.0)),
                  const SizedBox(height: 7),
                  Text(connected ? 'Вы под защитой.' : connecting ? 'Подключаемся.' : 'Интернет без границ.',
                    style: TextStyle(fontSize: compact ? 24 : 28, height: 1.05, fontWeight: FontWeight.w900, letterSpacing: -1.0)),
                  const SizedBox(height: 7),
                  Text(connected ? 'Защищённое соединение активно' : connecting ? 'Создаём защищённый туннель' : 'Ваш трафик будет зашифрован',
                    style: TextStyle(fontSize: 11, color: muted)),
                ])),
                const SizedBox(width: 8),
                _statusBadge(),
              ]),
              SizedBox(height: compact ? 14 : 22),
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(16, compact ? 16 : 20, 16, compact ? 15 : 19),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(30),
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                    colors: [Color.lerp(panel, activeColor, .13)!, panel, bg]),
                  border: Border.all(color: activeColor.withOpacity(.24)),
                  boxShadow: [BoxShadow(color: Colors.black.withOpacity(.18), blurRadius: 28, offset: const Offset(0, 13))],
                ),
                child: Column(children: [
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.public_rounded, size: 15, color: muted),
                    const SizedBox(width: 7),
                    Flexible(child: Text(serverName.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9, letterSpacing: 1.4, fontWeight: FontWeight.w800, color: muted))),
                    const SizedBox(width: 6),
                    Icon(Icons.keyboard_arrow_down_rounded, size: 17, color: cyan),
                  ]),
                  SizedBox(height: compact ? 12 : 18),
                  Center(child: Semantics(
                    button: true,
                    label: connected ? 'Отключить VPN' : 'Подключить VPN',
                    child: GestureDetector(
                      onTap: busy || connecting ? null : toggle,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        width: buttonSize + 18, height: buttonSize + 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: activeColor.withOpacity(.25), width: 1),
                          boxShadow: [BoxShadow(color: activeColor.withOpacity(.12), blurRadius: 32, spreadRadius: 3)],
                        ),
                        child: Container(
                          margin: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                              colors: connected
                                ? const [Color(0xFF3B5C4E), Color(0xFF1D3028), Color(0xFF14221D)]
                                : [Color.lerp(panel, const Color(0xFF526D86), .52)!, panel, bg]),
                            border: Border.all(color: activeColor.withOpacity(.78), width: 1.4),
                            boxShadow: [BoxShadow(color: Colors.black.withOpacity(.24), blurRadius: 22, offset: const Offset(0, 11))],
                          ),
                          child: Container(
                            margin: const EdgeInsets.all(8),
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white.withOpacity(.10))),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              if (connecting)
                                SizedBox(width: 34, height: 34, child: CircularProgressIndicator(strokeWidth: 3, color: activeColor))
                              else
                                Icon(connected ? Icons.shield_rounded : Icons.power_settings_new_rounded,
                                  size: compact ? 34 : 40, color: const Color(0xFFE7EDF3)),
                              const SizedBox(height: 8),
                              Text(connected ? 'ОТКЛЮЧИТЬ' : connecting ? 'ПОДКЛЮЧЕНИЕ' : 'ПОДКЛЮЧИТЬ',
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.0)),
                              if (connected || connecting) ...[
                                const SizedBox(height: 4),
                                Text(sessionLabel, style: TextStyle(fontSize: 10, color: muted)),
                              ],
                            ]),
                          ),
                        ),
                      ),
                    ),
                  )),
                  SizedBox(height: compact ? 12 : 16),
                  Text(connected ? 'СОЕДИНЕНИЕ ЗАЩИЩЕНО' : connecting ? 'ПОДГОТАВЛИВАЕМ СОЕДИНЕНИЕ' : 'ОДНО КАСАНИЕ — И ВЫ В СЕТИ',
                    style: TextStyle(fontSize: 9, color: activeColor, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
                ]),
              ),
              SizedBox(height: compact ? 12 : 16),
              Row(children: [
                Expanded(child: _metricTile('ЛОКАЦИЯ', serverName, Icons.language_rounded, () => setState(() => tab = 1))),
                const SizedBox(width: 10),
                Expanded(child: _metricTile(
                  'ПИНГ СЕРВЕРА',
                  pinging ? 'Проверяем…' : latency == null ? '—' : '$latency мс',
                  Icons.speed_rounded,
                  ping,
                  foot: pinging
                    ? 'ПРОВЕРКА TCP'
                    : latency == null
                      ? (servers.isEmpty ? 'НЕТ ВЫБРАННОГО СЕРВЕРА' : 'НАЖМИТЕ ДЛЯ ПРОВЕРКИ')
                      : latency! <= 100 ? 'ОТЛИЧНОЕ СОЕДИНЕНИЕ'
                      : latency! <= 200 ? 'НОРМАЛЬНЫЙ ПИНГ'
                      : 'ВЫСОКАЯ ЗАДЕРЖКА',
                )),
              ]),
              const SizedBox(height: 12),
              _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('ПОДПИСКА И ТРАФИК', style: TextStyle(fontSize: 9, color: muted, fontWeight: FontWeight.w900, letterSpacing: 1.2))),
                  Icon(Icons.arrow_forward_rounded, size: 16, color: muted),
                ]),
                const SizedBox(height: 9),
                Text(access, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                const SizedBox(height: 13),
                Row(children: [
                  Expanded(child: _miniStat('ИСПОЛЬЗОВАНО', traffic)),
                  Container(width: 1, height: 32, color: line),
                  Expanded(child: Padding(padding: const EdgeInsets.only(left: 14), child: _miniStat('ОСТАЛОСЬ', usage))),
                ]),
              ])),
              if (servers.isEmpty) ...[
                const SizedBox(height: 12),
                SizedBox(width: double.infinity, height: 46, child: FilledButton.icon(
                  onPressed: busy ? null : (guest ? retryGuest : activateGuest),
                  icon: const Icon(Icons.shield_outlined, size: 18),
                  label: Text(guest ? 'ПОВТОРИТЬ ЗАГРУЗКУ' : 'ПОЛУЧИТЬ БЕСПЛАТНЫЙ ДОСТУП'),
                )),
              ],
              if (error != null) Padding(padding: const EdgeInsets.only(top: 8),
                child: Text(error!, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFFE7AAB2), fontSize: 10))),
            ]),
          )),
        ]),
      ),
    );
  });

  Widget _statusBadge() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      color: connected ? const Color(0xFF1D302B) : panel,
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: connected ? const Color(0xFF638B79) : line),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.circle, size: 7, color: connected ? const Color(0xFF8EB9A5) : connecting ? const Color(0xFFE0B36A) : muted),
      const SizedBox(width: 6),
      Text(connected ? 'ЗАЩИЩЕНО' : connecting ? 'ПОДКЛЮЧЕНИЕ' : 'OFFLINE',
        style: TextStyle(fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: .65,
          color: connected ? const Color(0xFF9FC7B3) : connecting ? const Color(0xFFE0B36A) : muted)),
    ]),
  );

  Widget _metricTile(String label, String value, IconData icon, VoidCallback action, {String? foot}) => _surface(
    InkWell(
      onTap: action,
      borderRadius: BorderRadius.circular(16),
      child: Row(children: [
        Container(
          width: 38, height: 38,
          decoration: BoxDecoration(color: cyan.withOpacity(.10), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: cyan, size: 19),
        ),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 8, color: muted, fontWeight: FontWeight.w900, letterSpacing: .8)),
          const SizedBox(height: 5),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
          if (foot != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text(foot, style: TextStyle(fontSize: 9, color: cyan))),
        ])),
      ]),
    ),
  );

  Widget _miniStat(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: TextStyle(fontSize: 8, color: muted, fontWeight: FontWeight.w800, letterSpacing: .8)),
    const SizedBox(height: 5),
    Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
  ]);

  Widget serverPage() {
    final filtered = servers.asMap().entries.where((e) {
      final name = e.value['name']?.toString() ?? '';
      return name.toLowerCase().contains(serverSearch.text.trim().toLowerCase()) && (!showFavoritesOnly || favorites.contains(name));
    }).toList();
    return ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 22), children: [
      header(),
      const SizedBox(height: 18),
      _eyebrow('GLOBAL LOCATIONS'),
      const SizedBox(height: 7),
      const Text('Выберите свой\nмаршрут.', style: TextStyle(fontSize: 29, height: 1.05, fontWeight: FontWeight.w900, letterSpacing: -1)),
      const SizedBox(height: 8),
      Text('Подключайтесь через доступные локации AlphaVPN.', style: TextStyle(color: muted, fontSize: 12)),
      const SizedBox(height: 18),
      Container(
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: line)),
        child: TextField(controller: serverSearch, onChanged: (_) => setState(() {}),
          decoration: InputDecoration(prefixIcon: Icon(Icons.search_rounded, color: cyan), hintText: 'Найти локацию', border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(vertical: 16))),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: _filterPill('Все локации', servers.length, !showFavoritesOnly, () => setState(() => showFavoritesOnly = false))),
        const SizedBox(width: 9),
        Expanded(child: _filterPill('Избранное', favorites.length, showFavoritesOnly, () => setState(() => showFavoritesOnly = true))),
      ]),
      const SizedBox(height: 16),
      if (connected) _surface(Row(children: [Icon(Icons.lock_rounded, color: cyan, size: 18), const SizedBox(width: 9), Expanded(child: Text('Отключите VPN перед сменой локации.', style: TextStyle(color: muted, fontSize: 11)))])),
      if (servers.isEmpty) _surface(Column(children: [
        Icon(Icons.public_off_rounded, color: muted, size: 34), const SizedBox(height: 10),
        Text(guest ? 'Загружаем доступные локации…' : 'Войдите или получите бесплатный доступ, чтобы увидеть серверы.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12)),
        const SizedBox(height: 10), OutlinedButton(onPressed: refresh, child: const Text('ОБНОВИТЬ')),
      ])),
      if (filtered.isEmpty && servers.isNotEmpty) _surface(Text('Локации не найдены. Попробуйте изменить поиск.', style: TextStyle(color: muted, fontSize: 12))),
      ...filtered.map((entry) {
        final i = entry.key, name = entry.value['name']?.toString() ?? 'Сервер', chosen = i == selected;
        final favorite = favorites.contains(name);
        return Padding(padding: const EdgeInsets.only(bottom: 10), child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: connected ? null : () {
              setState(() { selected = i; latency = null; });
              ping();
            },
            borderRadius: BorderRadius.circular(21),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: chosen ? Color.lerp(panel, cyan, .09) : panel,
                borderRadius: BorderRadius.circular(21),
                border: Border.all(color: chosen ? cyan.withOpacity(.58) : line, width: chosen ? 1.3 : 1),
              ),
              child: Row(children: [
                Container(width: 48, height: 48, decoration: BoxDecoration(
                  color: chosen ? cyan.withOpacity(.15) : bg, borderRadius: BorderRadius.circular(16)),
                  child: Icon(Icons.language_rounded, color: chosen ? cyan : muted, size: 24)),
                const SizedBox(width: 13),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 5),
                  Text(chosen ? 'ВЫБРАННЫЙ МАРШРУТ' : connected ? 'НЕДОСТУПНО ПРИ ПОДКЛЮЧЕНИИ' : 'ГОТОВ К ПОДКЛЮЧЕНИЮ',
                    style: TextStyle(fontSize: 8, letterSpacing: .65, fontWeight: FontWeight.w800, color: chosen ? cyan : muted)),
                ])),
                IconButton(onPressed: () => toggleFavorite(name), icon: Icon(favorite ? Icons.star_rounded : Icons.star_border_rounded, color: favorite ? const Color(0xFFFFD166) : muted)),
                if (chosen) Icon(Icons.check_circle_rounded, color: cyan, size: 21) else Icon(Icons.chevron_right_rounded, color: muted),
              ]),
            ),
          ),
        ));
      }),
      if (error != null) _errorPanel(),
    ]);
  }

  Widget _filterPill(String label, int count, bool active, VoidCallback onTap) => InkWell(
    onTap: onTap, borderRadius: BorderRadius.circular(15),
    child: AnimatedContainer(duration: const Duration(milliseconds: 160), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(color: active ? cyan.withOpacity(.13) : panel, borderRadius: BorderRadius.circular(15), border: Border.all(color: active ? cyan.withOpacity(.45) : line)),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: active ? cyan : muted)),
        const SizedBox(width: 6),
        Text('$count', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: active ? cyan : muted)),
      ]),
    ),
  );

  void _loadRewardedAd() {
    if (_rewardAdLoading || _rewardedAd != null) return;
    _rewardAdLoading = true;
    if (mounted) setState(() => _rewardAdError = '');
    RewardedAd.load(
      adUnitId: _rewardedTestUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          if (!mounted) { ad.dispose(); return; }
          _rewardAdLoading = false;
          _rewardedAd = ad;
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (closedAd) {
              closedAd.dispose();
              _rewardedAd = null;
              if (mounted) setState(() => _rewardAdReady = false);
              _loadRewardedAd();
            },
            onAdFailedToShowFullScreenContent: (failedAd, error) {
              failedAd.dispose();
              _rewardedAd = null;
              if (mounted) {
                setState(() => _rewardAdReady = false);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Не удалось показать рекламу. Попробуйте позже.')),
                );
              }
              _loadRewardedAd();
            },
          );
          setState(() { _rewardAdReady = true; _rewardAdError = ''; });
        },
        onAdFailedToLoad: (error) {
          _rewardAdLoading = false;
          if (mounted) setState(() {
            _rewardAdReady = false;
            _rewardAdError = 'AdMob ${error.code} · ${error.domain}: ${error.message}';
            _rewardAdResponse = error.responseInfo?.toString() ?? 'ResponseInfo отсутствует';
          });
        },
      ),
    );
  }

  void _openAdInspector() {
    setState(() => _rewardAdResponse = 'Открываем Ad Inspector…');
    MobileAds.instance.openAdInspector((inspectorError) {
      if (!mounted) return;
      setState(() {
        _rewardAdResponse = inspectorError == null
            ? 'Ad Inspector закрыт. Инициализация SDK:\n$_adSdkInitDetails'
            : 'Ad Inspector: ${inspectorError.code} · ${inspectorError.domain}: ${inspectorError.message}\nИнициализация SDK:\n$_adSdkInitDetails';
      });
    });
  }

  void _showRewardedTestAd() {
    final ad = _rewardedAd;
    if (ad == null) {
      _loadRewardedAd();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Реклама ещё загружается. Попробуйте через несколько секунд.')),
      );
      return;
    }
    _rewardedAd = null;
    setState(() => _rewardAdReady = false);
    ad.show(onUserEarnedReward: (adWithoutView, reward) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Тестовый просмотр завершён. Начисление VPN-времени включим после серверной проверки рекламы.'),
          duration: Duration(seconds: 5),
        ),
      );
    });
  }

  Widget accessPage() => ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 22), children: [
    header(),
    const SizedBox(height: 18),
    _eyebrow('YOUR ALPHAVPN'),
    const SizedBox(height: 7),
    const Text('Всё о вашем\nдоступе.', style: TextStyle(fontSize: 29, height: 1.05, fontWeight: FontWeight.w900, letterSpacing: -1)),
    const SizedBox(height: 17),
    Container(
      padding: const EdgeInsets.all(19),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(25),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color.lerp(panel, cyan, .16)!, panel, bg]),
        border: Border.all(color: cyan.withOpacity(.25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 42, height: 42, decoration: BoxDecoration(color: cyan.withOpacity(.15), borderRadius: BorderRadius.circular(14)), child: Icon(Icons.shield_moon_rounded, color: cyan, size: 22)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ТЕКУЩИЙ ПЛАН', style: TextStyle(color: muted, fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
            const SizedBox(height: 4),
            Text(access, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          ])),
          Icon(Icons.verified_rounded, color: connected ? const Color(0xFF8EB9A5) : muted, size: 22),
        ]),
        const SizedBox(height: 22),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: _miniStat('ИСПОЛЬЗОВАНО', traffic)),
          Expanded(child: _miniStat('ОСТАТОК', usage)),
        ]),
        if (usage.endsWith('%')) ...[
          const SizedBox(height: 15),
          ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(
            value: (1 - ((double.tryParse(usage.replaceAll('%', '')) ?? 0) / 100)).clamp(0.0, 1.0),
            minHeight: 7, backgroundColor: line, color: cyan)),
        ],
        const SizedBox(height: 18),
        Container(height: 1, color: line),
        const SizedBox(height: 14),
        Row(children: [
          Icon(Icons.calendar_month_rounded, color: cyan, size: 18), const SizedBox(width: 9),
          Expanded(child: Text('Действует до', style: TextStyle(color: muted, fontSize: 11))),
          Text(expiry, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
        ]),
      ]),
    ),
    const SizedBox(height: 12),
    Row(children: [
      Expanded(child: _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.timer_outlined, color: cyan, size: 21), const SizedBox(height: 11),
        Text('СЕССИЯ', style: TextStyle(color: muted, fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: .9)),
        const SizedBox(height: 5), Text(connected ? sessionLabel : '—', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
      ]))),
      const SizedBox(width: 10),
      Expanded(child: _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.bolt_rounded, color: cyan, size: 21), const SizedBox(height: 11),
        Text('ПИНГ СЕРВЕРА', style: TextStyle(color: muted, fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: .9)),
        const SizedBox(height: 5), Text(latency == null ? '—' : '$latency мс', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
      ]))),
    ]),
    const SizedBox(height: 12),
    SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: refresh, icon: const Icon(Icons.refresh_rounded), label: const Text('ОБНОВИТЬ ДАННЫЕ'))),
    SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: busy ? null : ping, icon: const Icon(Icons.network_check_rounded), label: const Text('ПРОВЕРИТЬ ПИНГ СЕРВЕРА'))),
    const SizedBox(height: 14),
    _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(width: 42, height: 42, decoration: BoxDecoration(color: cyan.withOpacity(.13), borderRadius: BorderRadius.circular(13)), child: Icon(Icons.play_circle_outline_rounded, color: cyan, size: 24)),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('БЕСПЛАТНЫЙ ДОСТУП ЗА РЕКЛАМУ', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: .7)),
          const SizedBox(height: 4),
          Text('План: 2 часа за просмотр, до 3 роликов в сутки.', style: TextStyle(color: muted, fontSize: 10)),
        ])),
        Icon(_rewardAdReady ? Icons.check_circle_rounded : Icons.hourglass_top_rounded, color: _rewardAdReady ? const Color(0xFF8EB9A5) : muted, size: 19),
      ]),
      const SizedBox(height: 12),
      Text('Сейчас подключён тестовый рекламный ролик. Он проверяет показ и получение события награды, но пока не начисляет VPN-время: для этого нужна серверная проверка AdMob.', style: TextStyle(color: muted, fontSize: 10, height: 1.4)),
      const SizedBox(height: 10),
      SizedBox(width: double.infinity, child: FilledButton.icon(
        onPressed: _rewardAdReady ? _showRewardedTestAd : null,
        icon: Icon(Icons.ondemand_video_rounded, size: 18),
        label: Text(_rewardAdReady ? 'ПОСМОТРЕТЬ ТЕСТОВУЮ РЕКЛАМУ' : _rewardAdLoading ? 'ЗАГРУЖАЕМ РЕКЛАМУ…' : 'РЕКЛАМА ПОКА НЕДОСТУПНА'),
      )),
      if (_rewardAdError.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Причина: $_rewardAdError', style: TextStyle(color: muted, fontSize: 10, height: 1.4)),
          if (_rewardAdResponse.isNotEmpty) Text('Ответ сервера: $_rewardAdResponse', maxLines: 5, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted.withOpacity(.78), fontSize: 9, height: 1.3)),
        ])),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text('Инициализация SDK:\n$_adSdkInitDetails', style: TextStyle(color: muted.withOpacity(.8), fontSize: 9, height: 1.35)),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: _openAdInspector,
          icon: const Icon(Icons.bug_report_outlined, size: 16),
          label: const Text('ОТКРЫТЬ AD INSPECTOR'),
        ),
      ),
      if (!_rewardAdReady && !_rewardAdLoading)
        Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _loadRewardedAd, child: const Text('Повторить загрузку'))),
    ])),

    if (guest) ...[
      const SizedBox(height: 10),
      _surface(Row(children: [Icon(Icons.card_giftcard_rounded, color: cyan), const SizedBox(width: 10), Expanded(child: Text('Сейчас используется гостевой доступ. Войдите в аккаунт, чтобы управлять подпиской и покупками.', style: TextStyle(color: muted, fontSize: 11)))])),
    ],
    if (error != null) _errorPanel(),
  ]);

  Widget profilePage() => AccountCenter(email: accountEmail, guest: guest, connected: connected, hasSubscription: !guest && servers.isNotEmpty, onAccountChanged: refresh);


  Widget morePagePage() {
    switch (morePage) {
      case 1: return settingsPage();
      case 2: return statisticsPage();
      case 3: return diagnosticsPage();
      case 4: return securityPage();
      case 5: return helpPage();
      case 6: return aboutPage();
      default: return toolsHubPage();
    }
  }

  Widget _moreHeader(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
    child: Row(children: [
      IconButton(onPressed: () => setState(() => morePage = 0), icon: Icon(Icons.arrow_back_rounded, color: muted), tooltip: 'Назад'),
      const SizedBox(width: 4),
      Expanded(child: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -.4))),
      IconButton(onPressed: refresh, icon: Icon(Icons.refresh_rounded, color: muted), tooltip: 'Обновить'),
    ]),
  );

  Widget _toolTile(String title, String subtitle, IconData icon, int page, {String? value}) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Material(color: Colors.transparent, child: InkWell(
      onTap: () => setState(() => morePage = page),
      borderRadius: BorderRadius.circular(15),
      child: _surface(Row(children: [
        Container(width: 42, height: 42, decoration: BoxDecoration(color: cyan.withOpacity(.12), borderRadius: BorderRadius.circular(13)), child: Icon(icon, color: cyan, size: 21)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(subtitle, style: TextStyle(fontSize: 10, color: muted, height: 1.3)),
        ])),
        if (value != null) Padding(padding: const EdgeInsets.only(right: 6), child: Text(value, style: TextStyle(fontSize: 9, color: muted, fontWeight: FontWeight.w700))),
        Icon(Icons.chevron_right_rounded, color: muted, size: 20),
      ])),
    )),
  );

  Widget toolsHubPage() => ListView(
    physics: const BouncingScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
    children: [
      header(),
      const SizedBox(height: 16),
      _eyebrow('WORKSPACE / ALPHAVPN'),
      const SizedBox(height: 8),
      const Text('Инструменты\nи управление.', style: TextStyle(fontSize: 29, height: 1.05, fontWeight: FontWeight.w900, letterSpacing: -1)),
      const SizedBox(height: 8),
      Text('Дополнительные разделы, диагностика и параметры приложения.', style: TextStyle(color: muted, fontSize: 12, height: 1.4)),
      const SizedBox(height: 18),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Icon(Icons.terminal_rounded, color: cyan, size: 18), const SizedBox(width: 8), Text('БЫСТРЫЕ ДЕЙСТВИЯ', style: TextStyle(fontSize: 9, color: muted, fontWeight: FontWeight.w900, letterSpacing: 1.1))]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: ping, icon: const Icon(Icons.speed_rounded, size: 17), label: const Text('Проверить сеть'))),
          const SizedBox(width: 8),
          Expanded(child: OutlinedButton.icon(onPressed: refresh, icon: const Icon(Icons.sync_rounded, size: 17), label: const Text('Обновить доступ'))),
        ]),
        if (latency != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Последний отклик: $latency мс', style: TextStyle(color: muted, fontSize: 10))),
      ])),
      const SizedBox(height: 17),
      _eyebrow('МОНИТОРИНГ'),
      const SizedBox(height: 9),
      _toolTile('Статистика', 'Трафик, длительность сессии, срок доступа и пинг VPN-сервера.', Icons.query_stats_rounded, 2),
      _toolTile('Диагностика', 'Проверка состояния VPN и журнал событий с копированием.', Icons.monitor_heart_outlined, 3),
      _toolTile('Безопасность', 'Состояние Android Kill Switch и системные параметры.', Icons.security_rounded, 4, value: killAlwaysOn && killLockdown ? 'ЗАЩИЩЕНО' : 'ПРОВЕРИТЬ'),
      const SizedBox(height: 8),
      _eyebrow('ПРИЛОЖЕНИЕ'),
      const SizedBox(height: 9),
      _toolTile('Настройки', 'Темы оформления и параметры интерфейса.', Icons.tune_rounded, 1),
      _toolTile('Помощь и FAQ', 'Ответы на частые вопросы о подключении и доступе.', Icons.help_outline_rounded, 5),
      _toolTile('О приложении', 'Версия клиента, сведения о сборке и конфиденциальности.', Icons.info_outline_rounded, 6),
    ],
  );

  Widget _detailLine(String label, String value) => Row(children: [
    Expanded(child: Text(label, style: TextStyle(color: muted, fontSize: 11))),
    const SizedBox(width: 12),
    Flexible(child: Text(value, textAlign: TextAlign.end, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800))),
  ]);

  Widget statisticsPage() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
    children: [
      _moreHeader('Статистика'),
      _eyebrow('LIVE SESSION'),
      const SizedBox(height: 7),
      const Text('Ваше соединение.', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -.8)),
      const SizedBox(height: 8),
      Text('Данные отображаются из текущего состояния клиента.', style: TextStyle(color: muted, fontSize: 11)),
      const SizedBox(height: 16),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(connected ? Icons.shield_rounded : Icons.shield_outlined, color: connected ? const Color(0xFF8EB9A5) : muted, size: 20),
          const SizedBox(width: 9),
          Expanded(child: Text('СОСТОЯНИЕ ТУННЕЛЯ', style: TextStyle(fontSize: 9, color: muted, fontWeight: FontWeight.w900, letterSpacing: 1))),
          Text(connected ? 'АКТИВЕН' : connecting ? 'ПОДКЛЮЧЕНИЕ' : 'НЕАКТИВЕН', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: connected ? const Color(0xFF8EB9A5) : muted)),
        ]),
        const SizedBox(height: 17),
        Text(connected ? sessionLabel : '00:00:00', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, letterSpacing: -1.2)),
        const SizedBox(height: 4),
        Text('ДЛИТЕЛЬНОСТЬ ТЕКУЩЕЙ СЕССИИ', style: TextStyle(fontSize: 8, color: muted, letterSpacing: 1)),
      ])),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: _surface(_miniStat('ИСПОЛЬЗОВАНО', traffic))),
        const SizedBox(width: 9),
        Expanded(child: _surface(_miniStat('ОСТАТОК', usage))),
      ]),
      const SizedBox(height: 10),
      _surface(Column(children: [
        _detailLine('Текущий тариф', access),
        Divider(color: line, height: 20),
        _detailLine('Действует до', expiry),
        Divider(color: line, height: 20),
        _detailLine('Выбранная локация', servers.isEmpty ? 'Не выбрана' : servers[selected]['name']?.toString() ?? 'Сервер'),
        Divider(color: line, height: 20),
        _detailLine('Пинг VPN-сервера', latency == null ? 'Не измерен' : '$latency мс'),
        Divider(color: line, height: 20),
        _detailLine('Тип доступа', guest ? 'Гостевой' : accountEmail.isNotEmpty ? 'Аккаунт' : 'Не авторизован'),
      ])),
      const SizedBox(height: 13),
      SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: refresh, icon: const Icon(Icons.refresh_rounded), label: const Text('ОБНОВИТЬ СТАТИСТИКУ'))),
      SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: busy ? null : ping, icon: const Icon(Icons.network_check_rounded), label: const Text('ИЗМЕРИТЬ ПИНГ'))),
    ],
  );

  Widget diagnosticsPage() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
    children: [
      _moreHeader('Диагностика'),
      _eyebrow('SYSTEM CHECK'),
      const SizedBox(height: 7),
      const Text('Проверка клиента.', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -.8)),
      const SizedBox(height: 8),
      Text('Диагностика не меняет настройки VPN и не отправляет журнал автоматически.', style: TextStyle(color: muted, fontSize: 11, height: 1.4)),
      const SizedBox(height: 15),
      _surface(Column(children: [
        _detailLine('VPN-служба', connected ? 'Подключена' : connecting ? 'Запускается' : 'Отключена'),
        Divider(color: line, height: 20),
        _detailLine('Доступные серверы', servers.length.toString()),
        Divider(color: line, height: 20),
        _detailLine('Проверка пинга', latency == null ? 'Не запускалась' : '$latency мс'),
        Divider(color: line, height: 20),
        _detailLine('Kill Switch', killAlwaysOn && killLockdown ? 'Активен' : 'Не настроен полностью'),
      ])),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: refresh, icon: const Icon(Icons.sync_rounded, size: 17), label: const Text('Обновить'))),
        const SizedBox(width: 8),
        Expanded(child: FilledButton.icon(onPressed: busy ? null : ping, icon: const Icon(Icons.speed_rounded, size: 17), label: const Text('Проверить сеть'))),
      ]),
      const SizedBox(height: 15),
      Row(children: [
        Expanded(child: Text('ЖУРНАЛ СОБЫТИЙ', style: TextStyle(fontSize: 9, color: muted, fontWeight: FontWeight.w900, letterSpacing: 1))),
        IconButton(onPressed: refreshLogs, icon: Icon(Icons.refresh_rounded, color: muted), tooltip: 'Обновить журнал'),
      ]),
      Container(
        constraints: const BoxConstraints(minHeight: 140, maxHeight: 320),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14), border: Border.all(color: line)),
        child: SingleChildScrollView(child: SelectableText(logs, style: TextStyle(fontFamily: 'monospace', fontSize: 10, height: 1.5, color: muted))),
      ),
      const SizedBox(height: 9),
      SizedBox(width: double.infinity, child: OutlinedButton.icon(
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: logs));
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Журнал скопирован')));
        },
        icon: const Icon(Icons.copy_rounded, size: 17), label: const Text('СКОПИРОВАТЬ ЖУРНАЛ'),
      )),
      SizedBox(width: double.infinity, child: TextButton.icon(onPressed: refreshLogs, icon: const Icon(Icons.refresh_rounded, size: 16), label: const Text('Перечитать журнал'))),
    ],
  );

  Widget securityPage() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
    children: [
      _moreHeader('Безопасность'),
      _eyebrow('ANDROID PROTECTION'),
      const SizedBox(height: 7),
      const Text('Защита устройства.', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -.8)),
      const SizedBox(height: 8),
      Text('AlphaVPN показывает системное состояние Android. Включение Kill Switch выполняется в настройках самого устройства.', style: TextStyle(color: muted, fontSize: 11, height: 1.4)),
      const SizedBox(height: 15),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(killAlwaysOn && killLockdown ? Icons.verified_user_rounded : Icons.shield_outlined, color: killAlwaysOn && killLockdown ? const Color(0xFF8EB9A5) : cyan, size: 22),
          const SizedBox(width: 10),
          Expanded(child: Text(killAlwaysOn && killLockdown ? 'Kill Switch активен' : 'Kill Switch требует настройки', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 16),
        _securityLine('Постоянно включённый VPN', killAlwaysOn),
        const SizedBox(height: 12),
        _securityLine('Блокировать соединения без VPN', killLockdown),
        const SizedBox(height: 16),
        SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: openKillSwitchSettings, icon: const Icon(Icons.open_in_new_rounded, size: 18), label: const Text('ОТКРЫТЬ НАСТРОЙКИ ANDROID'))),
        Center(child: TextButton.icon(onPressed: refreshSecurityStatus, icon: const Icon(Icons.refresh_rounded, size: 16), label: const Text('Обновить состояние'))),
      ])),
      const SizedBox(height: 12),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Что означает Kill Switch?', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
        const SizedBox(height: 7),
        Text('Постоянный VPN просит Android автоматически поддерживать VPN-службу. Блокировка соединений без VPN запрещает сетевой трафик, если защищённый туннель недоступен. Доступность параметров зависит от версии Android и прошивки.', style: TextStyle(color: muted, fontSize: 11, height: 1.5)),
      ])),
    ],
  );

  Widget helpPage() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
    children: [
      _moreHeader('Помощь и FAQ'),
      _eyebrow('KNOWLEDGE BASE'),
      const SizedBox(height: 7),
      const Text('Частые вопросы.', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -.8)),
      const SizedBox(height: 8),
      Text('Короткие подсказки по основным функциям AlphaVPN.', style: TextStyle(color: muted, fontSize: 11)),
      const SizedBox(height: 14),
      _faq('Не удаётся подключиться', 'Проверьте доступ в разделе «Доступ», выберите сервер, отключите другие VPN-приложения и повторите попытку. Если ошибка повторяется, откройте «Диагностика» и скопируйте журнал событий.'),
      _faq('Кнопка долго показывает подключение', 'Откройте журнал событий. Убедитесь, что Android не ограничивает работу AlphaVPN в фоне. Не запускайте одновременно несколько VPN-клиентов.'),
      _faq('Как включить Kill Switch?', 'Откройте «Безопасность» → «Открыть настройки Android». В настройках VPN включите постоянное подключение и блокировку соединений без VPN, если эти пункты доступны на вашем устройстве.'),
      _faq('Как сменить сервер?', 'Откройте раздел «Серверы», отключите VPN, выберите локацию и снова подключитесь. Избранные локации можно отметить звёздочкой.'),
      _faq('Где посмотреть трафик и срок доступа?', 'Откройте «Доступ» на нижней панели или «Ещё» → «Статистика». Для обновления данных используйте кнопку обновления.'),
      _faq('Как отправить журнал для поддержки?', 'Перейдите в «Ещё» → «Диагностика» и нажмите «Скопировать журнал». Перед отправкой проверьте содержимое и удалите личные данные, если они присутствуют.'),
    ],
  );

  Widget _faq(String question, String answer) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: _surface(Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 8),
        iconColor: cyan,
        collapsedIconColor: muted,
        title: Text(question, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
        children: [Align(alignment: Alignment.centerLeft, child: Text(answer, style: TextStyle(fontSize: 11, color: muted, height: 1.5)))],
      ),
    )),
  );

  Widget aboutPage() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
    children: [
      _moreHeader('О приложении'),
      const SizedBox(height: 8),
      _surface(Column(children: [
        const AlphaBrandMark(size: 66),
        const SizedBox(height: 13),
        const Text('AlphaVPN', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -.6)),
        const SizedBox(height: 5),
        Text('PRIVATE NETWORK CLIENT', style: TextStyle(color: muted, fontSize: 8, fontWeight: FontWeight.w800, letterSpacing: 1.6)),
        const SizedBox(height: 16),
        _detailLine('Версия приложения', '3.5.0'),
        Divider(color: line, height: 20),
        _detailLine('Платформа', 'Android'),
        Divider(color: line, height: 20),
        _detailLine('Состояние VPN', connected ? 'Подключён' : 'Отключён'),
      ])),
      const SizedBox(height: 12),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Конфиденциальность', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
        const SizedBox(height: 7),
        Text('Журнал событий хранится локально на устройстве. Он не отправляется автоматически. Перед копированием и передачей журнала проверьте, нет ли в нём личной информации.', style: TextStyle(color: muted, fontSize: 11, height: 1.5)),
      ])),
      const SizedBox(height: 12),
      _surface(Row(children: [
        Icon(Icons.verified_user_outlined, color: cyan, size: 19),
        const SizedBox(width: 9),
        Expanded(child: Text('Стабильная версия 3.5.0 остаётся отдельной контрольной точкой. Этот интерфейс развивается в отдельной ветке.', style: TextStyle(color: muted, fontSize: 10, height: 1.4))),
      ])),
    ],
  );

  Widget settingsPage() => ListView(
    physics: const BouncingScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(20, 6, 20, 26),
    children: [
      _moreHeader('Настройки'),
      const SizedBox(height: 17),
      _eyebrow('PERSONAL SPACE'),
      const SizedBox(height: 7),
      const Text('Настройте\nсвой AlphaVPN.', style: TextStyle(fontSize: 29, height: 1.04, fontWeight: FontWeight.w900, letterSpacing: -1)),
      const SizedBox(height: 8),
      Text('Внешний вид, системная защита и диагностика — в одном месте.', style: TextStyle(color: muted, fontSize: 12, height: 1.4)),
      const SizedBox(height: 19),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 40, height: 40, decoration: BoxDecoration(color: cyan.withOpacity(.12), borderRadius: BorderRadius.circular(13)), child: Icon(Icons.palette_outlined, color: cyan, size: 21)),
          const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Внешний вид', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 3),
            Text('Выберите тему интерфейса', style: TextStyle(color: muted, fontSize: 10)),
          ])),
          Text('4 ТЕМЫ', style: TextStyle(color: muted, fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: 1)),
        ]),
        const SizedBox(height: 15),
        ...List.generate(_alphaPalettes.length, (index) {
          final p = _alphaPalettes[index];
          final selectedTheme = appThemeNotifier.value == index;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: () => setTheme(index),
              borderRadius: BorderRadius.circular(14),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 170),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: selectedTheme ? cyan.withOpacity(.10) : bg.withOpacity(.55),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: selectedTheme ? cyan.withOpacity(.65) : line),
                ),
                child: Row(children: [
                  Container(width: 38, height: 30, decoration: BoxDecoration(
                    color: p.background, borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: p.line),
                  ), child: Center(child: Container(width: 18, height: 18, decoration: BoxDecoration(
                    color: p.accent, shape: BoxShape.circle,
                    border: Border.all(color: p.panel, width: 3),
                  )))),
                  const SizedBox(width: 11),
                  Expanded(child: Text(p.name, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: selectedTheme ? cyan : null))),
                  if (selectedTheme) Icon(Icons.check_circle_rounded, color: cyan, size: 19)
                    else Icon(Icons.circle_outlined, color: muted, size: 19),
                ]),
              ),
            ),
          );
        }),
        const SizedBox(height: 2),
        Text('Тема сохраняется на устройстве и применяется ко всем разделам.', style: TextStyle(color: muted, fontSize: 10)),
      ])),
      const SizedBox(height: 12),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 40, height: 40, decoration: BoxDecoration(color: cyan.withOpacity(.12), borderRadius: BorderRadius.circular(13)), child: Icon(Icons.shield_outlined, color: cyan, size: 22)),
          const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Kill Switch', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 3),
            Text('Системная защита Android', style: TextStyle(color: muted, fontSize: 10)),
          ])),
          Icon(killAlwaysOn && killLockdown ? Icons.verified_rounded : Icons.info_outline_rounded,
            color: killAlwaysOn && killLockdown ? const Color(0xFF8EB9A5) : muted),
        ]),
        const SizedBox(height: 13),
        Container(
          width: double.infinity, padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: killAlwaysOn && killLockdown ? const Color(0xFF20352F) : bg,
            borderRadius: BorderRadius.circular(13), border: Border.all(color: line),
          ),
          child: Text(killAlwaysOn && killLockdown
            ? 'Защита активна: Android блокирует трафик при отключении VPN.'
            : 'Для полной защиты включите постоянный VPN и блокировку соединений без VPN в системных настройках.',
            style: TextStyle(color: muted, fontSize: 11, height: 1.4)),
        ),
        const SizedBox(height: 13),
        _securityLine('Постоянно включённый VPN', killAlwaysOn),
        const SizedBox(height: 9),
        _securityLine('Блокировать соединения без VPN', killLockdown),
        const SizedBox(height: 14),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: openKillSwitchSettings,
          icon: const Icon(Icons.open_in_new_rounded, size: 18),
          label: const Text('ОТКРЫТЬ НАСТРОЙКИ ANDROID'),
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF526B80), foregroundColor: Colors.white),
        )),
        Center(child: TextButton.icon(
          onPressed: refreshSecurityStatus,
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: const Text('Обновить статус'),
        )),
        Text('AlphaVPN не меняет системные разрешения автоматически. Настройка выполняется вами в Android.',
          style: TextStyle(color: muted, fontSize: 10, height: 1.35)),
      ])),
      const SizedBox(height: 12),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 40, height: 40, decoration: BoxDecoration(color: cyan.withOpacity(.12), borderRadius: BorderRadius.circular(13)), child: Icon(Icons.receipt_long_rounded, color: cyan, size: 21)),
          const SizedBox(width: 11),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Журнал событий', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
            const SizedBox(height: 3),
            Text('Локальная диагностика подключения', style: TextStyle(color: muted, fontSize: 10)),
          ])),
          IconButton(onPressed: refreshLogs, tooltip: 'Обновить', icon: Icon(Icons.refresh_rounded, color: muted)),
        ]),
        const SizedBox(height: 8),
        Container(
          width: double.infinity, constraints: const BoxConstraints(maxHeight: 230),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(13), border: Border.all(color: line)),
          child: SingleChildScrollView(child: SelectableText(logs,
            style: TextStyle(fontFamily: 'monospace', fontSize: 10, height: 1.45, color: muted))),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: logs));
              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Журнал скопирован')));
            },
            icon: const Icon(Icons.copy_rounded, size: 16), label: const Text('КОПИРОВАТЬ'),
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
            icon: const Icon(Icons.delete_outline_rounded, size: 16), label: const Text('ОЧИСТИТЬ'),
          )),
        ]),
      ])),
      const SizedBox(height: 13),
      _surface(Row(children: [
        Icon(Icons.info_outline_rounded, color: muted, size: 18),
        const SizedBox(width: 9),
        Expanded(child: Text('AlphaVPN • настройки и диагностика хранятся локально на этом устройстве.',
          style: TextStyle(color: muted, fontSize: 10, height: 1.35))),
      ])),
    ],
  );

  Widget _securityLine(String title, bool enabled) => Row(children: [
    Icon(enabled ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
      color: enabled ? Color(0xFF7DB69B) : muted, size: 18),
    SizedBox(width: 8),
    Expanded(child: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
    Text(enabled ? 'ВКЛЮЧЕНО' : 'НЕ ВКЛЮЧЕНО',
      style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800,
        color: enabled ? Color(0xFF7DB69B) : muted)),
  ]);

  Widget _eyebrow(String text) => Text(text, style: TextStyle(color: cyan, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 2));

  Widget _surface(Widget child) => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [panel, Color.lerp(panel, bg, .22)!]),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: line.withOpacity(.88)),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(.10), blurRadius: 18, offset: const Offset(0, 7))],
    ),
    child: child,
  );

  Widget _errorPanel() => Padding(padding: EdgeInsets.only(top: 12), child: Container(padding: EdgeInsets.all(14),
    decoration: BoxDecoration(color: Color(0xFF351D2A), borderRadius: BorderRadius.circular(16), border: Border.all(color: Color(0xFF754054))),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(Icons.warning_amber_rounded, color: Color(0xFFFFA4B8), size: 20), SizedBox(width: 9),
      Expanded(child: Text(error!, style: TextStyle(color: Color(0xFFFFC2CE), fontSize: 12))),
      if (guest && servers.isEmpty) IconButton(onPressed: busy ? null : retryGuest, icon: Icon(Icons.refresh_rounded, color: cyan)),
    ])));

  Widget metric(String title, String value, IconData icon, [VoidCallback? onTap]) => card(InkWell(
    onTap: onTap, borderRadius: BorderRadius.circular(18), child: Padding(padding: EdgeInsets.all(4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: cyan, size: 24), SizedBox(height: 12),
      Text(title, style: TextStyle(fontSize: 10, color: muted, letterSpacing: 1, fontWeight: FontWeight.bold)),
      SizedBox(height: 5), Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
    ]))));
  Widget card(Widget child) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [panel, Color.lerp(panel, bg, .22)!]),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: line),
      boxShadow: [BoxShadow(color: Colors.black.withOpacity(.12), blurRadius: 18, offset: const Offset(0, 7))],
    ),
    child: child,
  );
  Widget empty(String text) => Padding(padding: EdgeInsets.all(18), child: card(Text(text, style: TextStyle(color: muted, fontSize: 15))));
  Widget errorBox() => Padding(padding: EdgeInsets.all(16), child: Container(width: double.infinity, padding: EdgeInsets.all(15),
    decoration: BoxDecoration(color: Color(0xFF3A1D29), borderRadius: BorderRadius.circular(16), border: Border.all(color: Color(0xFF794052))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [Icon(Icons.warning_amber_rounded, color: Color(0xFFFFA0B1), size: 19), SizedBox(width: 8),
        Text('СООБЩЕНИЕ', style: TextStyle(color: Color(0xFFFFA0B1), fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1))]),
      SizedBox(height: 8), Text(error!, style: TextStyle(color: Color(0xFFFFC1CB), fontSize: 13)),
      if (guest && servers.isEmpty) Align(alignment: Alignment.centerRight, child: TextButton.icon(
        onPressed: busy ? null : retryGuest, icon: Icon(Icons.refresh_rounded), label: Text('ПОВТОРИТЬ')),
      ),
    ])));
}
