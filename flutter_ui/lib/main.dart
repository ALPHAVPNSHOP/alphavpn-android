import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:startapp_sdk/startapp.dart';
import 'account_center.dart'; // 3.5.0 in-app account
import 'quests_page.dart';
import 'split_tunnel_page.dart';
import 'support_page.dart';
import 'update_dialog.dart';
import 'brand.dart';
import 'alpha_theme.dart';
import 'memphis.dart';
import 'av_live.dart';

part 'screens/secondary_pages.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(AlphaVpnApp());
}

const native = MethodChannel('alphavpn/native');

/// Swallowed exceptions still leave a trace in the in-app event log.
void logUiError(String label, Object error) {
  native.invokeMethod('log_event', {'text': '$label: $error'}).catchError((_) => null);
}

/// Country flag for a location name; the subscription only carries the display name.
String flagFor(String name) {
  final n = name.toLowerCase();
  const flags = <String, String>{
    'росси': '🇷🇺', 'russia': '🇷🇺', 'москв': '🇷🇺', 'moscow': '🇷🇺',
    'герман': '🇩🇪', 'germany': '🇩🇪', 'frankfurt': '🇩🇪', 'франкфурт': '🇩🇪',
    'нидерланд': '🇳🇱', 'netherland': '🇳🇱', 'amsterdam': '🇳🇱', 'амстердам': '🇳🇱',
    'сша': '🇺🇸', 'usa': '🇺🇸', 'united states': '🇺🇸', 'америк': '🇺🇸',
    'финлянд': '🇫🇮', 'finland': '🇫🇮', 'helsinki': '🇫🇮',
    'швец': '🇸🇪', 'sweden': '🇸🇪', 'стокгольм': '🇸🇪',
    'польш': '🇵🇱', 'poland': '🇵🇱', 'варшав': '🇵🇱',
    'турц': '🇹🇷', 'turkey': '🇹🇷', 'стамбул': '🇹🇷',
    'франц': '🇫🇷', 'france': '🇫🇷', 'париж': '🇫🇷',
    'британ': '🇬🇧', 'london': '🇬🇧', 'лондон': '🇬🇧', 'england': '🇬🇧',
    'япон': '🇯🇵', 'japan': '🇯🇵', 'токио': '🇯🇵',
    'сингапур': '🇸🇬', 'singapore': '🇸🇬',
    'казах': '🇰🇿', 'kazakh': '🇰🇿',
    'армен': '🇦🇲', 'armenia': '🇦🇲',
    'грузи': '🇬🇪', 'georgia': '🇬🇪',
    'латв': '🇱🇻', 'latvia': '🇱🇻',
    'литв': '🇱🇹', 'lithuania': '🇱🇹',
    'эстон': '🇪🇪', 'estonia': '🇪🇪',
    'швейцар': '🇨🇭', 'switzerland': '🇨🇭',
    'канад': '🇨🇦', 'canada': '🇨🇦',
    'инди': '🇮🇳', 'india': '🇮🇳',
    'корея': '🇰🇷', 'korea': '🇰🇷',
    'гонконг': '🇭🇰', 'hong kong': '🇭🇰',
    'австрал': '🇦🇺', 'australia': '🇦🇺',
    'испан': '🇪🇸', 'spain': '🇪🇸',
    'итал': '🇮🇹', 'italy': '🇮🇹',
    'чех': '🇨🇿', 'czech': '🇨🇿',
    'австр': '🇦🇹', 'austria': '🇦🇹',
    'румын': '🇷🇴', 'romania': '🇷🇴',
    'болгар': '🇧🇬', 'bulgaria': '🇧🇬',
    'серби': '🇷🇸', 'serbia': '🇷🇸',
    'молдов': '🇲🇩', 'moldova': '🇲🇩',
    'беларус': '🇧🇾', 'belarus': '🇧🇾',
    'украин': '🇺🇦', 'ukraine': '🇺🇦',
    'израил': '🇮🇱', 'israel': '🇮🇱',
    'оаэ': '🇦🇪', 'emirates': '🇦🇪', 'dubai': '🇦🇪',
    'бразил': '🇧🇷', 'brazil': '🇧🇷',
    'аргентин': '🇦🇷', 'argentina': '🇦🇷',
    'мексик': '🇲🇽', 'mexico': '🇲🇽',
    'юар': '🇿🇦', 'south africa': '🇿🇦',
  };
  for (final entry in flags.entries) {
    if (n.contains(entry.key)) return entry.value;
  }
  return '🌐';
}

