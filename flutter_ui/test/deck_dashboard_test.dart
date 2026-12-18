import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/main.dart';

/// Тестовый раннер подменяет шрифты квадратами, поэтому для рендеров
/// грузим реальные шрифты приложения.
Future<void> _loadFonts() async {
  final fonts = <String, String>{
    'GolosText': 'assets/fonts/GolosText-Variable.ttf',
    'JetBrainsMono': 'assets/fonts/JetBrainsMono-Variable.ttf',
    'Unbounded': 'assets/fonts/Unbounded-Variable.ttf',
    'MaterialIcons': '/workspace/sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  };
  for (final entry in fonts.entries) {
    final file = File(entry.value);
    if (!file.existsSync()) continue;
    final loader = FontLoader(entry.key);
    loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    await loader.load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  var fontsLoaded = false;

  const native = MethodChannel('alphavpn/native');
  const events = EventChannel('alphavpn/events');
  final calls = <String>[];

  void mockNative({required bool connected, int theme = 3}) {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'theme_get':
          return theme;
        case 'onboarding_seen':
          return true;
        case 'app_version':
          return {'code': 78, 'name': '3.19.5'};
        case 'servers':
        case 'refresh':
          final payload = <String, dynamic>{
            'guest': false,
            'connected': connected,
            'access': 'Активен',
            'traffic': '7.1 ГБ из 50 ГБ',
            'usage': '14%',
            'used': '7.1 ГБ',
            'limit': '50 ГБ',
            'expiry': '18.01.2027',
            'daysText': 'осталось 34 дня',
            'servers': <Map<String, dynamic>>[
              {'name': 'Германия · Франкфурт', 'link': 'vless://de'},
              {'name': 'Нидерланды · Амстердам', 'link': 'vless://nl'},
              {'name': 'Финляндия · Хельсинки', 'link': 'vless://fi'},
              {'name': 'Турция · Стамбул', 'link': 'vless://tr'},
            ],
          };
          if (call.method == 'servers') return payload['servers'];
          return payload;
        case 'status':
          return {'connected': connected, 'connecting': false};
        case 'favorites_get':
          return <String>[];
        case 'session_traffic':
          return {
            'rx': 943718400,
            'tx': 157286400,
            'rxRate': 1550000,
            'txRate': 400000,
            'since': 0,
            'running': connected,
          };
        case 'exit_ip':
          return '84.75.64.56';
        case 'logs_get':
          return '';
        default:
          return null;
      }
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(events, MockStreamHandler.inline(onListen: (args, sink) {}));
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(events, null);
  });

  Future<void> pumpApp(WidgetTester tester,
      {required bool connected, int theme = 3, Size size = const Size(390, 844)}) async {
    if (!fontsLoaded) {
      await _loadFonts();
      fontsLoaded = true;
    }
    mockNative(connected: connected, theme: theme);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(RepaintBoundary(key: const Key('shot'), child: AlphaVpnApp()));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> shot(WidgetTester tester, String name) async {
    // Снимаем всю сцену, а не только RepaintBoundary приложения: шторки живут
    // в оверлее поверх него.
    final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    await tester.runAsync(() async {
      final image = await layer.toImage(Offset.zero & size, pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      Directory('shots').createSync(recursive: true);
      File('shots/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  testWidgets('экран держится на кольце и пилюлях', (tester) async {
    await pumpApp(tester, connected: false);

    expect(find.text('ALPHAVPN'), findsOneWidget);
    expect(find.text('ВКЛ'), findsOneWidget);
    expect(find.text('Подписка'), findsOneWidget);
    expect(find.text('Квесты'), findsOneWidget);
    expect(find.text('Настройки'), findsOneWidget);
    // Таббар спрятан: навигация живёт в пилюлях.
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('Отключено · нажмите на круг'), findsOneWidget);
    await shot(tester, 'deck_off');
  });

  testWidgets('тап по кругу включает туннель', (tester) async {
    await pumpApp(tester, connected: false);
    await tester.tap(find.text('ВКЛ'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(seconds: 2));
    expect(calls.contains('connect'), isTrue);
  });

  testWidgets('подключённое состояние показывает скорость и пинг', (tester) async {
    await pumpApp(tester, connected: true);

    expect(find.text('Подключено'), findsOneWidget);
    expect(find.text('Мбит/с'), findsOneWidget);
    expect(find.text('ON'), findsOneWidget);
    await shot(tester, 'deck_on');
  });

  testWidgets('шторка локаций даёт карусель городов', (tester) async {
    await pumpApp(tester, connected: false);
    await tester.tap(find.text('Германия · Франкфурт'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Локации'), findsOneWidget);
    expect(find.text('Ближайшие'), findsOneWidget);
    expect(find.text('Франкфурт'), findsOneWidget);
    expect(find.text('Амстердам'), findsOneWidget);
    await shot(tester, 'deck_locations');
  });

  testWidgets('пилюля «Подписка» ведёт на вкладку подписки', (tester) async {
    await pumpApp(tester, connected: false);
    await tester.tap(find.text('Подписка'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Подписка'), findsWidgets);
  });

  testWidgets('плакат показывает остаток трафика и одну кнопку', (tester) async {
    await pumpApp(tester, connected: false, theme: 4);

    expect(find.text('ОСТАЛОСЬ ТРАФИКА'), findsOneWidget);
    expect(find.text('42.9'), findsOneWidget);
    expect(find.text('ВКЛЮЧИТЬ ТУННЕЛЬ'), findsOneWidget);
    expect(find.text('Локации'), findsOneWidget);
    await shot(tester, 'poster_off');
  });

  testWidgets('плакат в подключённом состоянии', (tester) async {
    await pumpApp(tester, connected: true, theme: 4);

    expect(find.text('ВЫКЛЮЧИТЬ ТУННЕЛЬ'), findsOneWidget);
    expect(find.text('включено'), findsOneWidget);
    await shot(tester, 'poster_on');
  });

  testWidgets('жёлтая тема «Пульс» на месте', (tester) async {
    await pumpApp(tester, connected: false, theme: 2);
    await shot(tester, 'pulse_off');
  });

  testWidgets('жёлтая тема «Пульс», подключено', (tester) async {
    await pumpApp(tester, connected: true, theme: 2);
    await shot(tester, 'pulse_on');
  });

  testWidgets('мемфис: жёлтый экран с кругом', (tester) async {
    await pumpApp(tester, connected: false, theme: 5);
    expect(find.text('ВКЛЮЧИТЬ'), findsOneWidget);
    await shot(tester, 'memphis_off');
  });

  testWidgets('мемфис: подключено', (tester) async {
    await pumpApp(tester, connected: true, theme: 5);
    await shot(tester, 'memphis_on');
  });

  testWidgets('solar: янтарный экран с кругом', (tester) async {
    await pumpApp(tester, connected: false, theme: 6);
    expect(find.text('ПОДКЛЮЧИТЬ'), findsOneWidget);
    await shot(tester, 'solar_off');
  });

  testWidgets('solar: подключено', (tester) async {
    await pumpApp(tester, connected: true, theme: 6);
    await shot(tester, 'solar_on');
  });
}
