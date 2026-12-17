import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alphavpn/split_tunnel_page.dart';
import 'package:alphavpn/support_page.dart';

const _channel = MethodChannel('alphavpn/native');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> calls;

  void mock(Future<Object?> Function(MethodCall call) handler) {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      return handler(call);
    });
  }

  group('SplitTunnelPage', () {
    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SplitTunnelPage(header: const Text('HDR'), connected: false)),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('marks an app as bypassing the tunnel', (tester) async {
      mock((call) async => switch (call.method) {
            'split_selected' => <String>[],
            'split_apps' => [
                {'package': 'com.bank', 'label': 'Bank', 'system': false},
                {'package': 'com.shop', 'label': 'Shop', 'system': false},
              ],
            'split_icon' => null,
            'split_set' => (call.arguments as Map)['packages'],
            _ => null,
          });

      await pump(tester);

      expect(find.text('Весь трафик идёт через VPN'), findsOneWidget);
      expect(find.text('Bank'), findsOneWidget);

      await tester.tap(find.text('Bank'));
      await tester.pumpAndSettle();

      final saved = calls.lastWhere((c) => c.method == 'split_set');
      expect((saved.arguments as Map)['packages'], contains('com.bank'));
      expect(find.text('Мимо VPN: 1 приложение'), findsOneWidget);
      expect(find.text('мимо VPN'), findsOneWidget);
    });

    testWidgets('only mode routes just the ticked apps through the tunnel', (tester) async {
      mock((call) async => switch (call.method) {
            'split_selected' => <String>[],
            'split_mode' => 'bypass',
            'split_apps' => [
                {'package': 'com.bank', 'label': 'Bank', 'system': false},
              ],
            'split_icon' => null,
            'split_set' => (call.arguments as Map)['packages'],
            'split_mode_set' => (call.arguments as Map)['mode'],
            _ => null,
          });

      await pump(tester);
      expect(find.text('МИМО VPN'), findsOneWidget);
      expect(find.text('через VPN'), findsOneWidget);

      await tester.tap(find.text('ТОЛЬКО ЧЕРЕЗ VPN'));
      await tester.pumpAndSettle();

      final saved = calls.lastWhere((c) => c.method == 'split_mode_set');
      expect((saved.arguments as Map)['mode'], 'only');
      expect(find.textContaining('Через VPN идут только отмеченные'), findsOneWidget);

      await tester.tap(find.text('Bank'));
      await tester.pumpAndSettle();

      expect(find.text('Только через VPN: 1 приложение'), findsOneWidget);
      expect(find.text('через VPN'), findsOneWidget);
    });

    testWidgets('search narrows the list', (tester) async {
      mock((call) async => switch (call.method) {
            'split_selected' => <String>[],
            'split_apps' => [
                {'package': 'com.bank', 'label': 'Bank', 'system': false},
                {'package': 'com.shop', 'label': 'Shop', 'system': false},
              ],
            _ => null,
          });

      await pump(tester);
      await tester.enterText(find.byType(TextField).first, 'sho');
      await tester.pumpAndSettle();

      expect(find.text('Shop'), findsOneWidget);
      expect(find.text('Bank'), findsNothing);
    });
  });

  group('SupportPage', () {
    testWidgets('creates a ticket and opens the thread', (tester) async {
      mock((call) async => switch (call.method) {
            'support_list' => {'guest': false, 'tickets': <Map<String, dynamic>>[]},
            'support_create' => {'id': 'T-1', 'status': 'open'},
            'support_ticket' => {
                'ticket': {'id': 'T-1', 'subject': 'Не подключается', 'status': 'open'},
                'messages': [
                  {'author': 'client', 'body': 'Не подключается на Wi-Fi', 'created_at': '2026-12-16T10:00:00Z'},
                  {'author': 'admin', 'body': 'Проверьте сервер', 'created_at': '2026-12-16T10:05:00Z'},
                ],
              },
            _ => null,
          });

      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: SupportPage(header: Text('HDR'), signedIn: true, accountEmail: 'a@b.c')),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Обращений пока нет. Опишите проблему — ответим здесь.'), findsOneWidget);

      await tester.tap(find.text('НОВОЕ ОБРАЩЕНИЕ'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'Не подключается');
      await tester.enterText(find.byType(TextField).at(1), 'Не подключается на Wi-Fi');
      await tester.tap(find.text('ОТПРАВИТЬ'));
      await tester.pumpAndSettle();

      final created = calls.firstWhere((c) => c.method == 'support_create');
      final args = created.arguments as Map;
      expect(args['subject'], 'Не подключается');
      expect(args['message'], 'Не подключается на Wi-Fi');

      expect(find.text('Проверьте сервер'), findsOneWidget);
      expect(find.text('Не подключается на Wi-Fi'), findsOneWidget);
    });

    testWidgets('guest mode asks for an email', (tester) async {
      mock((call) async => switch (call.method) {
            'support_list' => {'guest': true, 'tickets': <Map<String, dynamic>>[]},
            _ => null,
          });

      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: SupportPage(header: Text('HDR'), signedIn: false, accountEmail: '')),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('НОВОЕ ОБРАЩЕНИЕ'));
      await tester.pumpAndSettle();

      expect(find.text('Email для ответа'), findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(3));
    });
  });
}
