import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/main.dart';

/// Тема «Пульс»: терминальный экран с лентой состояния туннеля, живым графиком
/// трафика, телеметрией и журналом `/var/log/tunnel`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const native = MethodChannel('alphavpn/native');
  const events = EventChannel('alphavpn/events');

  void mockNative({bool connected = false, String exitIp = '84.75.64.56', String logs = ''}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
      switch (call.method) {
        case 'theme_get':
          return 2;
        case 'onboarding_seen':
          return true;
        case 'app_version':
          return {'code': 74, 'name': '3.19.4'};
        case 'servers':
          return <Map<String, dynamic>>[
            {'name': 'Германия · Frankfurt', 'link': 'vless://de'},
          ];
        case 'status':
          return {'connected': connected, 'connecting': false};
        case 'favorites_get':
          return <String>[];
        case 'session_traffic':
          return {
            'rx': 734003200,
            'tx': 104857600,
            'rxRate': 52428,
            'txRate': 13107,
            'since': 0,
            'running': connected,
          };
        case 'exit_ip':
          return exitIp;
        case 'logs_get':
          return logs;
        case 'refresh':
          return {
            'guest': false,
            'connected': connected,
            'access': 'Активен',
            'traffic': '700 МБ из 10 ГБ',
            'usage': '7%',
            'used': '700 МБ',
            'limit': '10 ГБ',
            'expiry': '18.01.2027',
            'daysText': 'осталось 34 дня',
            'servers': <Map<String, dynamic>>[
              {'name': 'Германия · Frankfurt', 'link': 'vless://de'},
            ],
          };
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

  Future<void> pumpApp(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AlphaVpnApp());
    await tester.pump(const Duration(milliseconds: 80));
  }

  for (final size in const [Size(393, 851), Size(360, 740), Size(320, 640)]) {
    testWidgets('terminal screen fits ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      mockNative();
      await pumpApp(tester, size);

      expect(tester.takeException(), isNull);
      expect(find.text('[ TUNNEL: '), findsOneWidget);
      expect(find.text('DOWN'), findsOneWidget);
      expect(find.text('TRAFFIC / LIVE'), findsOneWidget);
      expect(find.text('PING'), findsOneWidget);
      expect(find.text('SESSION'), findsOneWidget);
      expect(find.text('TOTAL'), findsOneWidget);
      expect(find.text('PROTO'), findsOneWidget);
      expect(find.text('▶ ESTABLISH TUNNEL'), findsOneWidget);

      // Кнопка подключения не должна уезжать под нижнюю навигацию.
      final button = find.text('▶ ESTABLISH TUNNEL');
      final nav = tester.getRect(find.byKey(const ValueKey('modern-nav')));
      expect(tester.getRect(button).bottom, lessThanOrEqualTo(nav.top));
    });
  }

  testWidgets('disconnected screen exposes the address and the node', (tester) async {
    mockNative();
    await pumpApp(tester, const Size(393, 851));

    expect(find.text('[EXPOSED]'), findsOneWidget);
    expect(find.text('IP: '), findsOneWidget);
    expect(find.text('SUBSCRIPTION'), findsOneWidget);
    expect(find.text('/var/log/tunnel'), findsOneWidget);
    expect(find.text('NODE: '), findsOneWidget);
    expect(find.text('Германия · Frankfurt'), findsOneWidget);
  });

  testWidgets('connected tunnel masks the address and shows the exit IP', (tester) async {
    mockNative(connected: true, logs: '[2026-12-15 05:00:00] [VPN] Туннель успешно подключён\n');
    await pumpApp(tester, const Size(393, 851));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('UP'), findsOneWidget);
    expect(find.text('[MASKED]'), findsOneWidget);
    expect(find.text('84.75.64.56'), findsOneWidget);
    expect(find.text('■ TERMINATE TUNNEL'), findsOneWidget);
    // Строка журнала попадает в карточку /var/log/tunnel.
    expect(find.textContaining('успешно подключён'), findsOneWidget);
  });

  testWidgets('the node row opens the location picker', (tester) async {
    mockNative();
    await pumpApp(tester, const Size(393, 851));

    await tester.tap(find.text('NODE: '));
    await tester.pumpAndSettle();

    expect(find.text('Локации'), findsOneWidget);
  });

  testWidgets('the subscription row opens the subscription tab', (tester) async {
    mockNative();
    await pumpApp(tester, const Size(393, 851));

    await tester.tap(find.text('SUBSCRIPTION'));
    await tester.pumpAndSettle();

    expect(find.text('Подписка'), findsWidgets);
  });
}
