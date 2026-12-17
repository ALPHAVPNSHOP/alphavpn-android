import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/av_live.dart';
import 'package:alphavpn/main.dart';

/// The dashboard gained a proof-of-work block and a "НЕ РАБОТАЕТ?" button.
/// Both must fit on the smallest phones without pushing the pinned row out.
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
    testWidgets('self-heal entry points fit on ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(AlphaVpnApp());
      await tester.pump(const Duration(milliseconds: 50));

      expect(tester.takeException(), isNull);
      expect(find.text('НЕ РАБОТАЕТ?'), findsOneWidget);
      expect(find.text('ЧТО ОТКРЫВАЕТСЯ'), findsOneWidget);
      expect(find.text('ПИНГ'), findsOneWidget);
    });
  }

  testWidgets('proof chips appear once the check returns results', (tester) async {
    tester.view.physicalSize = const Size(393, 851);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(AlphaVpnApp());
    await tester.pump(const Duration(milliseconds: 50));

    final dynamic state = tester.state(find.byType(Home));
    state.setState(() {
      state.proof = const [
        AvProof('Instagram', true, 1240),
        AvProof('YouTube', false, 6000),
      ];
    });
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Что открывается через VPN'), findsOneWidget);
    expect(find.text('Instagram · 1240 мс'), findsOneWidget);
    expect(find.text('YouTube · не открылся'), findsOneWidget);
  });

  test('transport detection matches what the backend expects', () {
    expect(avTransportFromLink('vless://uuid@host:443?security=reality&type=tcp#DE'), 'vless-reality');
    expect(avTransportFromLink('vless://uuid@host:443?type=ws&security=tls#DE'), 'vless-ws-tls');
    expect(avTransportFromLink('vless://uuid@host:443?type=grpc&security=tls#DE'), 'vless-grpc');
    expect(avTransportFromLink('vless://uuid@host:443?type=tcp#DE'), 'vless-plain');
    expect(avTransportFromLink('ss://something'), '');
  });
}
