import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/main.dart';

/// The ping/traffic row used to sit at the end of the scroll view, so on a phone it slid under the
/// tab bar. It is pinned above the tabs now and must stay fully visible on short screens.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const native = MethodChannel('alphavpn/native');
  const events = EventChannel('alphavpn/events');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
      switch (call.method) {
        case 'app_version':
          return {'code': 32, 'name': '3.7.5'};
        case 'servers':
          return <Map<String, dynamic>>[
            {'name': 'Германия', 'link': 'vless://de', 'flag': '🇩🇪'},
          ];
        case 'status':
          return {'connected': false, 'connecting': false};
        case 'favorites_get':
          return <String>[];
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

  for (final size in const [Size(393, 851), Size(360, 740), Size(320, 640)]) {
    testWidgets('main screen fits ${size.width.toInt()}x${size.height.toInt()} without overflow',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(AlphaVpnApp());
      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.takeException(), isNull);

      // The three readings and the plan block are the spine of the screen.
      expect(find.text('ВНИЗ'), findsOneWidget);
      expect(find.text('ВВЕРХ'), findsOneWidget);
      expect(find.text('СЕССИЯ'), findsOneWidget);
      expect(find.text('ПОДПИСКА'), findsOneWidget);

      // The power button must never slide under the tab bar.
      final button = find.text('ВКЛЮЧИТЬ');
      expect(button, findsOneWidget);
      final nav = tester.getRect(find.byKey(const ValueKey('mm-nav')));
      expect(tester.getRect(button).bottom, lessThanOrEqualTo(nav.top),
          reason: 'power button must sit above the tab bar');
    });
  }
}
