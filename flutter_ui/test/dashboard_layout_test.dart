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
    testWidgets('ping and traffic stay visible on ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(AlphaVpnApp());
      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.takeException(), isNull);

      final ping = find.text('ПИНГ');
      final traffic = find.text('ТРАФИК');
      expect(ping, findsOneWidget);
      expect(traffic, findsOneWidget);

      final tabs = tester.getRect(find.byType(NavigationBar));
      for (final finder in [ping, traffic]) {
        final rect = tester.getRect(finder);
        expect(rect.bottom, lessThanOrEqualTo(tabs.top),
            reason: 'stats row must sit above the tab bar');
        expect(rect.top, greaterThanOrEqualTo(0.0));
      }
    });
  }
}
