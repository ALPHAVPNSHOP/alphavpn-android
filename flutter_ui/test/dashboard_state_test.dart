import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/main.dart';

/// The dashboard used to leave a large empty area under the connect button for signed-in users.
/// The state block fills it: subscription details when idle, live session numbers when connected.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const native = MethodChannel('alphavpn/native');
  const events = EventChannel('alphavpn/events');

  void mockNative({required Map<String, dynamic> refresh, String exitIp = '92.63.1.7'}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
      switch (call.method) {
        // Классическая светлая тема: эти тесты проверяют прежний экран «Защита».
        case 'theme_get':
          return 0;
        case 'app_version':
          return {'code': 38, 'name': '3.9.1'};
        case 'servers':
          return <Map<String, dynamic>>[
            {'name': 'Германия', 'link': 'vless://de'},
            {'name': 'Нидерланды', 'link': 'vless://nl'},
            {'name': 'Финляндия', 'link': 'vless://fi'},
          ];
        case 'status':
          return {'connected': false, 'connecting': false};
        case 'favorites_get':
          return <String>[];
        case 'refresh':
          return refresh;
        case 'session_traffic':
          return {'rx': 5242880, 'tx': 1048576, 'rxRate': 2048, 'txRate': 512, 'since': 0, 'running': true};
        case 'exit_ip':
          return exitIp;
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

  Future<void> pumpDashboard(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(AlphaVpnApp());
    await tester.pump(const Duration(milliseconds: 60));
  }

  testWidgets('signed-in user sees the plan, days left and the renew action', (tester) async {
    final expiresAt = DateTime.now().add(const Duration(days: 14)).millisecondsSinceEpoch ~/ 1000;
    mockNative(refresh: {
      'guest': false,
      'connected': false,
      'servers': [
        {'name': 'Германия', 'link': 'vless://de'},
        {'name': 'Нидерланды', 'link': 'vless://nl'},
      ],
      'access': 'Подписка активна • до 30.12.2026',
      'expireEpoch': expiresAt,
      'traffic': '12.4 ГБ из 50 ГБ',
      'used': '12.4 ГБ',
      'limit': '50 ГБ',
      'usage': '25%',
      'expiry': '30.12.2026',
      'email': 'buyer@example.com',
      'plan': '1 месяц',
    });

    await pumpDashboard(tester, const Size(393, 851));

    expect(tester.takeException(), isNull);
    expect(find.text('14 дней'), findsWidgets);
    expect(find.textContaining('12.4 ГБ из 50 ГБ'), findsOneWidget);
    expect(find.textContaining('до 30.12.2026'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the dashboard prints the strings the server formatted', (tester) async {
    // /api/me returns ready-made text; the app must not re-derive it, otherwise
    // the site and the app drift apart again ("113.2 ГБ из Бе…").
    final expiresAt = DateTime.now().add(const Duration(days: 399)).millisecondsSinceEpoch ~/ 1000;
    mockNative(refresh: {
      'guest': false,
      'connected': false,
      'servers': [
        {'name': 'Германия', 'link': 'vless://de'},
      ],
      'access': 'Подписка активна • до 19.01.2028',
      'expireEpoch': expiresAt,
      'traffic': '113.5 ГБ из Безлимит',
      'used': '113.5 ГБ',
      'limit': 'Безлимит',
      'trafficLine': '113.5 ГБ · безлимит',
      'daysText': 'осталось 399 дней',
      'usage': '∞',
      'expiry': '19.01.2028',
      'email': 'buyer@example.com',
    });

    await pumpDashboard(tester, const Size(393, 851));

    expect(tester.takeException(), isNull);
    expect(find.textContaining('осталось 399 дней'), findsOneWidget);
    expect(find.textContaining('113.5 ГБ · безлимит'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('connected session shows the timer, session traffic and exit address', (tester) async {
    final expiresAt = DateTime.now().add(const Duration(days: 9)).millisecondsSinceEpoch ~/ 1000;
    mockNative(refresh: {
      'guest': false,
      'connected': true,
      'servers': [
        {'name': 'Германия', 'link': 'vless://de'},
      ],
      'access': 'Подписка активна • до 25.12.2026',
      'expireEpoch': expiresAt,
      'traffic': '1.2 ГБ из 50 ГБ',
      'used': '1.2 ГБ',
      'limit': '50 ГБ',
      'usage': '2%',
      'expiry': '25.12.2026',
      'email': 'buyer@example.com',
      'plan': '1 месяц',
    });

    await pumpDashboard(tester, const Size(393, 851));
    await tester.pump(const Duration(milliseconds: 60));

    expect(tester.takeException(), isNull);
    expect(find.text('сессия'), findsOneWidget);
    expect(find.text('ваш IP'), findsOneWidget);
    expect(find.text('92.63.1.7'), findsOneWidget);
    expect(find.text('92.63.1.7'), findsOneWidget);
    // The plan block stays on screen while connected: the days counter is the
    // only place a user can see how long the tunnel will keep working.
    expect(find.textContaining('до 25.12.2026'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the subscription card fits a 320 dp screen', (tester) async {
    final expiresAt = DateTime.now().add(const Duration(days: 14)).millisecondsSinceEpoch ~/ 1000;
    mockNative(refresh: {
      'guest': false,
      'connected': false,
      'servers': [
        {'name': 'Германия', 'link': 'vless://de'},
        {'name': 'Нидерланды', 'link': 'vless://nl'},
      ],
      'access': 'Подписка активна • до 30.12.2026',
      'expireEpoch': expiresAt,
      'traffic': '12.4 ГБ из 50 ГБ',
      'used': '12.4 ГБ',
      'limit': '50 ГБ',
      'usage': '25%',
      'expiry': '30.12.2026',
      'email': 'buyer@example.com',
      'plan': '1 месяц',
    });

    await pumpDashboard(tester, const Size(320, 640));

    expect(tester.takeException(), isNull);
    expect(find.text('14 дней'), findsWidgets);
    expect(find.textContaining('30.12.2026'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('guest keeps the trial card and gets no extra block', (tester) async {
    final expiresAt = DateTime.now().add(const Duration(days: 2)).millisecondsSinceEpoch ~/ 1000;
    mockNative(refresh: {
      'guest': true,
      'connected': false,
      'servers': [
        {'name': 'Германия', 'link': 'vless://de'},
      ],
      'access': 'Пробный доступ • 1 устройство • 2 дня',
      'expireEpoch': expiresAt,
      'traffic': '0.1 ГБ из 1 ГБ',
      'used': '0.1 ГБ',
      'limit': '1 ГБ',
      'usage': '10%',
      'expiry': '18.12.2026',
      'email': '',
      'plan': '',
    });

    await pumpDashboard(tester, const Size(393, 851));

    expect(tester.takeException(), isNull);
    expect(find.text('ПРОБНАЯ ПОДПИСКА'), findsOneWidget);
    expect(find.textContaining('осталось 2 дня'), findsNothing);

    await tester.pumpWidget(const SizedBox());
  });
}
