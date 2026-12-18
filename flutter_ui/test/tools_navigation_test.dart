import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/main.dart';

/// The tools hub used to be built by nobody: the tab stack rendered the theme screen directly,
/// so every tile in the hub — support, split tunneling, diagnostics — did nothing at all.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const native = MethodChannel('alphavpn/native');
  const events = EventChannel('alphavpn/events');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
      switch (call.method) {
        // Классическая светлая тема: эти тесты проверяют прежний экран «Защита».
        case 'theme_get':
          return 0;
        case 'app_version':
          return {'code': 51, 'name': '3.14.0'};
        case 'servers':
          return <Map<String, dynamic>>[
            {'name': 'Германия', 'link': 'vless://de'},
          ];
        case 'status':
          return {'connected': false, 'connecting': false};
        case 'favorites_get':
          return <String>[];
        case 'refresh':
          return {
            'guest': false,
            'email': 'user@example.com',
            'active': false,
            'traffic_used': 0,
            'traffic_limit': 0,
            'expires_at': 0,
            'access': 'Активен',
          };
        case 'support_list':
          return {'guest': false, 'tickets': <Map<String, dynamic>>[]};
        case 'split_selected':
          return <String>[];
        case 'split_apps':
          return <Map<String, dynamic>>[];
        default:
          return null;
      }
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(events, MockStreamHandler.inline(onListen: (args, sink) {}));
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(events, null);
  });

  Future<void> openTools(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AlphaVpnApp());
    await tester.pump(const Duration(milliseconds: 300));
    // The first launch tour sits on top of the app and swallows taps.
    final skip = find.text('Пропустить');
    if (skip.evaluate().isNotEmpty) {
      await tester.tap(skip);
      await tester.pumpAndSettle();
    }
    // Every tab shares the same custom bottom bar.
    await tester.tap(find.text('Настройки').first);
    await tester.pumpAndSettle();
  }

  testWidgets('the tools tab shows the hub', (tester) async {
    await openTools(tester);
    expect(find.text('Инструменты, диагностика и параметры приложения'), findsOneWidget);
    expect(find.text('Раздельное туннелирование'), findsOneWidget);
  });

  testWidgets('the support tile opens the ticket screen', (tester) async {
    await openTools(tester);
    await tester.tap(find.text('Поддержка'));
    await tester.pumpAndSettle();

    expect(find.text('Обращений пока нет. Опишите проблему — ответим здесь.'), findsOneWidget);

    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('Инструменты, диагностика и параметры приложения'), findsOneWidget);
  });

  testWidgets('the hub no longer lists statistics and diagnostics', (tester) async {
    await openTools(tester);
    expect(find.text('Статистика'), findsNothing);
    expect(find.text('Диагностика'), findsNothing);
    expect(find.text('Мониторинг'), findsNothing);
  });

  testWidgets('the event log is reachable from the support screen', (tester) async {
    await openTools(tester);
    await tester.tap(find.text('Поддержка'));
    await tester.pumpAndSettle();

    expect(find.text('Журнал событий'), findsOneWidget);
    await tester.tap(find.text('Журнал событий'));
    await tester.pumpAndSettle();

    expect(find.text('Скопировать журнал'), findsOneWidget);
  });

  testWidgets('the split tunnel tile opens the app list', (tester) async {
    await openTools(tester);
    await tester.tap(find.text('Раздельное туннелирование'));
    await tester.pumpAndSettle();

    expect(find.text('Весь трафик идёт через VPN'), findsOneWidget);
  });
}
