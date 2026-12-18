import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/main.dart';

/// TCP ping says "port is open" even when Reality drops the session.
/// The real-traffic probe must surface that as "нет ответа".
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const native = MethodChannel('alphavpn/native');
  const events = EventChannel('alphavpn/events');

  final probed = <String>[];

  setUp(() {
    probed.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
      switch (call.method) {
        case 'app_version':
          return {'code': 80, 'name': '3.20.0'};
        case 'bootstrap':
          return <String, dynamic>{'connected': false, 'connecting': false};
        case 'onboarding_seen':
          return true;
        case 'refresh':
          return <String, dynamic>{
            'servers': <Map<String, dynamic>>[
              {'name': 'Германия', 'link': 'vless://de', 'flag': '🇩🇪'},
              {'name': 'Мёртвая', 'link': 'vless://dead', 'flag': '🇺🇸'},
            ],
            'guest': false,
            'connected': false,
            'access': 'Доступ активен',
          };
        case 'status':
          return {'connected': false, 'connecting': false};
        case 'favorites_get':
          return <String>[];
        case 'analytics':
          return true;
        case 'ping_server':
          return 40;
        case 'probe_server':
          final link = call.arguments['link'] as String;
          probed.add(link);
          if (link == 'vless://dead') {
            throw PlatformException(code: 'PROBE_SERVER', message: 'Сервер не отвечает');
          }
          return {'ok': true, 'ms': 210, 'mode': 'probe'};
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

  testWidgets('probe reports live and dead servers separately', (tester) async {
    tester.view.physicalSize = const Size(393, 851);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(AlphaVpnApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Германия').first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('ПРОВЕРКА'));
    await tester.pumpAndSettle();

    expect(probed, containsAll(<String>['vless://de', 'vless://dead']));
    expect(find.textContaining('210 мс'), findsWidgets);
    expect(find.text('нет ответа'), findsOneWidget);
    expect(find.textContaining('повторить'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
