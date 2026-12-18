import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:startapp_sdk/startapp.dart';
import 'account_center.dart'; // 3.5.0 in-app account
import 'quests_page.dart';
import 'split_tunnel_page.dart';
import 'support_page.dart';
import 'update_dialog.dart';
import 'brand.dart';
import 'deck.dart';
import 'memphis.dart';
import 'solar.dart';
import 'poster.dart';
import 'alpha_theme.dart';
import 'modern.dart';
import 'pulse.dart';
import 'av_live.dart';

part 'screens/secondary_pages.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  appThemeNotifier.value =
      WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark ? 1 : 0;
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
          fontFamily: 'GolosText',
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
            fontFamily: 'GolosText',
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
              backgroundColor: palette.brightness == Brightness.dark ? const Color(0xFFF2F4F7) : const Color(0xFF0F1115),
              foregroundColor: palette.brightness == Brightness.dark ? const Color(0xFF0A0B0D) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              textStyle: const TextStyle(fontFamily: 'GolosText', fontSize: 15, fontWeight: FontWeight.w600),
              elevation: 0,
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: palette.brightness == Brightness.dark ? const Color(0xFFF2F4F7) : const Color(0xFF0F1115),
              side: BorderSide(color: palette.line),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              textStyle: const TextStyle(fontFamily: 'GolosText', fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: palette.accent,
              textStyle: const TextStyle(fontFamily: 'GolosText', fontSize: 13.5, fontWeight: FontWeight.w500),
            ),
          ),
          dialogTheme: DialogThemeData(
            backgroundColor: palette.panel,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            titleTextStyle: TextStyle(fontFamily: 'GolosText', fontSize: 18, fontWeight: FontWeight.w600, color: palette.secondary),
            contentTextStyle: TextStyle(fontFamily: 'GolosText', fontSize: 13.5, height: 1.45, color: palette.muted),
          ),
          snackBarTheme: SnackBarThemeData(
            backgroundColor: palette.brightness == Brightness.dark ? const Color(0xFF23262C) : const Color(0xFF14161A),
            contentTextStyle: const TextStyle(fontFamily: 'GolosText', fontSize: 13, color: Colors.white),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          switchTheme: SwitchThemeData(
            thumbColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? Colors.white : palette.muted),
            trackColor: WidgetStateProperty.resolveWith((states) =>
                states.contains(WidgetState.selected) ? palette.accent : palette.line.withOpacity(.6)),
            trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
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
  String _pickerQuery = '';
  int _pickerFilter = 0;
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
  int _trafficPolls = 0;
  /// Окно графика «Пульса»: последние 48 замеров, Мбит/с.
  final List<double> _downSamples = <double>[];
  final List<double> _upSamples = <double>[];
  List<PLogLine> _tunnelLog = const <PLogLine>[];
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
    if (alphaPalette.terminal) _loadTunnelLog();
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
      // Новым установкам достаётся «Пульс»; нативка мигрирует существующие один раз.
      final value = await native.invokeMethod<int>('theme_get') ?? 2;
      appThemeNotifier.value = value.clamp(0, alphaPalettes.length - 1).toInt();
      if (alphaPalette.terminal) _loadTunnelLog();
    } catch (e) { logUiError('ui', e); }
  }

  Future<void> setTheme(int value) async {
    final safeValue = value.clamp(0, alphaPalettes.length - 1).toInt();
    appThemeNotifier.value = safeValue;
    if (alphaPalette.terminal) _loadTunnelLog();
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
    _pollSessionTraffic();
    sessionTicker = Timer.periodic(Duration(seconds: 1), (_) {
      if (!mounted || sessionClock == null) return;
      setState(() => sessionDuration = sessionClock!.elapsed);
      _trafficPolls++;
      // Пока счётчики только появились, читаем чаще: цифры должны ожить сразу после подключения.
      if (_trafficPolls % (_trafficPolls <= 15 ? 1 : 5) == 0) _pollSessionTraffic();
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
        if (connected) {
          _downSamples.add(sessionRxRate * 8 / 1e6);
          _upSamples.add(sessionTxRate * 8 / 1e6);
          if (_downSamples.length > 48) _downSamples.removeAt(0);
          if (_upSamples.length > 48) _upSamples.removeAt(0);
        }
      });
      if (alphaPalette.terminal) await _loadTunnelLog();
      // Первый запрос часто уходит раньше, чем туннель начнёт пропускать трафик,
      // поэтому адрес перезапрашиваем всё время, пока он неизвестен.
      if (exitIp.isEmpty && _trafficPolls % 3 == 0) await _loadExitIp();
    } catch (e) { logUiError('ui', e); }
  }

  bool _exitIpLoading = false;

  Future<void> _loadExitIp() async {
    // Запрос идёт через туннель и может занять секунды: без флага опросы копились бы.
    if (_exitIpLoading) return;
    _exitIpLoading = true;
    try {
      final value = await native.invokeMethod<String>('exit_ip');
      if (mounted && (value ?? '').isNotEmpty) setState(() => exitIp = value!);
    } catch (e) {
      logUiError('ui', e);
    } finally {
      _exitIpLoading = false;
    }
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
      _downSamples.clear();
      _upSamples.clear();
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
        alphaPalette.solar
            ? solarDashboard()
            : alphaPalette.memphis
                ? memphisDashboard()
            : alphaPalette.poster
                ? posterDashboard()
            : alphaPalette.deck
                ? deckDashboard()
                : (alphaPalette.terminal ? pulseDashboard() : dashboard()),
        profilePage(),
        morePage == 0 ? toolsHubPage() : morePagePage(),
        _questsVisited ? questsPage() : const SizedBox.shrink(),
      ])),
    ),
    // Диск держит навигацию в нижних пилюлях, поэтому системный таббар скрыт.
    bottomNavigationBar: alphaPalette.solar
        ? (tab == 0
            ? SolarTabs(items: [
                ('Подключение', Icons.power_settings_new_rounded, true, () {}),
                ('Покупка', Icons.shopping_bag_outlined, false, () => setState(() => tab = 1)),
                ('Настройки', Icons.tune_rounded, false, () => setState(() { tab = 2; morePage = 0; })),
                ('Квесты', Icons.emoji_events_outlined, false, () => setState(() { tab = 3; _questsVisited = true; })),
              ])
            : _tabs())
        : alphaPalette.memphis
        ? (tab == 0 ? _mmNav() : _tabs())
        : (alphaPalette.deck || alphaPalette.poster)
            ? null
            : _tabs(),
  );

  Widget _tabs() => MTabBar(
        index: tab,
        onTap: (v) => setState(() {
          tab = v;
          if (v == 3) _questsVisited = true;
          // Leaving the tools tab should not reopen the last subpage next time.
          if (v != 2) morePage = 0;
        }),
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
      backgroundColor: M.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (sheetContext) => StatefulBuilder(builder: (sheetContext, setSheetState) {
        final query = _pickerQuery.trim().toLowerCase();
        var order = _sortedServerOrder();
        if (query.isNotEmpty) {
          order = order.where((i) => (servers[i]['name']?.toString() ?? '').toLowerCase().contains(query)).toList();
        }
        if (_pickerFilter == 1) {
          order = order.where((i) {
            final ms = latencyByServer[servers[i]['link']?.toString() ?? ''];
            return ms != null && ms <= 100;
          }).toList();
        } else if (_pickerFilter == 2) {
          order = order.where((i) => favorites.contains(servers[i]['name']?.toString() ?? '')).toList();
        }
        return SizedBox(
          height: MediaQuery.of(sheetContext).size.height * .84,
          child: SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 14, 8),
                child: Row(children: [
                  Text('Локации', style: mText(size: 17, weight: FontWeight.w600, spacing: -.3)),
                  const Spacer(),
                  _mIconButton(Icons.close_rounded, () => Navigator.pop(sheetContext), 'Закрыть'),
                ]),
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: M.card2, borderRadius: BorderRadius.circular(13)),
                child: Row(children: [
                  Icon(Icons.search_rounded, size: 17, color: M.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      autofocus: false,
                      onChanged: (v) => setSheetState(() => _pickerQuery = v),
                      style: mText(size: 13),
                      cursorColor: M.accent,
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: 'Поиск страны',
                        hintStyle: mText(size: 13, color: M.muted),
                      ),
                    ),
                  ),
                ]),
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(color: M.card2, borderRadius: BorderRadius.circular(11)),
                child: Row(children: [
                  _mSegment('Все', 0, setSheetState),
                  _mSegment('Быстрые', 1, setSheetState),
                  _mSegment('Избранное', 2, setSheetState),
                ]),
              ),
              if (alphaPalette.deck && order.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Ближайшие', style: mText(size: 11.5, color: M.muted)),
                  ),
                ),
                DeckCityRail(children: [
                  for (final index in order.take(8))
                    Builder(builder: (context) {
                      final name = servers[index]['name']?.toString() ?? 'Локация';
                      final parts = name.split('·');
                      final city = parts.length > 1 ? parts.sublist(1).join('·').trim() : name;
                      final ms = latencyByServer[servers[index]['link']?.toString() ?? ''];
                      return DeckCityCard(
                        country: _countryCode(name),
                        city: city,
                        ping: ms == null ? '— мс' : '$ms мс',
                        selected: selected == index,
                        onTap: connected
                            ? () {}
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
                      );
                    }),
                ]),
                const SizedBox(height: 6),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Всего узлов: ${order.length}', style: mText(size: 11.5, color: M.muted)),
                ),
              ),
              Expanded(
                child: ValueListenableBuilder<int>(
                  valueListenable: latencyRevision,
                  builder: (context, _, __) => ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                    itemCount: order.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, position) {
                      final index = order[position];
                      final name = servers[index]['name']?.toString() ?? 'Локация';
                      final chosen = selected == index;
                      final ms = latencyByServer[servers[index]['link']?.toString() ?? ''];
                      return Material(
                        color: M.card,
                        borderRadius: BorderRadius.circular(16),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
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
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: chosen ? M.accent.withValues(alpha: .55) : M.line),
                            ),
                            child: Row(children: [
                              Container(
                                width: 38,
                                height: 38,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(color: M.card2, shape: BoxShape.circle),
                                child: Text(_countryCode(name), style: mText(size: 11.5, weight: FontWeight.w700, spacing: .3)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: mText(size: 14, weight: FontWeight.w500)),
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1),
                                    child: Text(chosen ? 'Reality · лучший пинг' : 'Reality',
                                        style: mText(size: 11.5, color: M.muted)),
                                  ),
                                ]),
                              ),
                              Text(ms == null ? '—' : '$ms мс',
                                  style: mText(size: 12, weight: FontWeight.w600, color: chosen ? M.accent : M.muted)),
                              const SizedBox(width: 10),
                              chosen
                                  ? Container(
                                      width: 20,
                                      height: 20,
                                      decoration: BoxDecoration(color: M.accent, shape: BoxShape.circle),
                                      child: const Icon(Icons.check_rounded, size: 13, color: Colors.white),
                                    )
                                  : Container(
                                      width: 20,
                                      height: 20,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(color: M.line, width: 1.5),
                                      ),
                                    ),
                            ]),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              Container(
                margin: const EdgeInsets.fromLTRB(14, 4, 14, 0),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: M.line)),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setAutoConnect(!autoConnect);
                    setSheetState(() {});
                  },
                  child: Row(children: [
                    Icon(Icons.bolt_rounded, size: 17, color: M.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Автовыбор', style: mText(size: 13.5, weight: FontWeight.w500)),
                        Text('самый быстрый узел при подключении', style: mText(size: 11.5, color: M.muted)),
                      ]),
                    ),
                    _mSwitch(autoConnect, (v) {
                      setAutoConnect(v);
                      setSheetState(() {});
                    }),
                  ]),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                child: MButton(
                  label: pingingAll ? 'Измеряем…' : 'Сканировать пинг',
                  kind: pingingAll ? MButtonKind.busy : MButtonKind.primary,
                  onTap: pingingAll ? null : pingAll,
                ),
              ),
            ]),
          ),
        );
      }),
    );
  }

  Widget _mSegment(String label, int value, StateSetter setSheetState) {
    final active = _pickerFilter == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setSheetState(() => _pickerFilter = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: active ? M.card : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: active && !M.dark
                ? const [BoxShadow(color: Color(0x14101828), blurRadius: 3, offset: Offset(0, 1))]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: mText(size: 12, weight: FontWeight.w600, color: active ? M.ink : M.muted),
          ),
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

  // ── Modern main screen ─────────────────────────────────────────────────────
  /// Пульс: кислотный терминал. Лайм — входящий трафик, магента — исходящий.
  Widget pulseDashboard() {
    final on = connected;
    final serverName = servers.isEmpty ? 'ВЫБЕРИТЕ УЗЕЛ' : (servers[selected]['name']?.toString() ?? 'УЗЕЛ');
    final selectedLink = servers.isEmpty ? '' : (servers[selected]['link']?.toString() ?? '');
    final latency = latencyByServer[selectedLink];
    final total = sessionRx + sessionTx;
    final totalText = total >= 1073741824
        ? '${(total / 1073741824).toStringAsFixed(2)} GB'
        : '${(total / 1048576).toStringAsFixed(1)} MB';
    final traffic = trafficLine.isNotEmpty
        ? trafficLine
        : (trafficLimit.trim().isEmpty || trafficLimit.trim() == '—' ? trafficUsed : '$trafficUsed из $trafficLimit');
    final state = on ? 'UP' : (connecting ? 'HANDSHAKE' : 'DOWN');
    return Container(
      color: P.bg,
      child: PGrid(
        child: SafeArea(
          bottom: false,
          child: Column(children: [
            _pHeader(),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                  padding: const EdgeInsets.fromLTRB(14, 2, 14, 14),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight - 16),
                    child: IntrinsicHeight(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  PStrip(state: state, ip: on && exitIp.isNotEmpty ? exitIp : '—', masked: on),
                  const SizedBox(height: 12),
                  PConnectButton(
                    connected: on,
                    connecting: connecting,
                    label: on ? '■ TERMINATE TUNNEL' : (connecting ? '✕ ABORT' : '▶ ESTABLISH TUNNEL'),
                    onTap: busy || connecting ? null : toggle,
                    onLongPress: busy || connecting ? null : quickConnect,
                  ),
                  const SizedBox(height: 14),
                  PCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text('TRAFFIC / LIVE', style: P.text(size: 8.5, color: P.muted, spacing: 1.8)),
                        const Spacer(),
                        _pLegend(P.lime, 'IN'),
                        const SizedBox(width: 10),
                        _pLegend(P.magenta, 'OUT'),
                      ]),
                      const SizedBox(height: 6),
                      PTrafficChart(down: _downSamples, up: _upSamples),
                      const SizedBox(height: 7),
                      Row(children: [
                        Text('↓ ${on ? _mbit(sessionRxRate) : '0.0'}', style: P.text(size: 14, weight: FontWeight.w700, color: P.lime)),
                        const SizedBox(width: 16),
                        Text('↑ ${on ? _mbit(sessionTxRate) : '0.0'}', style: P.text(size: 14, weight: FontWeight.w700, color: P.magenta)),
                        const Spacer(),
                        Text('mb/s', style: P.text(size: 9, color: P.muted)),
                      ]),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    color: P.line,
                    padding: const EdgeInsets.all(1),
                    child: Row(children: [
                      PMetric(label: 'PING', value: latency == null ? '— ms' : '$latency ms', color: P.ok),
                      Container(width: 1, color: P.line),
                      PMetric(label: 'SESSION', value: on ? sessionLabel : '00:00:00'),
                      Container(width: 1, color: P.line),
                      PMetric(label: 'TOTAL', value: on ? totalText : '0.0 MB'),
                      Container(width: 1, color: P.line),
                      PMetric(label: 'PROTO', value: _protoLabel(selectedLink), color: P.volt),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 118),
                      child: PLogCard(lines: _tunnelLog, live: on),
                    ),
                  ),
                  const SizedBox(height: 12),
                  PNodeRow(
                    name: serverName,
                    sub: on ? 'шифрование Reality · туннель поднят' : 'нажмите, чтобы сменить узел',
                    ping: latency == null ? '— ms' : '$latency ms',
                    onTap: openServerPicker,
                  ),
                  const SizedBox(height: 12),
                  _pSubscription(traffic),
                  if (maintenance) ...[
                    const SizedBox(height: 12),
                    _mBanner(
                      maintenanceMessage.trim().isEmpty
                          ? 'Идут технические работы. Подключение может быть недоступно.'
                          : maintenanceMessage.trim(),
                      Icons.construction_rounded,
                    ),
                  ],
                  if (error != null && !trialExpired) ...[
                    const SizedBox(height: 12),
                    _mBanner(error!, Icons.error_outline_rounded),
                  ],
                      ]),
                    ),
                  ),
                ),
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


  // ── Neo-memphis main screen ────────────────────────────────────────────────
  Widget solarDashboard() {
    final on = connected;
    final serverName = servers.isEmpty ? 'Выбрать сервер' : (servers[selected]['name']?.toString() ?? 'Сервер');
    final days = daysLeft;
    final dayText = days == null ? access : (days <= 0 ? 'истёк' : '$days ${_pluralDays(days)}');
    final pingText = (() {
      if (servers.isEmpty) return '—';
      final link = servers[selected]['link']?.toString() ?? '';
      final ms = latencyByServer[link];
      return ms == null ? '—' : '$ms мс';
    })();
    final chips = <(String, bool, VoidCallback)>[
      for (var i = 0; i < servers.length && i < 8; i++)
        (
          () {
            final ms = latencyByServer[servers[i]['link']?.toString() ?? ''];
            final name = servers[i]['name']?.toString() ?? 'Сервер';
            return ms == null ? name : '$name · $ms мс';
          }(),
          i == selected,
          () => setState(() => selected = i),
        ),
    ];
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [alphaPalette.background, Color.lerp(alphaPalette.background, alphaPalette.panel, .42)!],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: refresh,
          color: alphaPalette.accent,
          backgroundColor: alphaPalette.panel,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
            children: [
              SolarHeader(
                country: '',
                server: serverName,
                onPick: openServerPicker,
                onBolt: toggle,
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 286,
                child: SolarPowerCircle(
                  connected: on,
                  connecting: connecting,
                  label: on ? 'ОТКЛЮЧИТЬ' : (connecting ? 'ПОДКЛЮЧЕНИЕ…' : 'ПОДКЛЮЧИТЬ'),
                  note: on ? sessionLabel : '',
                  onTap: toggle,
                ),
              ),
              const SizedBox(height: 12),
              SolarPlan(
                days: dayText,
                traffic: usage,
                expiry: expiry == '—' ? '' : 'действует до $expiry',
                onRenew: () => setState(() => tab = 1),
              ),
              if (chips.isNotEmpty) ...[
                const SizedBox(height: 12),
                SolarChips(items: chips),
              ],
              const SizedBox(height: 14),
              SolarStats(ping: pingText, traffic: traffic, onPing: pingingAll ? () {} : pingAll),
              if (error != null && !trialExpired) ...[
                const SizedBox(height: 12),
                Text(error!, style: TextStyle(fontSize: 12, color: const Color(0xFFFF8A65))),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget memphisDashboard() {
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

  /// Плакат: остаток трафика огромной цифрой, одна кнопка, остальное — ссылки.
  Widget posterDashboard() {
    final P = alphaPalette;
    final left = _trafficLeftGb();
    final pingLabel = latency != null ? '$latency мс' : '—';
    final country = _countryCode((servers.isNotEmpty && selected < servers.length)
        ? (servers[selected]['name']?.toString() ?? '')
        : '');
    final note = trafficUsed == '—'
        ? 'Лимит и остаток подтянутся после входа'
        : '$trafficUsed из $trafficLimit${expiry == '—' ? '' : ' · до $expiry'}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PosterHeader(
          country: country,
          connected: connected,
          connecting: connecting,
          onTap: openServerPicker,
        ),
        const Spacer(),
        PosterFigure(
          value: left == null ? '—' : (left >= 100 ? left.toStringAsFixed(0) : left.toStringAsFixed(1)),
          unit: left == null ? '' : 'ГБ',
          caption: 'ОСТАЛОСЬ ТРАФИКА',
          note: note,
        ),
        const Spacer(),
        Container(height: 2, color: P.secondary),
        const SizedBox(height: 14),
        PosterFacts(items: [
          ('СЕССИЯ', sessionLabel),
          ('ПИНГ', pingLabel),
          ('ПРОТОКОЛ', (servers.isNotEmpty && selected < servers.length)
              ? _protoLabel(servers[selected]['link']?.toString() ?? '')
              : '—'),
        ]),
        const SizedBox(height: 20),
        PosterButton(
          label: connecting
              ? 'ПОДКЛЮЧАЕМСЯ…'
              : connected
                  ? 'ВЫКЛЮЧИТЬ ТУННЕЛЬ'
                  : 'ВКЛЮЧИТЬ ТУННЕЛЬ',
          busy: busy,
          onTap: toggle,
        ),
        const SizedBox(height: 14),
        PosterLinks(items: [
          ('Локации', openServerPicker),
          ('Подписка', () => setState(() => tab = 1)),
          ('Квесты', () => setState(() { _questsVisited = true; tab = 3; })),
          ('Настройки', () => setState(() => tab = 2)),
        ]),
        const SizedBox(height: 6),
      ]),
    );
  }

  /// Остаток трафика в гигабайтах: лимит минус израсходованное.
  double? _trafficLeftGb() {
    final used = _parseGb(trafficUsed);
    final limit = _parseGb(trafficLimit);
    if (used == null || limit == null || limit <= 0) return null;
    final left = limit - used;
    return left < 0 ? 0 : left;
  }

  double? _parseGb(String text) {
    final match = RegExp(r'([\d]+[.,]?[\d]*)\s*(ТБ|TB|ГБ|GB|МБ|MB)?', caseSensitive: false).firstMatch(text);
    if (match == null) return null;
    final value = double.tryParse(match.group(1)!.replaceAll(',', '.'));
    if (value == null) return null;
    final unit = (match.group(2) ?? 'ГБ').toUpperCase();
    if (unit.startsWith('М')) return value / 1024;
    if (unit.startsWith('Т')) return value * 1024;
    return value;
  }

  /// Диск: один объект по центру, остальное — в шторках и вкладках.
  Widget deckDashboard() {
    final P = alphaPalette;
    final inRate = sessionRxRate * 8 / 1000000;
    final outRate = sessionTxRate * 8 / 1000000;
    final nodeName = (servers.isNotEmpty && selected >= 0 && selected < servers.length)
        ? (servers[selected]['name']?.toString() ?? 'Узел не выбран')
        : 'Узел не выбран';
    final pingLabel = latency != null ? '$latency мс' : '—';
    final proto = (servers.isNotEmpty && selected >= 0 && selected < servers.length)
        ? _protoLabel(servers[selected]['link']?.toString() ?? '')
        : '—';
    final state = connecting
        ? 'Подключаемся…'
        : connected
            ? (latency != null ? 'Подключено · $pingLabel' : 'Подключено')
            : 'Отключено · нажмите на круг';

    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: Row(children: [
          Text('ALPHAVPN',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 2.6, color: P.secondary)),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: connected ? P.accent.withValues(alpha: .14) : P.panel,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: connected ? P.accent.withValues(alpha: .45) : P.line),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: connected ? P.accent : (connecting ? const Color(0xFFFFB020) : P.muted),
                ),
              ),
              const SizedBox(width: 6),
              Text(connected ? 'ON' : (connecting ? 'SYNC' : 'OFF'),
                  style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                      color: connected ? P.accent : P.muted)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: DeckNodeBar(
          badge: _countryCode(nodeName),
          title: nodeName,
          subtitle: connected
              ? (latency != null ? 'Reality · $pingLabel' : 'Reality')
              : 'Тап, чтобы сменить узел',
          onTap: openServerPicker,
        ),
      ),
      Expanded(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final side = math.min(math.min(340.0, constraints.maxWidth - 40), constraints.maxHeight - 60);
            return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              DeckDial(
                size: math.max(side, 180),
                connected: connected,
                connecting: connecting,
                inRate: inRate,
                outRate: outRate,
                ping: latency,
                onTap: busy ? () {} : toggle,
              ),
              const SizedBox(height: 12),
              Text(state,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: connected ? P.accent : P.muted)),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                _deckLegend(P.accent, 'IN', connected ? _mbit(sessionRxRate) : '—'),
                const SizedBox(width: 18),
                _deckLegend(const Color(0xFFFF8A5B), 'OUT', connected ? _mbit(sessionTxRate) : '—'),
              ]),
            ]);
          },
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: DeckMetrics(items: [
          ('Сессия', sessionLabel),
          ('Трафик', trafficUsed == '—' ? '—' : '$trafficUsed из $trafficLimit'),
          ('Пинг', pingLabel),
        ]),
      ),
      const SizedBox(height: 6),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Text('Протокол $proto · ${devicesText.isEmpty ? '3 устройства' : devicesText}',
            style: TextStyle(fontSize: 11, color: P.muted)),
      ),
      const SizedBox(height: 16),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Row(children: [
          DeckPill(
            label: 'Подписка',
            badge: daysLeft != null ? '$daysLeft дн.' : null,
            primary: true,
            onTap: () => setState(() => tab = 1),
          ),
          const SizedBox(width: 8),
          DeckPill(label: 'Квесты', onTap: () => setState(() { _questsVisited = true; tab = 3; })),
          const SizedBox(width: 8),
          DeckPill(label: 'Настройки', onTap: () => setState(() => tab = 2)),
        ]),
      ),
    ]);
  }

  /// Легенда колец: входящий и исходящий поток.
  Widget _deckLegend(Color color, String label, String value) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text('$label $value', style: TextStyle(fontSize: 11.5, color: alphaPalette.muted, fontWeight: FontWeight.w600)),
      ]);

  Widget _pHeader() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
        child: Row(children: [
          Text('ALPHAVPN_', style: P.text(size: 14, weight: FontWeight.w700, color: P.lime, spacing: .6)),
          const SizedBox(width: 7),
          Text(appVersionLabel.isEmpty ? '' : 'v$appVersionLabel', style: P.text(size: 9, color: P.muted)),
          const Spacer(),
          GestureDetector(
            onTap: refresh,
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 30,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(border: Border.all(color: P.line)),
              child: Text('\u21bb', style: P.text(size: 14, color: P.muted)),
            ),
          ),
          const SizedBox(width: 10),
          PLed(connected: connected, connecting: connecting),
        ]),
      );

  Widget _pLegend(Color color, String label) => Row(children: [
        Container(width: 8, height: 8, color: color),
        const SizedBox(width: 4),
        Text(label, style: P.text(size: 8.5, color: P.muted, spacing: .8)),
      ]);

  Widget _pSubscription(String traffic) => GestureDetector(
        onTap: () => setState(() => tab = 1),
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          decoration: BoxDecoration(color: P.panel.withValues(alpha: .85), border: Border.all(color: P.line)),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('SUBSCRIPTION', style: P.text(size: 8.5, color: P.muted, spacing: 1.6)),
                const SizedBox(height: 3),
                Text(
                  daysText.isNotEmpty ? daysText : (daysLeft == null ? 'Активна' : (daysLeft! <= 0 ? 'истекла' : 'осталось $daysLeft дн.')),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: P.text(size: 10.5, weight: FontWeight.w700, color: P.ink),
                ),
                const SizedBox(height: 2),
                Text(traffic, maxLines: 1, overflow: TextOverflow.ellipsis, style: P.text(size: 9, color: P.muted)),
              ]),
            ),
            Text('\u203a', style: P.text(size: 16, color: P.muted)),
          ]),
        ),
      );

  /// Мбит/с: в терминале скорость читают в мегабитах, а не в мегабайтах.
  String _mbit(int bytesPerSecond) => (bytesPerSecond * 8 / 1e6).toStringAsFixed(1);

  String _protoLabel(String link) {
    if (link.startsWith('vless')) return 'VLESS';
    if (link.startsWith('vmess')) return 'VMESS';
    if (link.startsWith('trojan')) return 'TROJAN';
    if (link.startsWith('ss://')) return 'SS';
    return '—';
  }

  /// Последние строки журнала для карточки `/var/log/tunnel`.
  Future<void> _loadTunnelLog() async {
    try {
      final text = await native.invokeMethod<String>('logs_get') ?? '';
      final pattern = RegExp(r'^\[\d{4}-\d{2}-\d{2} (\d{2}:\d{2}:\d{2})\] \[([^\]]+)\] (.*)$');
      final parsed = <PLogLine>[];
      for (final raw in text.split('\n')) {
        final match = pattern.firstMatch(raw.trim());
        if (match == null) continue;
        final type = match.group(2)!.toUpperCase();
        final color = switch (type) {
          'ОШИБКА' => P.red,
          'ТРАФИК' => P.muted,
          'VPN' => P.ok,
          'СЕТЬ' => P.volt,
          'UI' => P.dim,
          _ => P.muted,
        };
        parsed.add(PLogLine(match.group(1)!, '${type.toLowerCase()}: ${match.group(3)!}', color));
      }
      if (!mounted) return;
      final tail = parsed.length > 6 ? parsed.sublist(parsed.length - 6) : parsed;
      final changed = tail.length != _tunnelLog.length ||
          (tail.isNotEmpty && (tail.last.text != _tunnelLog.last.text || tail.last.time != _tunnelLog.last.time));
      if (changed) setState(() => _tunnelLog = tail);
    } catch (e) {
      logUiError('ui', e);
    }
  }

  Widget dashboard() {
    final on = connected;
    final serverName = servers.isEmpty ? 'Выбрать локацию' : (servers[selected]['name']?.toString() ?? 'Локация');
    final selectedLink = servers.isEmpty ? '' : (servers[selected]['link']?.toString() ?? '');
    final latency = latencyByServer[selectedLink];
    final days = daysLeft;
    return Container(
      color: M.bg,
      child: SafeArea(
        bottom: false,
        child: Column(children: [
          _mHeader(),
          _mStatusRow(on, days),
          Expanded(
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: Column(children: [
                _mMainCard(serverName, latency, on),
                if (maintenance)
                  _mBanner(
                    maintenanceMessage.trim().isEmpty
                        ? 'Идут технические работы. Подключение может быть недоступно.'
                        : maintenanceMessage.trim(),
                    Icons.construction_rounded,
                  ),
                if (usagePercent != null && usagePercent! >= 85 && !trialExpired)
                  _mBanner('Трафик почти израсходован ($usage)', Icons.data_usage_rounded,
                      action: 'Продлить', onAction: () => setState(() => tab = 1)),
                _mRows(on, days),
                if (error != null && !trialExpired) _mBanner(error!, Icons.error_outline_rounded),
                if (guest || trialExpired) ...[
                  const SizedBox(height: 12),
                  _trialCard(),
                ],

              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(30, 0, 30, 10),
            child: Text(
              'Соединение шифруется протоколом Reality. Журналы не ведутся.',
              textAlign: TextAlign.center,
              maxLines: 2,
              style: mText(size: 11, color: M.muted.withValues(alpha: .8), height: 1.5),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Tooltip(
              message: 'Подключиться к самой быстрой локации',
              triggerMode: TooltipTriggerMode.manual,
              child: Semantics(
                button: true,
                label: on ? 'Отключить VPN' : 'Подключить VPN',
                child: MButton(
                  label: on ? 'Отключить' : connecting ? 'Подключение…' : 'Подключить',
                  kind: on ? MButtonKind.ghost : connecting ? MButtonKind.busy : MButtonKind.primary,
                  onTap: busy || connecting ? null : toggle,
                  onLongPress: busy || connecting ? null : quickConnect,
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _mHeader() => Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 14, 4),
        child: Row(children: [
          Text('AlphaVPN', style: mText(size: 17, weight: FontWeight.w600, spacing: -.3)),
          const Spacer(),
          _mIconButton(Icons.refresh_rounded, refresh, 'Обновить'),
          const SizedBox(width: 6),
          _mIconButton(Icons.settings_outlined, () => setState(() => tab = 2), 'Настройки'),
        ]),
      );

  Widget _mIconButton(IconData icon, VoidCallback onTap, String tooltip) => Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: M.card2, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 18, color: M.muted),
          ),
        ),
      );

  Widget _mStatusRow(bool on, int? days) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 18, 10),
        child: Row(children: [
          MPill(active: on, text: on ? 'Защищено' : connecting ? 'Подключение…' : 'Не защищено'),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                daysText.isNotEmpty ? daysText : (days == null ? '' : (days <= 0 ? 'истёк' : '$days ${_pluralDays(days)}')),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: mText(
                  size: 12,
                  weight: FontWeight.w500,
                  color: days != null && days <= 3 ? M.red : M.muted,
                ),
              ),
            ),
          ),
        ]),
      );

  Widget _mMainCard(String serverName, int? latency, bool on) => MCard(
        child: Column(children: [
          InkWell(
            onTap: openServerPicker,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
              child: Row(children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: M.card2, shape: BoxShape.circle),
                  child: Text(_countryCode(serverName), style: mText(size: 12, weight: FontWeight.w700, spacing: .3)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(serverName, maxLines: 1, overflow: TextOverflow.ellipsis, style: mText(size: 15, weight: FontWeight.w600, spacing: -.2)),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        on
                            ? (latency == null ? 'Reality' : 'Reality · $latency мс')
                            : (latency == null ? 'Нажмите, чтобы сменить' : '$latency мс · нажмите, чтобы сменить'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: mText(size: 12, color: M.muted),
                      ),
                    ),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, size: 20, color: M.muted.withValues(alpha: .5)),
              ]),
            ),
          ),
          Container(height: 1, color: M.line, margin: const EdgeInsets.symmetric(horizontal: 14)),
          Padding(
            padding: const EdgeInsets.only(top: 14, bottom: 4),
            child: Column(children: [
              Text(on ? sessionLabel : '00:00:00',
                  style: mText(size: 30, weight: FontWeight.w600, spacing: -1.2).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('сессия', style: mText(size: 11, color: M.muted)),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 12),
            child: Row(children: [
              _mStat(on ? _mbps(sessionRxRate) : '—', 'МБ/с вниз'),
              _mStat(on ? _mbps(sessionTxRate) : '—', 'МБ/с вверх'),
              _mStat(on && exitIp.isNotEmpty ? exitIp : '—', 'ваш IP', last: true),
            ]),
          ),
        ]),
      );

  Widget _mStat(String value, String label, {bool last = false}) => Expanded(
        child: Container(
          decoration: BoxDecoration(
            border: last ? null : Border(right: BorderSide(color: M.line)),
          ),
          child: Column(children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  style: mText(size: 15, weight: FontWeight.w600, spacing: -.3).copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            ),
            const SizedBox(height: 3),
            Text(label, style: mText(size: 10.5, color: M.muted)),
          ]),
        ),
      );

  Widget _mRows(bool on, int? days) {
    final traffic = trafficLine.isNotEmpty
        ? trafficLine
        : (trafficLimit.trim().isEmpty || trafficLimit.trim() == '—' ? trafficUsed : '$trafficUsed из $trafficLimit');
    final expiryLine = expiry == '—' ? access : 'до $expiry · $traffic';
    return MRows(children: [
      MRow(
        icon: Icons.shield_outlined,
        title: 'Подписка',
        subtitle: expiryLine,
        trailing: Icon(Icons.chevron_right_rounded, size: 20, color: M.muted.withValues(alpha: .5)),
        onTap: () => setState(() => tab = 1),
      ),
    ]);
  }

  Widget _mSwitch(bool value, ValueChanged<bool> onChanged) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(!value),
        // Область нажатия больше самого переключателя: 40×24 в строке нащупать сложно.
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 40,
            height: 24,
            decoration: BoxDecoration(
              color: value ? M.accent : (M.dark ? Colors.white.withValues(alpha: .16) : M.card2),
              borderRadius: BorderRadius.circular(999),
            ),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 180),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                width: 18,
                height: 18,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 3, offset: Offset(0, 1))],
                ),
              ),
            ),
          ),
        ),
      );

  Widget _mBanner(String text, IconData icon, {String? action, VoidCallback? onAction}) => Container(
        margin: const EdgeInsets.fromLTRB(14, 12, 14, 0),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(color: M.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: M.line)),
        child: Row(children: [
          Icon(icon, size: 17, color: M.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis, style: mText(size: 12, height: 1.35)),
          ),
          if (action != null)
            GestureDetector(
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Text(action, style: mText(size: 12, weight: FontWeight.w600, color: M.accent)),
              ),
            ),
        ]),
      );

  String _mbps(int bytesPerSecond) {
    final mb = bytesPerSecond / 1048576;
    return mb >= 1 ? mb.toStringAsFixed(1) : mb.toStringAsFixed(2);
  }

  String _countryCode(String name) {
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

  Widget supportPage() => SupportPage(
        header: _moreHeader('Поддержка'),
        signedIn: !guest,
        accountEmail: accountEmail,
        onOpenLog: () => setState(() => morePage = 3),
      );


  Widget morePagePage() {
    switch (morePage) {
      case 1: return settingsPage();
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
    padding: const EdgeInsets.fromLTRB(6, 10, 12, 4),
    child: Row(children: [
      IconButton(onPressed: () => setState(() => morePage = 0), tooltip: 'Назад', icon: Icon(Icons.arrow_back_rounded, size: 20, color: M.muted)),
      const SizedBox(width: 2),
      Expanded(child: Text(title, style: mText(size: 20, weight: FontWeight.w600, spacing: -.3))),
      IconButton(onPressed: refresh, tooltip: 'Обновить', icon: Icon(Icons.refresh_rounded, size: 20, color: M.muted)),
    ]),
  );

  Widget toolsHubPage() => ListView(
    physics: const BouncingScrollPhysics(),
    padding: const EdgeInsets.only(bottom: 26),
    children: [
      MPageHeader(
        title: 'Настройки',
        subtitle: 'Инструменты, диагностика и параметры приложения',
        trailing: IconButton(
          onPressed: refresh,
          tooltip: 'Обновить',
          icon: Icon(Icons.refresh_rounded, size: 20, color: M.muted),
        ),
      ),
      const MSection('Приложение'),
      MRows(children: [
        _mToolRow('Тема и соединение', 'Оформление, автоподключение и Kill Switch', Icons.tune_rounded, 1),
        _mToolRow('Раздельное туннелирование', 'Приложения, которые работают мимо VPN', Icons.call_split_rounded, 7),
        _mToolRow('Поддержка', 'Обращения и переписка — та же очередь, что и на сайте', Icons.support_agent_rounded, 8),
        _mToolRow('Помощь', 'Ответы на частые вопросы о подключении', Icons.help_outline_rounded, 5),
        _mToolRow('О приложении', 'Версия клиента и сведения о сборке', Icons.info_outline_rounded, 6),
      ]),
      MNote(
        appVersionLabel.isEmpty ? 'AlphaVPN' : 'AlphaVPN ${appVersionLabel} · сборка $appVersionCode',
        icon: Icons.verified_outlined,
        margin: const EdgeInsets.fromLTRB(14, 18, 14, 0),
      ),
    ],
  );

  Widget _mToolRow(String title, String subtitle, IconData icon, int page) => MRow(
        icon: icon,
        title: title,
        subtitle: subtitle,
        trailing: Icon(Icons.chevron_right_rounded, size: 20, color: M.muted.withValues(alpha: .5)),
        onTap: () => setState(() => morePage = page),
      );

  Widget settingsPage() => ListView(
    physics: const BouncingScrollPhysics(),
    padding: const EdgeInsets.only(bottom: 28),
    children: [
      _moreHeader('Настройки'),
      MPageHeader(
        title: 'Тема и соединение',
        subtitle: 'Оформление, автоподключение и защита',
        trailing: const SizedBox(width: 6),
      ),
      const MSection('Тема'),
      MCard(
        margin: const EdgeInsets.symmetric(horizontal: 14),
        padding: const EdgeInsets.all(8),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (var i = 0; i < alphaPalettes.length; i++)
              SizedBox(width: 76, child: _mThemeTile(i)),
          ]),
        ),
      ),
      const MSection('Соединение'),
      MRows(children: [
        MRow(
          icon: Icons.bolt_rounded,
          title: 'Автоподключение',
          subtitle: 'Поднимать VPN после перезагрузки',
          trailing: _mSwitch(autoConnect, setAutoConnect),
        ),
        MRow(
          icon: Icons.alt_route_rounded,
          title: 'IPv6 в туннеле',
          subtitle: 'Только если серверы его поддерживают',
          trailing: _mSwitch(ipv6Enabled, setIpv6),
        ),
        MRow(
          icon: Icons.power_settings_new_rounded,
          title: 'Kill Switch',
          subtitle: killAlwaysOn && killLockdown ? 'Интернет без VPN заблокирован' : 'Выключен — трафик уйдёт открыто',
          trailing: Icon(Icons.chevron_right_rounded, size: 20, color: M.muted.withValues(alpha: .5)),
          onTap: openKillSwitchSettings,
        ),
        MRow(
          icon: Icons.battery_saver_rounded,
          title: 'Работа в фоне',
          subtitle: batteryExempt ? 'Android не ограничивает VPN' : 'Разрешите работу без ограничений',
          trailing: batteryExempt
              ? Text('Разрешено', style: mText(size: 12.5, weight: FontWeight.w500, color: M.accent))
              : GestureDetector(
                  onTap: requestBatteryExemption,
                  child: Text('Разрешить', style: mText(size: 12.5, weight: FontWeight.w600, color: M.accent)),
                ),
        ),
      ]),
      const MSection('Приложение'),
      MRows(children: [
        MRow(
          icon: Icons.system_update_rounded,
          title: 'Версия',
          subtitle: appVersionLabel.isEmpty ? '—' : 'AlphaVPN $appVersionLabel · сборка $appVersionCode',
          trailing: TextButton(
            onPressed: updateAvailable
                ? showUpdateDialog
                : () async {
                    await syncRemoteConfig();
                    if (!mounted) return;
                    if (!updateAvailable) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('У вас последняя версия')));
                    }
                  },
            child: Text(updateAvailable ? 'Обновить' : 'Проверить', style: mText(size: 12.5, weight: FontWeight.w600, color: M.accent)),
          ),
        ),
        MRow(
          icon: Icons.support_agent_rounded,
          title: 'Поддержка',
          subtitle: 'Обращения и переписка',
          trailing: Icon(Icons.chevron_right_rounded, size: 20, color: M.muted.withValues(alpha: .5)),
          onTap: () => setState(() => morePage = 8),
        ),
      ]),
      MNote(
        batteryExempt
            ? 'Android не ограничивает VPN в фоне. Если соединение пропадает, проверьте настройки батареи.'
            : 'Система может отключать VPN для экономии заряда — разрешите работу без ограничений.',
        icon: Icons.info_outline_rounded,
        action: batteryExempt ? null : 'Разрешить',
        onAction: requestBatteryExemption,
        margin: const EdgeInsets.fromLTRB(14, 16, 14, 0),
      ),
    ],
  );

  Widget _mThemeTile(int index) {
    final palette = alphaPalettes[index];
    final selected = appThemeNotifier.value == index;
    return GestureDetector(
      onTap: () => setTheme(index),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.all(3),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        decoration: BoxDecoration(
          color: selected ? M.accent.withValues(alpha: .08) : M.card2,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? M.accent : Colors.transparent, width: 1.5),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            height: 54,
            decoration: BoxDecoration(
              color: palette.background,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: palette.line),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(width: 46, height: 5, decoration: BoxDecoration(color: palette.muted.withValues(alpha: .55), borderRadius: BorderRadius.circular(3))),
                const SizedBox(height: 5),
                Container(
                  width: 30,
                  height: 5,
                  decoration: BoxDecoration(color: palette.accent, borderRadius: BorderRadius.circular(3)),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 9),
          Row(children: [
            Expanded(child: Text(palette.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: mText(size: 13, weight: FontWeight.w500))),
            if (selected) Icon(Icons.check_circle_rounded, size: 15, color: M.accent),
          ]),
          const SizedBox(height: 2),
          Text(palette.brightness == Brightness.light ? 'светлая тема' : 'тёмная тема', style: mText(size: 11, color: M.muted)),
        ]),
      ),
    );
  }

  Widget _securityLine(String title, bool enabled) => Row(children: [
    Icon(enabled ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
      color: enabled ? Color(0xFF7DB69B) : muted, size: 18),
    SizedBox(width: 8),
    Expanded(child: Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
    Text(enabled ? 'ВКЛЮЧЕНО' : 'НЕ ВКЛЮЧЕНО',
      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800,
        color: enabled ? Color(0xFF7DB69B) : muted)),
  ]);

  Widget _eyebrow(String text) => Text(text, style: mText(size: 12, weight: FontWeight.w600, color: M.muted, spacing: .2));

  Widget _surface(Widget child) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: M.card,
      borderRadius: BorderRadius.circular(M.radius),
      border: Border.all(color: M.line),
      boxShadow: M.shadow,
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
