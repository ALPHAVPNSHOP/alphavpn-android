import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/main.dart';

/// Country flags and the quick-connect shortcut were added to the locations and dashboard screens.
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
          return {'code': 36, 'name': '3.9.0'};
        case 'servers':
          return <Map<String, dynamic>>[
            {'name': 'Германия · Frankfurt', 'link': 'vless://de'},
          ];
        case 'status':
          return {'connected': false, 'connecting': false};
        case 'favorites_get':
          return <String>[];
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

  test('flagFor maps location names to country flags', () {
    expect(flagFor('Германия · Frankfurt'), '🇩🇪');
    expect(flagFor('Netherlands Amsterdam'), '🇳🇱');
    expect(flagFor('США · Нью-Йорк'), '🇺🇸');
    expect(flagFor('Финляндия'), '🇫🇮');
    expect(flagFor('Секретный узел'), '🌐');
  });

  testWidgets('dashboard offers the fastest-location shortcut', (tester) async {
    tester.view.physicalSize = const Size(393, 851);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(AlphaVpnApp());
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Подключиться к самой быстрой локации'), findsOneWidget);
  });
}
