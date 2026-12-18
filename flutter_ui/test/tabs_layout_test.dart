import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/main.dart';

/// The subscription, settings and quests tabs were rebuilt on the same design system as the main
/// screen. They must render without overflow on narrow phones and keep their key content visible.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const native = MethodChannel('alphavpn/native');
  const events = EventChannel('alphavpn/events');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
      switch (call.method) {
        case 'app_version':
          return {'code': 71, 'name': '3.19.1'};
        case 'onboarding_seen':
          return true;
        case 'theme_get':
          return 0;
        case 'servers':
          return <Map<String, dynamic>>[
            {'name': 'Германия', 'link': 'vless://de'},
          ];
        case 'status':
          return {'connected': false, 'connecting': false};
        case 'favorites_get':
          return <String>[];
        case 'plans':
          return <Map<String, dynamic>>[
            {'id': '3m', 'name': '3 месяца', 'days': 90, 'price': 499, 'description': 'Самый популярный выбор', 'popular': true},
          ];
        case 'quests_list':
          return {
            'signed_in': true,
            'bonus_seconds_today': 3600,
            'bonus_seconds_total': 7200,
            'day_cap_seconds': 14400,
            'quests': [
              {'id': 'ad', 'title': 'Реклама за час', 'description': 'Ролик до конца', 'reward_label': '+1 час', 'available': true, 'used': 0, 'limit': 4},
            ],
          };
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

  Future<void> openTab(WidgetTester tester, Size size, String label) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AlphaVpnApp());
    await tester.pump(const Duration(milliseconds: 300));
    final skip = find.text('Пропустить');
    if (skip.evaluate().isNotEmpty) {
      await tester.tap(skip);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text(label).last);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
  }

  for (final size in const [Size(360, 740), Size(320, 640)]) {
    testWidgets('subscription tab fits ${size.width.toInt()} width', (tester) async {
      await openTab(tester, size, 'Подписка');
      expect(tester.takeException(), isNull);
      expect(find.text('Подписка'), findsWidgets);
      expect(find.text('Тарифы, аккаунт и платежи'), findsOneWidget);
    });

    testWidgets('settings tab fits ${size.width.toInt()} width', (tester) async {
      await openTab(tester, size, 'Настройки');
      expect(tester.takeException(), isNull);
      expect(find.text('Приложение'), findsOneWidget);
      expect(find.text('Тема и соединение'), findsOneWidget);
      await tester.tap(find.text('Тема и соединение'));
      await tester.pumpAndSettle();
      expect(find.text('Автоподключение'), findsOneWidget);
      expect(find.text('Kill Switch'), findsOneWidget);
    });

    testWidgets('quests tab fits ${size.width.toInt()} width', (tester) async {
      await openTab(tester, size, 'Квесты');
      expect(tester.takeException(), isNull);
      expect(find.text('сегодня начислено'), findsOneWidget);
      expect(find.text('Получить'), findsOneWidget);
    });
  }
}
