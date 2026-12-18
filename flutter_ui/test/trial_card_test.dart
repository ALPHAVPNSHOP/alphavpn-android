import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/main.dart';

/// The trial card used to eat half of the connection screen. It starts as one line and opens on tap.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const native = MethodChannel('alphavpn/native');
  const events = EventChannel('alphavpn/events');

  setUp(() {
    final expires = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 86400;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
      switch (call.method) {
        // Классическая светлая тема: эти тесты проверяют прежний экран «Защита».
        case 'theme_get':
          return 0;
        case 'app_version':
          return {'code': 36, 'name': '3.8.2'};
        case 'refresh':
          return {
            'guest': true,
            'expireEpoch': expires,
            'servers': <Map<String, dynamic>>[],
            'access': 'Пробный доступ · 1 устройство',
            'expiry': '16.12.2026',
            'traffic': '0 МБ',
            'usage': '0 МБ',
            'email': '',
          };
        case 'trial_identifier':
          return 'trial-1234';
        case 'status':
          return {'connected': false, 'connecting': false};
        case 'servers':
          return <Map<String, dynamic>>[];
        case 'favorites_get':
          return <String>[];
        case 'onboarding_seen':
          return true;
        case 'analytics':
          return true;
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

  testWidgets('the trial card is one line until it is tapped', (tester) async {
    tester.view.physicalSize = const Size(393, 851);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(AlphaVpnApp());
    await tester.pump(const Duration(milliseconds: 80));

    expect(find.text('ПРОБНАЯ ПОДПИСКА'), findsOneWidget);
    expect(find.textContaining('до 16.12.2026'), findsWidgets);
    expect(find.textContaining('Бесплатный доступ действует до'), findsNothing);
    expect(find.textContaining('ID: trial-1234'), findsNothing);

    await tester.tap(find.text('ПРОБНАЯ ПОДПИСКА'));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('Бесплатный доступ действует до'), findsOneWidget);
    expect(find.textContaining('ID: trial-1234'), findsOneWidget);
  });
}
