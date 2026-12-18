import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/av_live.dart';
import 'package:alphavpn/main.dart';

/// Блок самодиагностики убран с главного экрана по просьбе владельца.
/// Тест держит это решение: если блок вернётся, он упадёт.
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
          return {'code': 61, 'name': '3.16.1'};
        case 'servers':
          return <Map<String, dynamic>>[
            {'name': 'Германия', 'link': 'vless://de', 'flag': '🇩🇪'},
          ];
        case 'status':
          return {'connected': false, 'connecting': false};
        case 'carrier_name':
          return 'МТС';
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
    testWidgets(
        'dashboard keeps ping and traffic and has no self-heal block on '
        '${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(AlphaVpnApp());
      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.takeException(), isNull);
      expect(find.text('НЕ РАБОТАЕТ?'), findsNothing);
      expect(find.text('ЧТО ОТКРЫВАЕТСЯ'), findsNothing);
      expect(find.text('Что открывается через VPN'), findsNothing);
      expect(find.text('МБ/с вниз'), findsOneWidget);
      expect(find.text('МБ/с вверх'), findsOneWidget);
    });
  }

  test('transport detection matches what the backend expects', () {
    expect(avTransportFromLink('vless://uuid@host:443?security=reality&type=tcp#DE'), 'vless-reality');
    expect(avTransportFromLink('vless://uuid@host:443?type=ws&security=tls#DE'), 'vless-ws-tls');
    expect(avTransportFromLink('vless://uuid@host:443?type=grpc&security=tls#DE'), 'vless-grpc');
    expect(avTransportFromLink('vless://uuid@host:443?type=tcp#DE'), 'vless-plain');
    expect(avTransportFromLink('ss://something'), '');
  });
}