/// Turns transport exceptions into text a customer can act on.
String humanizeError(Object error) {
  final text = error.toString();
  if (text.contains('SocketTimeoutException') || text.contains('TimeoutException') || text.contains('timed out')) {
    return 'сервер не ответил, попробуйте ещё раз';
  }
  if (text.contains('UnknownHostException') || text.contains('Failed host lookup')) {
    return 'нет связи с сервером, проверьте интернет';
  }
  if (text.contains('SocketException') || text.contains('Connection reset')) {
    return 'соединение прервано, проверьте интернет';
  }
  if (text.contains('HandshakeException') || text.contains('SSL')) {
    return 'не удалось установить защищённое соединение';
  }
  return text.replaceFirst('PlatformException(', '').replaceFirst('Exception: ', '');
}
const _alphaPalettes = alphaPalettes;
AlphaPalette get _palette => alphaPalette;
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
      final palette = _alphaPalettes[themeId.clamp(0, alphaPalettes.length - 1).toInt()];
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
            height: 74,
            backgroundColor: palette.panel,
            elevation: 0,
            indicatorColor: palette.accent.withOpacity(.16),
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            iconTheme: MaterialStateProperty.resolveWith((states) => IconThemeData(
              color: states.contains(MaterialState.selected) ? palette.accent : palette.muted,
              size: states.contains(MaterialState.selected) ? 25 : 23,
            )),
            labelTextStyle: MaterialStateProperty.resolveWith((states) => TextStyle(
              fontSize: 12,
              fontWeight: states.contains(MaterialState.selected) ? FontWeight.w900 : FontWeight.w600,
              color: states.contains(MaterialState.selected) ? palette.accent : palette.muted,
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
  bool loading = true, busy = false, connected = false, connecting = false, guest = false, loggedOut = false, showPassword = false, trialExpired = false, guestUnavailable = false;
  int trialExpiresAt = 0;
  String access = 'Проверяем доступ…', traffic = '—', usage = '—', expiry = '—', accountEmail = '';
  String trialIdentifier = '';
  String? error;
  int tab = 0, selected = 0, morePage = 0;
  bool sortByPing = false;
  bool _questsVisited = false;
  bool _trialExpanded = false;
  int? latency;
  Set<String> favorites = {};
  bool showFavoritesOnly = false;
  bool killAlwaysOn = false, killLockdown = false;
  bool autoConnect = false;
  bool maintenance = false;
  String maintenanceMessage = '';
  String appVersionLabel = '';
  int appVersionCode = 0;
  int latestVersionCode = 0;
  bool updateAvailable = false;
  bool updateRequired = false;
  String updateUrl = 'https://alphavpnshop.ru/download/';
  bool updatePromptShown = false;
  String updateSha256 = '';
  final ValueNotifier<UpdateProgress> updateProgress = ValueNotifier<UpdateProgress>(const UpdateProgress());
  bool ipv6Enabled = false;
  bool batteryExempt = true;
  bool pingingAll = false;
  final Map<String, int> latencyByServer = {};
  final ValueNotifier<int> latencyRevision = ValueNotifier<int>(0);
  String logs = 'Загрузка журнала…';
  Stopwatch? sessionClock;
  Timer? sessionTicker;
  Duration sessionDuration = Duration.zero;
  int sessionRx = 0, sessionTx = 0, sessionRxRate = 0, sessionTxRate = 0;
  String exitIp = '';
  String trafficUsed = '—', trafficLimit = '—';
  String trafficLine = '', daysText = '', devicesText = '';
  int _trafficPolls = 0, _ipAttempts = 0;
  List<Map<String, dynamic>> servers = [];
  final email = TextEditingController(), password = TextEditingController(), serverSearch = TextEditingController();
  StreamSubscription<dynamic>? vpnEvents;
  final StartAppSdk _startAppSdk = StartAppSdk();
  StartAppRewardedVideoAd? _rewardedAd;
  bool _rewardAdLoading = false;
  bool _rewardAdReady = false;
  String _rewardAdError = '';
  Completer<bool>? _rewardAdResult;

  @override
  void initState() {
    super.initState();
    _loadRewardedAd();
    _loadAutoConnect();
    _loadTunnelSettings();
    native.setMethodCallHandler(_onNativeUpdate);
    WidgetsBinding.instance.addPostFrameCallback((_) => _consumeUpdateResult());
    syncRemoteConfig();
    WidgetsBinding.instance.addObserver(this);
    vpnEvents = events.receiveBroadcastStream().listen((e) {
      if (!mounted || e is! Map) return;
      final active = e['connected'] == true;
      final pending = e['connecting'] == true;
      final imported = e['importedSubscription'] != null;
      final linked = e['accountLinked'] == true;
      final importError = e['importError']?.toString() ?? '';
      if (active) {
        startSessionClock();
        // Measure the selected endpoint after Android confirms the tunnel is active.
        Future.delayed(const Duration(milliseconds: 350), () {
          if (mounted && connected && !pinging) ping();
        });
      } else if (!pending) {
        stopSessionClock();
      }
      setState(() {
        connected = active;
        connecting = pending;
        if (e['emailVerified'] == true) tab = 1;
        if (e['error'] != null) error = e['error'].toString();
      });
      if (imported) {
        // A subscription link arrived from the site cabinet: reload it and show the dashboard.
        run(() async {
          await refresh();
          if (mounted) setState(() => tab = 0);
        });
      }
      if (linked) {
        // The cabinet button also signs the app in, so show the account instead of a login form.
        run(() async {
          await refresh();
          if (!mounted) return;
          final who = accountEmail.isNotEmpty ? accountEmail : 'аккаунт AlphaVPN';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Вход выполнен: $who')));
        });
      }
      if (importError.isNotEmpty) {
        setState(() => error = importError);
      }
    }, onError: (Object e) {
      if (mounted) setState(() { connected = false; connecting = false; error = 'Ошибка связи с VPN-службой: ${humanizeError(e)}'; });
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
      if (mounted) setState(() => error = 'Не удалось проверить состояние VPN: ${humanizeError(e)}');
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
      final onboardingSeen = await native.invokeMethod<bool>('onboarding_seen') ?? false;
      connected = s['connected'] == true;
      connecting = s['connecting'] == true;
      if (connected) startSessionClock();
      await refresh();
      if (!onboardingSeen && mounted) {
        await showFirstRunGuide();
        await native.invokeMethod('onboarding_mark_seen');
      }
    } catch (e) { if (mounted) setState(() { error = e.toString(); loading = false; }); }
  }

  Future<void> showFirstRunGuide() async {
    var page = 0;
    final controller = PageController();
    const steps = [
      (Icons.public_rounded, 'ВЫБЕРИТЕ СЕРВЕР', 'Откройте «Выбор сервера» и выберите подходящую локацию. Для оценки качества подключения можно проверить пинг.'),
      (Icons.power_settings_new_rounded, 'ПОДКЛЮЧИТЕСЬ', 'Нажмите большую кнопку подключения. При первом подключении Android покажет запрос на разрешение VPN — подтвердите его.'),
      (Icons.shopping_bag_outlined, 'УПРАВЛЯЙТЕ ДОСТУПОМ', 'В разделе «Покупка» доступны тарифы и продление подписки. В настройках можно выбрать тему и параметры приложения.'),
    ];
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) => Dialog(
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          backgroundColor: panel,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26), side: BorderSide(color: line)),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .88),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  const AlphaBrandMark(size: 38),
                  const SizedBox(width: 10),
                  const Expanded(child: Text('ДОБРО ПОЖАЛОВАТЬ В ALPHAVPN',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: .6))),
                  Text('${page + 1}/3', style: TextStyle(color: muted, fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(height: 22),
                SizedBox(
                  height: (MediaQuery.of(context).size.height * .27).clamp(150.0, 205.0),
                  child: PageView.builder(
                    controller: controller,
                    itemCount: steps.length,
                    onPageChanged: (value) => updateDialog(() => page = value),
                    itemBuilder: (context, index) {
                      final step = steps[index];
                      // The step text can outgrow the fixed page height on short screens.
                      return SingleChildScrollView(
                        child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 76, height: 76,
                            decoration: BoxDecoration(color: cyan.withOpacity(.12), borderRadius: BorderRadius.circular(24)),
                            child: Icon(step.$1, size: 39, color: cyan),
                          ),
                          const SizedBox(height: 18),
                          Text(step.$2, textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, letterSpacing: .5)),
                          const SizedBox(height: 10),
                          Text(step.$3, textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, height: 1.45, color: muted)),
                        ],
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 10),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(steps.length, (index) =>
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: page == index ? 22 : 7, height: 7,
                    decoration: BoxDecoration(color: page == index ? cyan : line, borderRadius: BorderRadius.circular(8)),
                  ),
                )),
                const SizedBox(height: 22),
                Row(children: [
                  if (page > 0)
                    TextButton(onPressed: () {
                      controller.previousPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
                    }, child: const Text('Назад'))
                  else
                    TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Пропустить')),
                  const Spacer(),
                  FilledButton(
                    onPressed: () {
                      if (page < steps.length - 1) {
                        controller.nextPage(duration: const Duration(milliseconds: 240), curve: Curves.easeOut);
                      } else {
                        Navigator.pop(dialogContext);
                      }
                    },
                    child: Text(page < steps.length - 1 ? 'Далее' : 'Начать'),
                  ),
                ]),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    );
    controller.dispose();
  }

  Future<void> refreshSecurityStatus() async {
    try {
      final status = await native.invokeMapMethod<String, dynamic>('kill_switch_status') ?? {};
      if (!mounted) return;
      setState(() {
        killAlwaysOn = status['alwaysOn'] == true;
        killLockdown = status['lockdown'] == true;
      });
    } catch (e) { logUiError('ui', e); }
  }

  Future<void> openKillSwitchSettings() async {
    try {
      await native.invokeMethod('open_kill_switch_settings');
    } catch (e) {
      if (mounted) setState(() => error = 'Не удалось открыть настройки Android: ${humanizeError(e)}');
    }
  }

  Future<void> refreshLogs() async {
    try {
      final value = await native.invokeMethod<String>('logs_get');
      if (mounted) setState(() => logs = value ?? 'Журнал пуст.');
    } catch (e) {
      if (mounted) setState(() => logs = 'Не удалось загрузить журнал: ${humanizeError(e)}');
    }
  }

  Future<void> clearLogs() async {
    await native.invokeMethod('logs_clear');
    await refreshLogs();
  }

  Future<void> loadTheme() async {
    try {
      final value = await native.invokeMethod<int>('theme_get') ?? 0;
      appThemeNotifier.value = value.clamp(0, alphaPalettes.length - 1).toInt();
    } catch (e) { logUiError('ui', e); }
  }

  Future<void> setTheme(int value) async {
    final safeValue = value.clamp(0, alphaPalettes.length - 1).toInt();
    appThemeNotifier.value = safeValue;
    try {
      await native.invokeMethod('theme_set', {'theme': safeValue});
    } catch (e) {
      if (mounted) setState(() => error = 'Не удалось сохранить тему: ${humanizeError(e)}');
    }
  }

  Future<void> loadFavorites() async {
    try {
      final values = await native.invokeListMethod<String>('favorites_get') ?? [];
      if (mounted) setState(() => favorites = values.toSet());
    } catch (e) { logUiError('ui', e); }
  }

  Future<void> toggleFavorite(String name) async {
    final next = Set<String>.from(favorites);
    if (!next.add(name)) next.remove(name);
    setState(() => favorites = next);
    try { await native.invokeMethod('favorites_set', {'values': next.toList()}); }
    catch (e) { if (mounted) setState(() => error = 'Не удалось сохранить избранное: ${humanizeError(e)}'); }
  }

  void startSessionClock() {
    if (sessionClock != null) return;
    sessionClock = Stopwatch()..start();
    _trafficPolls = 0;
    _ipAttempts = 0;
    _pollSessionTraffic();
    sessionTicker = Timer.periodic(Duration(seconds: 1), (_) {
      if (!mounted || sessionClock == null) return;
      setState(() => sessionDuration = sessionClock!.elapsed);
      _trafficPolls++;
      if (_trafficPolls % 5 == 0) _pollSessionTraffic();
    });
  }

  Future<void> _pollSessionTraffic() async {
    try {
      final value = await native.invokeMapMethod<String, dynamic>('session_traffic');
      if (!mounted || value == null) return;
      setState(() {
        sessionRx = (value['rx'] as num?)?.toInt() ?? 0;
        sessionTx = (value['tx'] as num?)?.toInt() ?? 0;
        sessionRxRate = (value['rxRate'] as num?)?.toInt() ?? 0;
        sessionTxRate = (value['txRate'] as num?)?.toInt() ?? 0;
      });
      // The first request often leaves before the tunnel carries traffic, so retry for a while.
      if (exitIp.isEmpty && _ipAttempts < 24) {
        _ipAttempts++;
        await _loadExitIp();
      }
    } catch (e) { logUiError('ui', e); }
  }

  Future<void> _loadExitIp() async {
    try {
      final value = await native.invokeMethod<String>('exit_ip');
      if (mounted && (value ?? '').isNotEmpty) setState(() { exitIp = value!; _ipAttempts = 0; });
    } catch (e) { logUiError('ui', e); }
  }

  void stopSessionClock() {
    sessionClock?.stop();
    sessionClock = null;
    sessionTicker?.cancel();
    sessionTicker = null;
    if (mounted) setState(() {
      sessionDuration = Duration.zero;
      sessionRx = 0;
      sessionTx = 0;
      sessionRxRate = 0;
      sessionTxRate = 0;
      exitIp = '';
    });
  }

  String get sessionLabel {
    final h = sessionDuration.inHours.toString().padLeft(2, '0');
    final m = (sessionDuration.inMinutes % 60).toString().padLeft(2, '0');
    final sec = (sessionDuration.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$sec';
  }

  Future<void> loadTrialIdentifier() async {
    try {
      final value = await native.invokeMethod<String>('trial_identifier');
      if (mounted) setState(() => trialIdentifier = value ?? '');
    } catch (e) { logUiError('ui', e); }
  }

  Future<void> refresh() async {
    if (mounted) setState(() { loading = true; error = null; });
    try {
      final d = await native.invokeMapMethod<String, dynamic>('refresh') ?? {};
      if (!mounted) return;
      final isGuest = d['guest'] == true;
      final expiresAt = (d['expireEpoch'] as num?)?.toInt() ?? 0;
      final expiredTrial = isGuest && expiresAt > 0 &&
          DateTime.now().millisecondsSinceEpoch ~/ 1000 >= expiresAt;
      final isActive = d['connected'] == true && !expiredTrial;
      if (isActive) {
        startSessionClock();
      } else {
        stopSessionClock();
      }
      if (expiredTrial && d['connected'] == true) {
        try { await native.invokeMethod('disconnect'); } catch (e) { logUiError('ui', e); }
      }
      setState(() {
        servers = expiredTrial ? [] : (d['servers'] as List? ?? [])
            .whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        if (selected >= servers.length) selected = 0;
        access = expiredTrial ? 'Пробный период завершён' : (d['access']?.toString() ?? 'Доступ не загружен');
        traffic = d['traffic']?.toString() ?? '—'; usage = d['usage']?.toString() ?? '—';
        trafficUsed = d['used']?.toString() ?? '—'; trafficLimit = d['limit']?.toString() ?? '—';
        trafficLine = d['trafficLine']?.toString() ?? '';
        daysText = d['daysText']?.toString() ?? '';
        devicesText = d['devicesText']?.toString() ?? '';
        expiry = d['expiry']?.toString() ?? '—';
        accountEmail = d['email']?.toString() ?? '';
        guest = isGuest;
        trialExpiresAt = expiresAt;
        trialExpired = expiredTrial;
        guestUnavailable = false;
        loggedOut = false;
        connected = isActive;
        loading = false;
        if (expiredTrial) error = 'Пробный период закончился. Войдите в аккаунт и купите подписку, чтобы продолжить пользоваться AlphaVPN.';
      });
      if (isGuest) {
        await loadTrialIdentifier();
      } else if (mounted) {
        setState(() => trialIdentifier = '');
      }
    } catch (e) {
      final message = e.toString();
      final normalized = message.toLowerCase();
      final guestDisabled = normalized.contains('гостевой доступ пока не включён') ||
          normalized.contains('гостевой доступ пока не включен');
      final expired = guestDisabled || (guest && (normalized.contains('бесплатный период завершён') ||
          normalized.contains('бесплатный период завершен') ||
          normalized.contains('пробный период завершён') ||
          normalized.contains('пробный период завершен') ||
          normalized.contains('trial expired') ||
          normalized.contains('подписка истекла') ||
          normalized.contains('срок действия истёк') ||
          normalized.contains('срок действия истек') ||
          normalized.contains('http 410')));
      if (expired) {
        try { await native.invokeMethod('disconnect'); } catch (e) { logUiError('ui', e); }
        stopSessionClock();
      }
      if (mounted) setState(() {
        error = guestDisabled ? 'Гостевой доступ недоступен. Войдите в аккаунт или оформите подписку, чтобы пользоваться AlphaVPN.' : (expired ? 'Пробный период закончился. Войдите в аккаунт и купите подписку, чтобы продолжить пользоваться AlphaVPN.' : message);
        if (expired) {
          trialExpired = true;
          guestUnavailable = guestDisabled;
          guest = true;
          servers = [];
          access = 'Пробный период завершён';
          connected = false;
          connecting = false;
          tab = 0;
        } else { access = 'Доступ не загружен'; }
        loading = false;
      });
      if (expired) await loadTrialIdentifier();
    }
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
    final trialTimeExpired = guest && trialExpiresAt > 0 && DateTime.now().millisecondsSinceEpoch ~/ 1000 >= trialExpiresAt;
    if (trialExpired || trialTimeExpired) {
      if (mounted) setState(() { trialExpired = true; tab = 1; });
      throw Exception('Пробный период завершён. Оформите подписку в разделе «Покупка».');
    }
    if (servers.isEmpty) throw Exception('Сначала войдите или получите бесплатный доступ');
    if (mounted) setState(() { connecting = true; error = null; });
    final response = await native.invokeMethod('connect', {'link': servers[selected]['link']});
    if (response == 'permission_required') {
      // Android will resume the service after the user approves the VPN dialog.
      return;
    }
    await waitForVpnStartup();
    if (mounted && connected) await ping();
    await _reportTransport(servers[selected]['link']?.toString() ?? '');
    if (mounted && connected) _reportProof();
  });
  bool pinging = false;

  Future<void> pingAll() async {
    if (pingingAll || servers.isEmpty) return;
    setState(() { pingingAll = true; error = null; });
    try {
      for (final server in servers.take(12)) {
        final link = server['link']?.toString() ?? '';
        if (link.isEmpty) continue;
        try {
          final ms = await native.invokeMethod<int>('ping_server', {'link': link});
          if (ms != null && mounted) {
            setState(() => latencyByServer[link] = ms);
            latencyRevision.value++;
          }
        } catch (e) { logUiError('ui', e); }
      }
    } finally {
      if (mounted) setState(() => pingingAll = false);
    }
  }

  String get _installId => (trialIdentifier.isNotEmpty ? trialIdentifier : accountEmail).trim();

  String get _selectedNodeName =>
      selected >= 0 && selected < servers.length ? (servers[selected]['name']?.toString() ?? '') : '';

  String get _selectedTransport =>
      selected >= 0 && selected < servers.length ? avTransportFromLink(servers[selected]['link']?.toString() ?? '') : '';

  Future<void> _reportTransport(String link, {bool ok = true, int latencyMs = 0}) async {
    final transport = avTransportFromLink(link);
    if (transport.isEmpty) return;
    await avReportTransport(
      transport: transport,
      ok: ok,
      latencyMs: latencyMs,
      node: _selectedNodeName,
      operator: await avCarrierName(),
      installId: _installId,
      appVersion: appVersionLabel,
    );
  }

  /// Тихая проверка доступности: результаты уходят на страницу статуса,
  /// в интерфейсе ничего не показывается.
  Future<void> _reportProof() async {
    final results = await avProveIt();
    if (results.isEmpty) return;
    await avReportCheck(
      results,
      node: _selectedNodeName,
      transport: _selectedTransport,
      installId: _installId,
    );
  }

  Future<void> quickConnect() async {
    if (servers.isEmpty) {
      if (mounted) setState(() => error = 'Локации ещё не загружены. Потяните экран вниз, чтобы обновить.');
      return;
    }
    if (connected) {
      if (mounted) setState(() => error = 'Сначала отключите VPN, затем выберите самую быструю локацию.');
      return;
    }
    if (latencyByServer.isEmpty) await pingAll();
    var bestIndex = -1;
    var bestMs = 1 << 30;
    for (var i = 0; i < servers.length; i++) {
      final ms = latencyByServer[servers[i]['link']?.toString() ?? ''];
      if (ms != null && ms < bestMs) {
        bestMs = ms;
        bestIndex = i;
      }
    }
    if (bestIndex < 0) {
      if (mounted) setState(() => error = 'Не удалось замерить пинг. Выберите локацию вручную.');
      return;
    }
    setState(() {
      selected = bestIndex;
      latency = bestMs;
    });
    await toggle();
  }

  Future<void> ping() async {
    if (pinging || servers.isEmpty || selected >= servers.length) return;
    setState(() { pinging = true; error = null; });
    try {
      final link = servers[selected]['link']?.toString() ?? '';
      final ms = await native.invokeMethod<int>('ping_server', {'link': link});
      if (mounted) setState(() {
        latency = ms;
        if (ms != null && link.isNotEmpty) {
          latencyByServer[link] = ms;
          latencyRevision.value++;
        }
      });
    } catch (e) {
      if (mounted) setState(() {
        latency = null;
        error = 'Пинг сервера не выполнен: ${humanizeError(e)}';
      });
    } finally {
      if (mounted) setState(() => pinging = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Container(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [bg, Color.lerp(bg, panel, .35)!])),
      child: SafeArea(child: IndexedStack(index: tab, children: [
        dashboard(),
        profilePage(),
        morePage == 0 ? toolsHubPage() : morePagePage(),
        _questsVisited ? questsPage() : const SizedBox.shrink(),
      ])),
    ),
    bottomNavigationBar: tab == 0 ? _mmNav() : NavigationBar(
      height: 74, backgroundColor: panel, indicatorColor: cyan.withOpacity(.18), elevation: 0,
      selectedIndex: tab, onDestinationSelected: (v) => setState(() {
        tab = v;
        if (v == 3) _questsVisited = true;
        // Leaving the tools tab should not reopen the last subpage next time.
        if (v != 2) morePage = 0;
      }),
      destinations: [
        NavigationDestination(icon: Icon(Icons.power_settings_new_rounded), label: 'Подключение'),
        NavigationDestination(icon: Icon(Icons.shopping_bag_outlined), label: 'Покупка'),
        NavigationDestination(icon: Icon(Icons.tune_rounded), label: 'Настройки'),
        NavigationDestination(icon: Icon(Icons.emoji_events_outlined), selectedIcon: Icon(Icons.emoji_events_rounded), label: 'Квесты'),
      ]),
  );

  Future<void> _loadAutoConnect() async {
    try {
      final value = await native.invokeMethod<bool>('auto_connect_get') ?? false;
      if (mounted) setState(() => autoConnect = value);
    } catch (e) { logUiError('ui', e); }
  }

  Future<void> setAutoConnect(bool value) async {
    final previous = autoConnect;
    setState(() => autoConnect = value);
    try {
      await native.invokeMethod('auto_connect_set', {'enabled': value});
    } catch (e) {
      if (mounted) setState(() { autoConnect = previous; error = 'Не удалось сохранить автоподключение: ${humanizeError(e)}'; });
    }
  }

  /// Pulls the release manifest and the operator config published by the admin panel.
  Future<void> syncRemoteConfig() async {
    final version = await _fetchJson('https://alphavpnshop.ru/download/version.json');
    final config = await _fetchJson('https://alphavpnshop.ru/download/app-config.json');
    if (!mounted) return;

    Map<dynamic, dynamic>? info;
    try { info = await native.invokeMethod('app_version') as Map?; } catch (e) { logUiError('ui', e); }
    final currentCode = (info?['code'] as num?)?.toInt() ?? 0;
    final currentName = info?['name']?.toString() ?? '';

    final latest = (version['versionCode'] as num?)?.toInt() ?? 0;
    final minCode = (config['minVersionCode'] as num?)?.toInt() ?? 0;
    final dns = (config['dns'] as List?)?.map((e) => e.toString()).where((e) => e.isNotEmpty).toList() ?? const <String>[];
    if (dns.isNotEmpty) {
      try { await native.invokeMethod('dns_set', {'value': dns.take(4).join(',')}); } catch (e) { logUiError('ui', e); }
    }
    if (!mounted) return;

    setState(() {
      appVersionCode = currentCode;
      appVersionLabel = currentName;
      latestVersionCode = latest;
      maintenance = config['maintenance'] == true;
      maintenanceMessage = config['maintenanceMessage']?.toString() ?? '';
      // Split builds ship one APK per ABI; 32-bit phones must take their own file.
      final abi = info?['abi']?.toString() ?? '';
      final needs32 = abi.contains('v7a') || abi.contains('armeabi');
      final url32 = version['url32']?.toString() ?? '';
      final sha32 = version['sha256_32']?.toString() ?? '';
      updateUrl = needs32 && url32.isNotEmpty
          ? url32
          : (version['url']?.toString().isNotEmpty == true
              ? version['url'].toString()
              : 'https://alphavpnshop.ru/download/');
      updateSha256 = needs32 && sha32.isNotEmpty ? sha32 : (version['sha256']?.toString() ?? '');
      updateAvailable = latest > 0 && currentCode > 0 && latest > currentCode;
      updateRequired = updateAvailable &&
          (version['requiredUpdate'] == true || (minCode > 0 && currentCode < minCode));
    });
    if (updateAvailable) {
      // Start pulling the APK right away: by the time the user taps "Обновить" it is on disk.
      if (updateUrl.isNotEmpty) {
        native.invokeMethod('update_prefetch', {'url': updateUrl, 'sha256': updateSha256}).catchError((_) => null);
      }
      await showUpdateDialog();
    }
  }

  Future<dynamic> _onNativeUpdate(MethodCall call) async {
    final args = (call.arguments as Map?) ?? const {};
    switch (call.method) {
      case 'update_progress':
        final done = (args['done'] as num?)?.toDouble() ?? 0;
        final total = (args['total'] as num?)?.toDouble() ?? 0;
        final fraction = total > 0 ? (done / total).clamp(0.0, 1.0).toDouble() : 0.0;
        updateProgress.value = UpdateProgress(
          fraction: fraction,
          label: '${_formatSize(done)} из ${_formatSize(total)}',
          stage: 'downloading',
        );
        break;
      case 'update_stage':
        final stage = (args['stage'] ?? '').toString();
        if (stage.isNotEmpty) {
          updateProgress.value = UpdateProgress(
            fraction: stage == 'downloading' ? updateProgress.value.fraction : 1,
            label: updateProgress.value.label,
            stage: stage,
          );
        }
        break;
      case 'update_result':
        final ok = args['ok'] == true;
        final message = (args['message'] ?? '').toString();
        updateProgress.value = UpdateProgress(
          fraction: 1,
          label: message,
          stage: ok ? 'installed' : 'failed',
          error: ok ? null : message,
        );
        break;
      case 'update_error':
        updateProgress.value = UpdateProgress(
          stage: 'failed',
          error: (args['message'] ?? 'Не удалось скачать обновление').toString(),
        );
        break;
    }
    return null;
  }

  /// Downloads the APK and hands it to the system installer.
  ///
  /// Android shows its own confirmation sheet for sideloaded apps — that is the one tap we
  /// cannot remove. Everything before it (download, hash check, launching the installer) is
  /// automatic, and the file is usually already prefetched. The dialog stays open through every
  /// stage so the user can see what is happening instead of guessing from the network meter.
  Future<void> _startUpdate() async {
    Map<dynamic, dynamic> state = const {};
    try { state = await native.invokeMethod<Map>('update_state') ?? const {}; } catch (e) { logUiError('ui', e); }
    if (state['canInstall'] != true) {
      await _askInstallPermission();
      return;
    }
    if (!mounted) return;
    updateProgress.value = const UpdateProgress(stage: 'downloading', label: 'Подключаемся к серверу…');
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => UpdateDialog(
        progress: updateProgress,
        onRetry: _runInstall,
        onCancel: _cancelUpdate,
      ),
    );
    await _runInstall();
  }

  Future<void> _runInstall() async {
    final label = updateProgress.value.label;
    updateProgress.value = UpdateProgress(
      stage: 'downloading',
      label: label.isEmpty ? 'Подключаемся к серверу…' : label,
    );
    try {
      await native.invokeMethod('update_install', {'url': updateUrl, 'sha256': updateSha256});
    } catch (e) {
      updateProgress.value = UpdateProgress(stage: 'failed', error: humanizeError(e));
    }
  }

  Future<void> _cancelUpdate() async {
    try { await native.invokeMethod('update_cancel'); } catch (e) { logUiError('ui', e); }
    updateProgress.value = const UpdateProgress(stage: 'failed', error: 'Загрузка отменена');
  }

  /// The install can kill the app, so the outcome is reported on the next launch.
  Future<void> _consumeUpdateResult() async {
    Map<String, dynamic>? result;
    try {
      result = await native.invokeMapMethod<String, dynamic>('update_last_result');
    } catch (e) {
      logUiError('ui', e);
      return;
    }
    if (result == null || !mounted) return;
    final message = (result['message'] ?? '').toString();
    if (message.isEmpty) return;
    if (result['ok'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: line)),
        title: const Text('Обновление не установилось', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        content: Text(message, style: TextStyle(color: muted, fontSize: 14, height: 1.45)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('ЗАКРЫТЬ')),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _startUpdate();
            },
            child: const Text('ПОВТОРИТЬ'),
          ),
        ],
      ),
    );
  }

  Future<void> _askInstallPermission() async {
    if (!mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: line)),
        title: const Text('Разрешить обновление', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
        content: Text(
          'Android разрешает ставить обновление только с вашего согласия. Включите «Разрешить установку '
          'из этого источника» для AlphaVPN — это нужно один раз, дальше обновления будут в одно касание.',
          style: TextStyle(color: muted, fontSize: 14, height: 1.45),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('ОТМЕНА')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('ОТКРЫТЬ НАСТРОЙКИ')),
        ],
      ),
    );
    if (go == true) {
      native.invokeMethod('update_request_permission').catchError((_) => null);
    }
  }

  static String _formatSize(double bytes) {
    if (bytes <= 0) return '0 МБ';
    final mb = bytes / (1024 * 1024);
    if (mb < 1) return '${(bytes / 1024).toStringAsFixed(0)} КБ';
    return '${mb.toStringAsFixed(mb < 10 ? 1 : 0)} МБ';
  }

  Future<Map<String, dynamic>> _fetchJson(String url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final response = await request.close().timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return const {};
      final body = await response.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : const {};
    } catch (_) {
      return const {};
    } finally {
      client.close(force: true);
    }
  }

  Future<void> showUpdateDialog() async {
    if (!mounted || updatePromptShown || !updateAvailable) return;
    updatePromptShown = true;
    final canSkip = !updateRequired;
    await showDialog<void>(
      context: context,
      barrierDismissible: canSkip,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: line)),
        title: Text(updateRequired ? 'Требуется обновление' : 'Доступно обновление',
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
        content: Text(
          updateRequired
              ? 'Эта версия приложения больше не поддерживается. Установите новую, чтобы продолжить пользоваться VPN.'
              : 'Вышла новая версия AlphaVPN. Обновление займёт пару минут.',
          style: TextStyle(color: muted, fontSize: 14, height: 1.45),
        ),
        actions: [
          if (canSkip) TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('ПОЗЖЕ')),
          FilledButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _startUpdate();
            },
            child: const Text('ОБНОВИТЬ'),
          ),
        ],
      ),
    );
  }

  Future<void> _loadTunnelSettings() async {
    try {
      final ipv6 = await native.invokeMethod<bool>('ipv6_get') ?? false;
      final exempt = await native.invokeMethod<bool>('battery_status') ?? true;
      if (mounted) setState(() { ipv6Enabled = ipv6; batteryExempt = exempt; });
    } catch (e) { logUiError('ui', e); }
  }

  Future<void> setIpv6(bool value) async {
    final previous = ipv6Enabled;
    setState(() => ipv6Enabled = value);
    try {
      await native.invokeMethod('ipv6_set', {'enabled': value});
    } catch (e) {
      if (mounted) setState(() { ipv6Enabled = previous; error = 'Не удалось сохранить настройку IPv6: ${humanizeError(e)}'; });
    }
  }

  Future<void> requestBatteryExemption() async {
    try {
      await native.invokeMethod('request_battery_exemption');
      await Future<void>.delayed(const Duration(milliseconds: 800));
      final exempt = await native.invokeMethod<bool>('battery_status') ?? batteryExempt;
      if (mounted) setState(() => batteryExempt = exempt);
    } catch (e) {
      if (mounted) setState(() => error = 'Не удалось открыть настройки батареи: ${humanizeError(e)}');
    }
  }

  /// Measured endpoints first, the rest keep the subscription order.
  List<int> _sortedServerOrder() {
    final order = List<int>.generate(servers.length, (i) => i);
    order.sort((a, b) {
      final la = latencyByServer[servers[a]['link']?.toString() ?? ''];
      final lb = latencyByServer[servers[b]['link']?.toString() ?? ''];
      if (la == null && lb == null) return a.compareTo(b);
      if (la == null) return 1;
      if (lb == null) return -1;
      return la.compareTo(lb);
    });
    return order;
  }

  Future<void> openServerPicker() async {
    if (servers.isEmpty) {
      if (mounted) setState(() => tab = 1);
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Mm.cream,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(0))),
      builder: (sheetContext) => SizedBox(
        height: MediaQuery.of(sheetContext).size.height * .82,
        child: SafeArea(
          child: Column(children: [
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: const BoxDecoration(
                color: Mm.cream,
                border: Border(bottom: BorderSide(color: Mm.ink, width: Mm.borderWidth)),
              ),
              child: Row(children: [
                Container(
                  color: Mm.ink,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Text('СТРАНЫ', style: mmDisplay(size: 11, color: Mm.cream)),
                ),
                const SizedBox(width: 10),
                MmChip(text: '${servers.length}', color: Mm.yellow),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.pop(sheetContext),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: Mm.white,
                      border: Border.all(color: Mm.ink, width: Mm.borderWidth),
                      boxShadow: const [BoxShadow(color: Mm.ink, offset: Offset(3, 3), blurRadius: 0)],
                    ),
                    child: const Icon(Icons.close_rounded, size: 16, color: Mm.ink),
                  ),
                ),
              ]),
            ),
            Expanded(child: ValueListenableBuilder<int>(
              valueListenable: latencyRevision,
              builder: (context, _, __) {
                final order = _sortedServerOrder();
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                  itemCount: order.length,
                  itemBuilder: (context, position) {
                    final index = order[position];
                    final name = servers[index]['name']?.toString() ?? 'Сервер';
                    final chosen = selected == index;
                    final ms = latencyByServer[servers[index]['link']?.toString() ?? ''];
                    final code = _mmCountry(name);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: MmBlock(
                        color: chosen ? Mm.ink : Mm.white,
                        shadow: 4,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                        onTap: connected
                            ? null
                            : () {
                                setState(() {
                                  selected = index;
                                  latency = null;
                                });
                                Navigator.pop(sheetContext);
                                Future.delayed(const Duration(milliseconds: 250), () {
                                  if (mounted && !connected) ping();
                                });
                              },
                        child: Row(children: [
                          Container(
                            width: 32,
                            height: 28,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: chosen ? Mm.yellow : Mm.cream,
                              border: Border.all(color: chosen ? Mm.yellow : Mm.ink, width: 2),
                            ),
                            child: Text(code, style: mmDisplay(size: 8, color: Mm.ink, spacing: .3)),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(
                                name.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: mmDisplay(size: 10.5, color: chosen ? Mm.cream : Mm.ink, spacing: -.2),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                chosen ? 'ВЫБРАНА' : (connected ? 'ОТКЛЮЧИТЕ VPN ДЛЯ СМЕНЫ' : 'НАЖМИТЕ, ЧТОБЫ ВЫБРАТЬ'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: mmLabel(size: 6, color: chosen ? Mm.blueTint : Mm.grey, spacing: 1),
                              ),
                            ]),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            ms == null ? '—' : '$ms',
                            style: mmDisplay(size: 10, color: chosen ? Mm.yellow : Mm.ink, spacing: 0),
                          ),
                        ]),
                      ),
                    );
                  },
                );
              },
            )),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
              child: MmPrimaryButton(
                label: pingingAll ? 'ПИНГ…' : 'СКАНИРОВАТЬ ПИНГ',
                icon: Icons.refresh_rounded,
                onTap: pingingAll ? null : pingAll,
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _mmNav() => Container(
        key: const ValueKey('mm-nav'),
        decoration: const BoxDecoration(
          color: Mm.cream,
          border: Border(top: BorderSide(color: Mm.ink, width: Mm.borderWidth)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(children: [
              _mmNavItem(0, Icons.power_settings_new_rounded, 'Подключение'),
              _mmNavItem(1, Icons.shopping_bag_outlined, 'Покупка'),
              _mmNavItem(2, Icons.tune_rounded, 'Настройки'),
              _mmNavItem(3, Icons.emoji_events_outlined, 'Квесты'),
            ]),
          ),
        ),
      );

  Widget _mmNavItem(int index, IconData icon, String label) {
    final active = tab == index;
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() {
          tab = index;
          if (index == 3) _questsVisited = true;
          if (index != 2) morePage = 0;
        }),
        child: Container(
          margin: const EdgeInsets.fromLTRB(4, 6, 4, 6),
          decoration: BoxDecoration(
            color: active ? Mm.blue : Colors.transparent,
            border: Border.all(color: active ? Mm.ink : Colors.transparent, width: 2),
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 17, color: active ? Colors.white : Mm.ink.withOpacity(.65)),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: mmBody(
                size: 6.5,
                weight: FontWeight.w800,
                spacing: .2,
                color: active ? Colors.white : Mm.ink.withOpacity(.65),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget header() => Padding(
    padding: const EdgeInsets.fromLTRB(2, 8, 2, 12),
    child: Row(children: [
      const AlphaBrandMark(size: 48),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('ALPHAVPN', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 2.0)),
        SizedBox(height: 3),
        Text('PRIVATE NETWORK', style: TextStyle(fontSize: 13, color: muted, letterSpacing: 2.1, fontWeight: FontWeight.w700)),
      ])),
      if (daysLeft != null)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: cyan.withOpacity(.10),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: cyan.withOpacity(.35)),
            ),
            child: Text(
              daysLeft! <= 0 ? 'истекает' : '$daysLeft ${_pluralDays(daysLeft!)}',
              style: TextStyle(fontSize: 11, color: cyan, fontWeight: FontWeight.w900),
            ),
          ),
        ),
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

  // ── Neo-memphis main screen ────────────────────────────────────────────────
  Widget dashboard() {
    final on = connected;
    final serverName = servers.isEmpty ? 'Выбрать сервер' : (servers[selected]['name']?.toString() ?? 'Сервер');
    final selectedLink = servers.isEmpty ? '' : (servers[selected]['link']?.toString() ?? '');
    final latency = latencyByServer[selectedLink];
    final days = daysLeft;
    return Container(
      color: Mm.cream,
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, viewport) => RefreshIndicator(
            onRefresh: refresh,
            color: Mm.blue,
            backgroundColor: Mm.cream,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: (viewport.maxHeight - 26).clamp(0.0, double.infinity)),
                child: IntrinsicHeight(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _mmHeader(days),
                    const SizedBox(height: 14),
                    MmBand(
                      text: on
                          ? 'ЗАЩИЩЕНО · ${sessionLabel.isEmpty ? "00:00:00" : sessionLabel}'
                          : connecting
                              ? 'ПОДКЛЮЧЕНИЕ…'
                              : 'НЕ ЗАЩИЩЕНО',
                      background: on ? Mm.ink : Mm.red,
                      dotColor: on ? Mm.green : Mm.cream,
                    ),
                    if (maintenance) ...[
                      const SizedBox(height: 10),
                      _mmBanner(
                        maintenanceMessage.trim().isEmpty
                            ? 'Идут технические работы. Подключение может быть недоступно.'
                            : maintenanceMessage.trim(),
                        Mm.red,
                        Icons.construction_rounded,
                      ),
                    ],
                    if (days != null && days <= 3) ...[
                      const SizedBox(height: 10),
                      _mmBanner(
                        days <= 0 ? 'Срок доступа истёк' : 'Доступ заканчивается через $days дн.',
                        Mm.yellow,
                        Icons.schedule_rounded,
                        action: 'ПРОДЛИТЬ',
                        onAction: () => setState(() => tab = 1),
                      ),
                    ],
                    if (usagePercent != null && usagePercent! >= 85 && !trialExpired) ...[
                      const SizedBox(height: 10),
                      _mmBanner('Трафик почти израсходован ($usage)', Mm.yellow, Icons.data_usage_rounded,
                          action: 'ПРОДЛИТЬ', onAction: () => setState(() => tab = 1)),
                    ],
                    if (on && !killAlwaysOn) ...[
                      const SizedBox(height: 10),
                      _mmBanner('Kill Switch выключен: при обрыве трафик пойдёт открыто', Mm.yellow,
                          Icons.security_rounded,
                          action: 'НАСТРОИТЬ', onAction: () => setState(() { tab = 2; morePage = 4; })),
                    ],
                    const SizedBox(height: 16),
                    _mmStage(on),
                    const SizedBox(height: 18),
                    _mmStats(on),
                    const SizedBox(height: 12),
                    _mmServerBlock(serverName, latency),
                    if (on) ...[
                      const SizedBox(height: 10),
                      _mmSessionInfo(),
                    ],
                    const SizedBox(height: 10),
                    _mmSubscription(days),
                    const SizedBox(height: 10),
                    MmBand(
                      text: on ? 'БЕЗ ЛОГОВ · БЕЗ РЕКЛАМЫ · СВОИ СЕРВЕРЫ' : 'ТРАФИК ОТКРЫТ · ВКЛЮЧИТЕ VPN',
                      background: on ? Mm.ink : Mm.red,
                      dotColor: Colors.transparent,
                      dense: true,
                    ),
                    if (error != null && !trialExpired) ...[
                      const SizedBox(height: 10),
                      _mmBanner(error!, Mm.red, Icons.error_outline_rounded),
                    ],
                    if (guest || trialExpired) ...[
                      const SizedBox(height: 12),
                      _trialCard(),
                    ],
                    const Spacer(),
                    const SizedBox(height: 14),
                    _mmFoot(),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _mmHeader(int? days) => Row(children: [
        Transform.rotate(
          angle: -.035,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            color: Mm.ink,
            child: Text('ALPHA VPN', style: mmDisplay(size: 12, color: Mm.cream, spacing: -.2)),
          ),
        ),
        const Spacer(),
        if (days != null)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: MmChip(
              text: days <= 0 ? 'ИСТЕКАЕТ' : '$days ${_pluralDays(days).toUpperCase()}',
              color: days <= 3 ? Mm.red : Mm.yellow,
              textColor: days <= 3 ? Colors.white : Mm.ink,
            ),
          ),
        GestureDetector(
          onTap: refresh,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: Mm.white,
              border: Border.all(color: Mm.ink, width: Mm.borderWidth),
              boxShadow: const [BoxShadow(color: Mm.ink, offset: Offset(3, 3), blurRadius: 0)],
            ),
            child: const Icon(Icons.refresh_rounded, size: 18, color: Mm.ink),
          ),
        ),
      ]);

  Widget _mmStage(bool on) => SizedBox(
        height: 214,
        child: Stack(alignment: Alignment.center, children: [
          Positioned(
            right: 8,
            top: 0,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: List.generate(
                16,
                (_) => Container(width: 4, height: 4, color: Mm.blue.withOpacity(.85)),
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 26,
            child: Icon(Icons.gesture_rounded, size: 40, color: Mm.ink.withOpacity(.85)),
          ),
          Positioned(
            right: 4,
            bottom: 8,
            child: Transform.rotate(
              angle: .785,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(color: Mm.yellow, border: Border.all(color: Mm.ink, width: Mm.borderWidth)),
              ),
            ),
          ),
          Tooltip(
            message: 'Подключиться к самой быстрой локации',
            triggerMode: TooltipTriggerMode.manual,
            child: Semantics(
            button: true,
            label: on ? 'Отключить VPN' : 'Подключить VPN',
            child: GestureDetector(
            onTap: busy || connecting ? null : toggle,
            onLongPress: busy || connecting ? null : quickConnect,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 186,
              height: 186,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? Mm.blue : Mm.cream,
                border: Border.all(color: Mm.ink, width: Mm.borderWidth),
                boxShadow: const [BoxShadow(color: Mm.ink, offset: Offset(8, 8), blurRadius: 0)],
              ),
              child: Center(
                child: connecting
                    ? SizedBox(
                        width: 40,
                        height: 40,
                        child: CircularProgressIndicator(strokeWidth: 3, color: on ? Colors.white : Mm.red),
                      )
                    : Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(
                          on ? 'ОТКЛЮЧИТЬ' : 'ВКЛЮЧИТЬ',
                          style: mmDisplay(size: 14, color: on ? Colors.white : Mm.red),
                        ),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 26),
                          child: Text(
                            servers.isEmpty
                                ? 'НЕТ СЕРВЕРОВ'
                                : '${_mmCountry(servers[selected]['name']?.toString() ?? '')} · ${latency == null ? "—" : "$latency МС"}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: mmBody(
                              size: 9,
                              weight: FontWeight.w700,
                              spacing: 1.4,
                              color: on ? Mm.blueTint : Mm.grey,
                            ),
                          ),
                        ),
                      ]),
              ),
            ),
          ),
            ),
          ),
        ]),
      );

  Widget _mmStats(bool on) => Row(children: [
        MmStat(label: 'ВНИЗ', value: on ? _formatBytes(sessionRxRate) : '—', color: Mm.yellow),
        const SizedBox(width: 8),
        MmStat(label: 'ВВЕРХ', value: on ? _formatBytes(sessionTxRate) : '—'),
        const SizedBox(width: 8),
        MmStat(
          label: 'СЕССИЯ',
          value: on ? sessionLabel : '00:00:00',
          color: Mm.red,
          valueColor: Colors.white,
        ),
      ]);

  Widget _mmServerBlock(String name, int? latency) => MmBlock(
        onTap: openServerPicker,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('СЕРВЕР', style: mmLabel(size: 6.5)),
              const SizedBox(height: 3),
              Text(name.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: mmDisplay(size: 11, spacing: -.2)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            color: Mm.ink,
            child: Text(latency == null ? '— МС' : '$latency МС',
                style: mmDisplay(size: 9.5, color: Mm.cream, spacing: .2)),
          ),
        ]),
      );

  Widget _mmSubscription(int? days) {
    final left = days == null ? '—' : '$days ${_pluralDays(days)}'.toUpperCase();
    final traffic = trafficLine.isNotEmpty
        ? trafficLine
        : (trafficLimit.trim().isEmpty || trafficLimit.trim() == '—'
            ? trafficUsed
            : '$trafficUsed из $trafficLimit');
    final expiryLine = expiry == '—' ? access : 'действует до $expiry';
    final daysLine = daysText.isNotEmpty
        ? (traffic.isEmpty ? daysText : '$daysText · $traffic')
        : traffic;
    return MmBlock(
      color: Mm.yellow,
      onTap: () => setState(() => tab = 1),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('ПОДПИСКА', style: mmLabel(size: 6.5)),
          const Spacer(),
          Text(left, style: mmDisplay(size: 11, spacing: .2)),
        ]),
        const SizedBox(height: 8),
        _mmTicks(days),
        const SizedBox(height: 8),
        Text(expiryLine,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: mmBody(size: 9.5, weight: FontWeight.w700, color: Mm.ink.withOpacity(.78))),
        if (daysLine.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(daysLine,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mmBody(size: 9.5, weight: FontWeight.w700, color: Mm.ink.withOpacity(.6))),
          ),
      ]),
    );
  }

  Widget _mmSessionInfo() => MmBlock(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Column(children: [
          Row(children: [
            Text('IP-АДРЕС', style: mmLabel(size: 6.5)),
            const Spacer(),
            Text(exitIp.isEmpty ? '…' : exitIp,
                style: mmBody(size: 10.5, weight: FontWeight.w800, spacing: .3)),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            Text('ЗА СЕССИЮ', style: mmLabel(size: 6.5)),
            const Spacer(),
            Text(_formatBytes(sessionRx + sessionTx),
                style: mmBody(size: 10.5, weight: FontWeight.w800, spacing: .3)),
          ]),
        ]),
      );

  Widget _mmTicks(int? days) {
    final total = 30;
    final filled = days == null ? 0 : ((days.clamp(0, total) / total) * 24).ceil();
    return Row(
      children: List.generate(24, (i) => Expanded(
        child: Container(
          margin: EdgeInsets.only(right: i == 23 ? 0 : 2),
          height: 8,
          color: i < filled ? Mm.ink : Mm.ink.withOpacity(.16),
        ),
      )),
    );
  }

  Widget _mmFoot() => Container(
        padding: const EdgeInsets.only(top: 10),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Mm.ink, width: Mm.borderWidth))),
        child: Row(children: [
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() { tab = 2; morePage = 3; }),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('ПОДДЕРЖКА', style: mmBody(size: 8, weight: FontWeight.w800, spacing: 1.2)),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => tab = 2),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('НАСТРОЙКИ',
                    textAlign: TextAlign.right, style: mmBody(size: 8, weight: FontWeight.w800, spacing: 1.2)),
              ),
            ),
          ),
        ]),
      );

  Widget _mmBanner(String text, Color color, IconData icon, {String? action, VoidCallback? onAction}) => MmBlock(
        color: color,
        shadow: 4,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        onTap: onAction,
        child: Row(children: [
          Icon(icon, size: 16, color: Mm.ink),
          const SizedBox(width: 9),
          Expanded(
            child: Text(text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: mmBody(size: 10, weight: FontWeight.w700, height: 1.25)),
          ),
          if (action != null) ...[
            const SizedBox(width: 8),
            Text(action, style: mmLabel(size: 7, color: Mm.ink, spacing: 1)),
          ],
        ]),
      );

  /// "Германия H1" -> "DE": two letters for the sticker squares.
  String _mmCountry(String name) {
    final n = name.toLowerCase();
    const codes = <String, String>{
      'герман': 'DE', 'german': 'DE', 'нидерланд': 'NL', 'netherland': 'NL',
      'финлянд': 'FI', 'finland': 'FI', 'швец': 'SE', 'sweden': 'SE',
      'сша': 'US', 'usa': 'US', 'америк': 'US', 'франц': 'FR', 'france': 'FR',
      'польш': 'PL', 'poland': 'PL', 'турц': 'TR', 'turkey': 'TR',
      'британ': 'GB', 'london': 'GB', 'лондон': 'GB', 'росси': 'RU', 'russia': 'RU',
      'казах': 'KZ', 'армен': 'AM', 'грузи': 'GE', 'латв': 'LV', 'литв': 'LT',
      'эстон': 'EE', 'испан': 'ES', 'итал': 'IT', 'канад': 'CA', 'япон': 'JP',
      'сингапур': 'SG', 'инди': 'IN', 'корея': 'KR', 'гонконг': 'HK',
    };
    for (final entry in codes.entries) {
      if (n.contains(entry.key)) return entry.value;
    }
    final upper = name.replaceAll(RegExp(r'[^A-Za-zА-Яа-я]'), '');
    return upper.isEmpty ? '··' : upper.substring(0, upper.length >= 2 ? 2 : 1).toUpperCase();
  }

  /// Строка выбранного сервера: тап открывает выбор страны.

  String _formatBytes(int bytes) {
    const units = ['Б', 'КБ', 'МБ', 'ГБ'];
    var value = bytes.toDouble();
    var unit = 0;
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024;
      unit++;
    }
    final text = unit == 0 || value >= 100 ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
    return '$text ${units[unit]}';
  }

  String _pluralDays(int days) {
    final mod10 = days % 10;
    final mod100 = days % 100;
    if (mod10 == 1 && mod100 != 11) return 'день';
    if (mod10 >= 2 && mod10 <= 4 && (mod100 < 12 || mod100 > 14)) return 'дня';
    return 'дней';
  }

  /// "42%" -> 42, "∞" -> null.
  int? get usagePercent {
    if (!usage.contains('%')) return null;
    return int.tryParse(usage.replaceAll(RegExp(r'[^0-9]'), ''));
  }

  int? get daysLeft {
    if (trialExpiresAt <= 0) return null;
    final seconds = trialExpiresAt - DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return (seconds / 86400).ceil();
  }

  Widget _trialCard() {
    final unavailable = guestUnavailable;
    final tint = trialExpired || unavailable ? const Color(0xFFFFB56B) : cyan;
    final title = unavailable
        ? 'ГОСТЕВОЙ ДОСТУП НЕДОСТУПЕН'
        : (trialExpired ? 'ПРОБНАЯ ПОДПИСКА ЗАВЕРШЕНА' : 'ПРОБНАЯ ПОДПИСКА');
    final summary = unavailable
        ? 'Доступ отключён на сервере'
        : (trialExpired
            ? 'Период закончился — выберите тариф'
            : (trialExpiresAt > 0 ? 'до $expiry · $access' : access));
    final details = unavailable
        ? 'Гостевой доступ отключён на сервере. Войдите в аккаунт или выберите тариф в разделе «Покупка».'
        : (trialExpired
            ? 'Бесплатный период закончился. Выберите тариф в разделе «Покупка».'
            : (trialExpiresAt > 0
                ? 'Бесплатный доступ действует до $expiry. $access'
                : '$access. После окончания пробного периода потребуется подписка.'));
    return _surface(InkWell(
      onTap: () => setState(() => _trialExpanded = !_trialExpanded),
      borderRadius: BorderRadius.circular(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(trialExpired ? Icons.lock_clock_rounded : Icons.card_giftcard_rounded, color: tint, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: tint, letterSpacing: .35)),
            const SizedBox(height: 3),
            Text(summary, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: muted)),
          ])),
          Icon(_trialExpanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: muted),
        ]),
        if (_trialExpanded) ...[
          const SizedBox(height: 10),
          Text(details, style: TextStyle(fontSize: 11, color: muted, height: 1.35)),
          if (trialIdentifier.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: SelectableText(
                'ID: $trialIdentifier',
                maxLines: 2,
                style: TextStyle(fontSize: 10, color: muted, height: 1.25, fontWeight: FontWeight.w600),
              )),
              IconButton(
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: EdgeInsets.zero,
                tooltip: 'Скопировать ID пробного доступа',
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: trialIdentifier));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Идентификатор скопирован')),
                  );
                },
                icon: Icon(Icons.copy_rounded, size: 16, color: cyan),
              ),
            ]),
          ],
          if (trialExpired) ...[
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: OutlinedButton.icon(
                onPressed: () => setState(() => tab = 1),
                icon: const Icon(Icons.login_rounded, size: 16),
                label: const Text('ВОЙТИ'),
              )),
              const SizedBox(width: 8),
              Expanded(child: FilledButton.icon(
                onPressed: () => setState(() => tab = 1),
                icon: const Icon(Icons.shopping_bag_outlined, size: 16),
                label: const Text('КУПИТЬ'),
              )),
            ]),
          ],
        ],
      ]),
    ));
  }

  Widget _maintenanceBanner() {
    final text = maintenanceMessage.trim().isEmpty
        ? 'Идут технические работы. Подключение может быть недоступно.'
        : maintenanceMessage.trim();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFA4B8).withOpacity(.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFA4B8).withOpacity(.45)),
      ),
      child: Row(children: [
        const Icon(Icons.construction_rounded, color: Color(0xFFFFA4B8), size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
      ]),
    );
  }

  Widget _trafficBanner() => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: const Color(0xFFFFA4B8).withOpacity(.12),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFFFA4B8).withOpacity(.45)),
    ),
    child: Row(children: [
      const Icon(Icons.data_usage_rounded, color: Color(0xFFFFA4B8), size: 20),
      const SizedBox(width: 10),
      Expanded(child: Text('Трафик почти израсходован ($usage). Продлите тариф, чтобы не потерять доступ.',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.3))),
      TextButton(onPressed: () => setState(() => tab = 1), child: const Text('ПРОДЛИТЬ')),
    ]),
  );

  Widget _killSwitchBanner() => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: const Color(0xFFFFC56E).withOpacity(.12),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xFFFFC56E).withOpacity(.45)),
    ),
    child: Row(children: [
      const Icon(Icons.security_rounded, color: Color(0xFFFFC56E), size: 20),
      const SizedBox(width: 10),
      const Expanded(child: Text('Kill Switch не включён: при обрыве трафик пойдёт в открытую сеть.',
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, height: 1.3))),
      TextButton(onPressed: () => setState(() => morePage = 4), child: const Text('НАСТРОИТЬ')),
    ]),
  );

  Widget _expiryBanner() {
    final days = daysLeft ?? 0;
    final text = days <= 0 ? 'Срок доступа истёк' : 'Доступ заканчивается через $days дн.';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFC56E).withOpacity(.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFFC56E).withOpacity(.45)),
      ),
      child: Row(children: [
        const Icon(Icons.schedule_rounded, color: Color(0xFFFFC56E), size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
        TextButton(onPressed: () => setState(() => tab = 1), child: const Text('ПРОДЛИТЬ')),
      ]),
    );
  }

  Widget _miniStat(String label, String value) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: TextStyle(fontSize: 13, color: muted, fontWeight: FontWeight.w800, letterSpacing: .8)),
    const SizedBox(height: 5),
    Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
  ]);

  Widget serverPage() {
    final filtered = servers.asMap().entries.where((e) {
      final name = e.value['name']?.toString() ?? '';
      return name.toLowerCase().contains(serverSearch.text.trim().toLowerCase()) && (!showFavoritesOnly || favorites.contains(name));
    }).toList();
    if (sortByPing) {
      filtered.sort((a, b) {
        final la = latencyByServer[a.value['link']?.toString() ?? ''];
        final lb = latencyByServer[b.value['link']?.toString() ?? ''];
        if (la == null && lb == null) return 0;
        if (la == null) return 1;
        if (lb == null) return -1;
        return la.compareTo(lb);
      });
    }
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
      const SizedBox(height: 9),
      Row(children: [
        Expanded(child: _filterPill(sortByPing ? 'Сорт. по пингу' : 'Без сортировки', latencyByServer.length, sortByPing,
          () => setState(() => sortByPing = !sortByPing))),
        const SizedBox(width: 9),
        Expanded(child: _filterPill(pingingAll ? 'Замер…' : 'Замерить пинг', servers.length, false, pingingAll ? () {} : pingAll)),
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
                  child: Center(child: Text(flagFor(name), style: const TextStyle(fontSize: 23)))),
                const SizedBox(width: 13),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 5),
                  Text(chosen ? 'ВЫБРАННЫЙ МАРШРУТ' : connected ? 'НЕДОСТУПНО ПРИ ПОДКЛЮЧЕНИИ' : 'ГОТОВ К ПОДКЛЮЧЕНИЮ',
                    style: TextStyle(fontSize: 13, letterSpacing: .65, fontWeight: FontWeight.w800, color: chosen ? cyan : muted)),
                ])),
                if (latencyByServer[servers[i]['link']?.toString() ?? ''] != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text('${latencyByServer[servers[i]['link']?.toString() ?? '']} мс',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900,
                        color: latencyByServer[servers[i]['link']?.toString() ?? '']! < 120 ? const Color(0xFF48D6A0)
                          : latencyByServer[servers[i]['link']?.toString() ?? '']! < 250 ? const Color(0xFFFFC56E) : const Color(0xFFFFA4B8))),
                  ),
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
        Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: active ? cyan : muted)),
        const SizedBox(width: 6),
        Text('$count', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: active ? cyan : muted)),
      ]),
    ),
  );

  Future<void> _loadRewardedAd() async {
    if (_rewardAdLoading || _rewardAdReady) return;
    _rewardAdLoading = true;
    var configured = false;
    try {
      configured = await native.invokeMethod<bool>('ads_available') ?? false;
    } catch (e) { logUiError('ui', e); }
    if (!configured) {
      if (mounted) setState(() {
        _rewardAdLoading = false;
        _rewardAdReady = false;
        _rewardAdError = 'Реклама не подключена: в сборке нет App ID Start.io';
      });
      return;
    }
    if (mounted) setState(() => _rewardAdError = '');
    try {
      final ad = await _startAppSdk.loadRewardedVideoAd(
        onAdNotDisplayed: () {
          _completeAd(false);
          _rewardedAd?.dispose();
          _rewardedAd = null;
          if (mounted) setState(() {
            _rewardAdReady = false;
            _rewardAdLoading = false;
            _rewardAdError = 'Start.io не смог показать загруженный ролик.';
          });
          _loadRewardedAd();
        },
        onAdHidden: () {
          _completeAd(false);
          _rewardedAd?.dispose();
          _rewardedAd = null;
          if (mounted) setState(() {
            _rewardAdReady = false;
            _rewardAdLoading = false;
          });
          _loadRewardedAd();
        },
        onVideoCompleted: () => _completeAd(true),
      );
      if (!mounted) {
        ad.dispose();
        return;
      }
      setState(() {
        _rewardedAd = ad;
        _rewardAdReady = true;
        _rewardAdLoading = false;
        _rewardAdError = '';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _rewardAdLoading = false;
        _rewardAdReady = false;
        _rewardAdError = 'Start.io: ${humanizeError(e)}';
      });
    }
  }

  void _completeAd(bool watched) {
    final pending = _rewardAdResult;
    _rewardAdResult = null;
    if (pending != null && !pending.isCompleted) pending.complete(watched);
  }

  /// Shows the Start.io rewarded video and resolves true only when it played to the end.
  Future<bool> _showRewardedAd() async {
    var ad = _rewardedAd;
    if (ad == null) {
      await _loadRewardedAd();
      ad = _rewardedAd;
    }
    if (ad == null) {
      _notify(_rewardAdError.isNotEmpty ? 'Реклама недоступна: $_rewardAdError' : 'Реклама ещё загружается. Повторите через несколько секунд.');
      return false;
    }
    final pending = Completer<bool>();
    _rewardAdResult = pending;
    setState(() {
      _rewardedAd = null;
      _rewardAdReady = false;
    });
    try {
      final shown = await ad.show();
      if (!shown && mounted) setState(() => _rewardAdError = 'Start.io не подтвердил показ ролика.');
    } catch (e) {
      if (mounted) setState(() => _rewardAdError = 'Ошибка показа Start.io: ${humanizeError(e)}');
      _completeAd(false);
    } finally {
      ad.dispose();
      if (mounted) _loadRewardedAd();
    }
    return pending.future.timeout(const Duration(minutes: 3), onTimeout: () => false);
  }

  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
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
            Text('ТЕКУЩИЙ ПЛАН', style: TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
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
        Text('СЕССИЯ', style: TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: .9)),
        const SizedBox(height: 5), Text(connected ? sessionLabel : '—', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
      ]))),
      const SizedBox(width: 10),
      Expanded(child: _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.bolt_rounded, color: cyan, size: 21), const SizedBox(height: 11),
        Text('ПИНГ СЕРВЕРА', style: TextStyle(color: muted, fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: .9)),
        const SizedBox(height: 5), Text(latency == null ? '—' : '$latency мс', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
      ]))),
    ]),
    const SizedBox(height: 12),
    SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: refresh, icon: const Icon(Icons.refresh_rounded), label: const Text('ОБНОВИТЬ ДАННЫЕ'))),
    SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: busy ? null : ping, icon: const Icon(Icons.network_check_rounded), label: const Text('ПРОВЕРИТЬ ПИНГ СЕРВЕРА'))),
    const SizedBox(height: 14),
    _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(width: 42, height: 42, decoration: BoxDecoration(color: cyan.withOpacity(.13), borderRadius: BorderRadius.circular(13)), child: Icon(Icons.card_giftcard_rounded, color: cyan, size: 23)),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('КВЕСТЫ ЗА ДОСТУП', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: .7)),
          const SizedBox(height: 4),
          Text('Ролик, ежедневный вход, друзья — часы и дни подписки бесплатно.', style: TextStyle(color: muted, fontSize: 10)),
        ])),
        Icon(_rewardAdReady ? Icons.check_circle_rounded : Icons.hourglass_top_rounded, color: _rewardAdReady ? const Color(0xFF8EB9A5) : muted, size: 19),
      ]),
      const SizedBox(height: 12),
      SizedBox(width: double.infinity, child: FilledButton.icon(
        onPressed: () => setState(() { tab = 3; _questsVisited = true; }),
        icon: const Icon(Icons.emoji_events_rounded, size: 18),
        label: const Text('ОТКРЫТЬ КВЕСТЫ'),
      )),
    ])),
    if (guest) ...[
      const SizedBox(height: 10),
      _surface(Row(children: [Icon(Icons.card_giftcard_rounded, color: cyan), const SizedBox(width: 10), Expanded(child: Text('Сейчас используется гостевой доступ. Войдите в аккаунт, чтобы управлять подпиской и покупками.', style: TextStyle(color: muted, fontSize: 11)))])),
    ],
    if (error != null) _errorPanel(),
  ]);

  Widget profilePage() => AccountCenter(
    email: accountEmail,
    guest: guest,
    connected: connected,
    hasSubscription: !guest && servers.isNotEmpty,
    access: access,
    expiry: expiry,
    traffic: trafficUsed,
    usage: usage,
    limit: trafficLimit,
    devicesText: devicesText,
    onAccountChanged: refresh,
  );

  Widget questsPage() => QuestsPage(showRewardedAd: _showRewardedAd, onGranted: refresh);

  Widget splitTunnelPage() => SplitTunnelPage(header: _moreHeader('Раздельное туннелирование'), connected: connected);

  Widget supportPage() => SupportPage(header: _moreHeader('Поддержка'), signedIn: !guest, accountEmail: accountEmail);


  Widget morePagePage() {
    switch (morePage) {
      case 1: return settingsPage();
      case 2: return statisticsPage();
      case 3: return diagnosticsPage();
      case 4: return securityPage();
      case 5: return helpPage();
      case 6: return aboutPage();
      case 7: return splitTunnelPage();
      case 8: return supportPage();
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
          Text(subtitle, style: TextStyle(fontSize: 12, color: muted, height: 1.3)),
        ])),
        if (value != null) Padding(padding: const EdgeInsets.only(right: 6), child: Text(value, style: TextStyle(fontSize: 12, color: muted, fontWeight: FontWeight.w700))),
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
      const SizedBox(height: 17),
      _eyebrow('МОНИТОРИНГ'),
      const SizedBox(height: 9),
      _toolTile('Статистика', 'Трафик, длительность сессии, срок доступа и пинг VPN-сервера.', Icons.query_stats_rounded, 2),
      _toolTile('Диагностика', 'Проверка состояния VPN и журнал событий с копированием.', Icons.monitor_heart_outlined, 3),
      const SizedBox(height: 8),
      _eyebrow('ПРИЛОЖЕНИЕ'),
      const SizedBox(height: 9),
      _toolTile('Настройки', 'Темы оформления и параметры интерфейса.', Icons.tune_rounded, 1),
      _toolTile('Раздельное туннелирование', 'Приложения, которые работают мимо VPN.', Icons.call_split_rounded, 7),
      _toolTile('Поддержка', 'Обращения и переписка — та же очередь, что и на сайте.', Icons.support_agent_rounded, 8),
      _toolTile('Помощь и FAQ', 'Ответы на частые вопросы о подключении и доступе.', Icons.help_outline_rounded, 5),
      _toolTile('О приложении', 'Версия клиента, сведения о сборке и конфиденциальности.', Icons.info_outline_rounded, 6),
    ],
  );


  Widget settingsPage() => ListView(
    physics: const BouncingScrollPhysics(),
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
    children: [
      const Text('Оформление', style: TextStyle(fontSize: 29, fontWeight: FontWeight.w900, letterSpacing: -.8)),
      const SizedBox(height: 7),
      Text('Выберите стиль интерфейса. Изменения применяются сразу ко всем экранам.', style: TextStyle(color: muted, fontSize: 14, height: 1.45)),
      const SizedBox(height: 24),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.palette_outlined, color: cyan, size: 23),
          const SizedBox(width: 11),
          const Expanded(child: Text('Темы приложения', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
        ]),
        const SizedBox(height: 15),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: alphaPalettes.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.18,
          ),
          itemBuilder: (context, index) {
            final p = alphaPalettes[index];
            final selectedTheme = appThemeNotifier.value == index;
            return InkWell(
              onTap: () => setTheme(index),
              borderRadius: BorderRadius.circular(17),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: selectedTheme ? cyan.withOpacity(.12) : bg.withOpacity(.55),
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(color: selectedTheme ? cyan : line, width: selectedTheme ? 1.5 : 1),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 54, height: 38,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(11),
                        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [p.background, p.panel]),
                        border: Border.all(color: p.line),
                      ),
                      child: Center(child: Container(
                        width: 22, height: 22,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: p.accent, boxShadow: [BoxShadow(color: p.accent.withOpacity(.45), blurRadius: 8)]),
                      )),
                    ),
                    const SizedBox(height: 8),
                    Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      if (selectedTheme) Icon(Icons.check_circle_rounded, color: cyan, size: 15),
                      if (selectedTheme) const SizedBox(width: 4),
                      Flexible(child: Text(p.brightness == Brightness.light ? 'Светлая' : 'Тёмная',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: muted))),
                    ]),
                  ],
                ),
              ),
            );
          },
        ),
      ])),
      const SizedBox(height: 16),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(batteryExempt ? Icons.battery_charging_full_rounded : Icons.battery_alert_rounded,
            color: batteryExempt ? const Color(0xFF48D6A0) : const Color(0xFFFFC56E), size: 23),
          const SizedBox(width: 11),
          const Expanded(child: Text('Работа в фоне', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          Text(batteryExempt ? 'РАЗРЕШЕНО' : 'ОГРАНИЧЕНО',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900,
              color: batteryExempt ? const Color(0xFF48D6A0) : const Color(0xFFFFC56E))),
        ]),
        const SizedBox(height: 8),
        Text(batteryExempt
            ? 'Android не ограничивает работу VPN в фоне.'
            : 'Система может отключать VPN для экономии заряда. Разрешите работу без ограничений.',
          style: TextStyle(color: muted, fontSize: 14, height: 1.45)),
        if (!batteryExempt) ...[
          const SizedBox(height: 14),
          SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: requestBatteryExemption,
            icon: const Icon(Icons.battery_saver_rounded),
            label: const Text('РАЗРЕШИТЬ РАБОТУ В ФОНЕ'),
          )),
        ],
      ])),
      const SizedBox(height: 16),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.alt_route_rounded, color: ipv6Enabled ? const Color(0xFF48D6A0) : muted, size: 23),
          const SizedBox(width: 11),
          const Expanded(child: Text('IPv6 в туннеле', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          Switch(value: ipv6Enabled, onChanged: setIpv6),
        ]),
        const SizedBox(height: 8),
        Text('Включайте, только если ваши серверы поддерживают IPv6. Иначе часть сайтов может не открываться.',
          style: TextStyle(color: muted, fontSize: 14, height: 1.45)),
      ])),
      const SizedBox(height: 16),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.restart_alt_rounded, color: autoConnect ? const Color(0xFF48D6A0) : muted, size: 23),
          const SizedBox(width: 11),
          const Expanded(child: Text('Автоподключение', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          Switch(value: autoConnect, onChanged: setAutoConnect),
        ]),
        const SizedBox(height: 8),
        Text('Поднимать VPN сразу после перезагрузки телефона. Работает, пока в Android выдано разрешение VPN.',
          style: TextStyle(color: muted, fontSize: 14, height: 1.45)),
      ])),
      const SizedBox(height: 16),
      _surface(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(killAlwaysOn && killLockdown ? Icons.power_rounded : Icons.power_off_rounded,
            color: killAlwaysOn && killLockdown ? const Color(0xFF48D6A0) : muted, size: 23),
          const SizedBox(width: 11),
          const Expanded(child: Text('Kill Switch', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
          Text(killAlwaysOn && killLockdown ? 'ВКЛЮЧЁН' : 'ВЫКЛЮЧЕН',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: killAlwaysOn && killLockdown ? const Color(0xFF48D6A0) : muted)),
        ]),
        const SizedBox(height: 8),
        Text('Блокировка интернета при отключении VPN.',
          style: TextStyle(color: muted, fontSize: 14, height: 1.45)),
        const SizedBox(height: 14),
        SizedBox(width: double.infinity, child: OutlinedButton.icon(
          onPressed: openKillSwitchSettings,
          icon: const Icon(Icons.power_settings_new_rounded),
          label: const Text('НАСТРОИТЬ KILL SWITCH'),
        )),
      ])),
      const SizedBox(height: 16),
      _surface(Row(children: [
        Icon(Icons.info_outline_rounded, color: muted, size: 21),
        const SizedBox(width: 11),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Версия приложения ${appVersionLabel.isEmpty ? '—' : appVersionLabel}',
            style: TextStyle(color: muted, fontSize: 14)),
          if (appVersionCode > 0)
            Text('Сборка $appVersionCode${updateAvailable ? ' · доступна ${latestVersionCode}' : ''}',
              style: TextStyle(color: muted, fontSize: 12)),
        ])),
        if (updateAvailable)
          TextButton(onPressed: showUpdateDialog, child: const Text('ОБНОВИТЬ'))
        else
          TextButton(
            onPressed: () async {
              await syncRemoteConfig();
              if (!mounted) return;
              if (!updateAvailable) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('У вас последняя версия')));
              }
            },
            child: const Text('ПРОВЕРИТЬ'),
          ),
      ])),
      const SizedBox(height: 16),
      _surface(
        InkWell(
          onTap: () => setState(() => morePage = 8),
          borderRadius: BorderRadius.circular(14),
          child: Row(children: [
            Icon(Icons.support_agent_rounded, color: cyan, size: 24),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Поддержка', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 3),
              Text('Обращения и переписка', style: TextStyle(color: muted, fontSize: 13)),
            ])),
            Icon(Icons.chevron_right_rounded, color: cyan),
          ]),
        ),
      ),
    ],
  );

  Widget _securityLine(String title, bool enabled) => Row(children: [
    Icon(enabled ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
      color: enabled ? Color(0xFF7DB69B) : muted, size: 18),
    SizedBox(width: 8),
    Expanded(child: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
    Text(enabled ? 'ВКЛЮЧЕНО' : 'НЕ ВКЛЮЧЕНО',
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800,
        color: enabled ? Color(0xFF7DB69B) : muted)),
  ]);

  Widget _eyebrow(String text) => Text(text, style: TextStyle(color: cyan, fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 2));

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
      Text(title, style: TextStyle(fontSize: 12, color: muted, letterSpacing: 1, fontWeight: FontWeight.bold)),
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
        Text('СООБЩЕНИЕ', style: TextStyle(color: Color(0xFFFFA0B1), fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 1))]),
      SizedBox(height: 8), Text(error!, style: TextStyle(color: Color(0xFFFFC1CB), fontSize: 13)),
      if (guest && servers.isEmpty) Align(alignment: Alignment.centerRight, child: TextButton.icon(
        onPressed: busy ? null : retryGuest, icon: Icon(Icons.refresh_rounded), label: Text('ПОВТОРИТЬ')),
      ),
    ])));
}

/// Gentle pulse for the connect button while the tunnel is coming up.
class _Pulse extends StatefulWidget {
  const _Pulse({required this.child});

  final Widget child;

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))..repeat(reverse: true);
  late final Animation<double> _scale =
      Tween<double>(begin: .92, end: 1.06).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(scale: _scale, child: widget.child);
}
