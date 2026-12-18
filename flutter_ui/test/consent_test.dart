import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/account_center.dart';

/// Registration must not reach the backend until the user accepts the offer and the privacy policy.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('alphavpn/native');
  const events = EventChannel('alphavpn/events');
  final calls = <String>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      switch (call.method) {
        // Классическая светлая тема: эти тесты проверяют прежний экран «Защита».
        case 'theme_get':
          return 0;
        case 'account_identity':
          return <String, dynamic>{'authenticated': false, 'email': ''};
        case 'verification_link':
          return false;
        case 'plans':
          return <Map<String, dynamic>>[
            {'id': '1m', 'name': '1 месяц', 'days': 30, 'price': 199},
          ];
        case 'devices':
          throw PlatformException(code: 'NO_SUB', message: 'нет подписки');
        case 'register':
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
        .setMockMethodCallHandler(channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(events, null);
  });

  Future<void> fillRegistration(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: AccountCenter(email: '', guest: false, connected: false, hasSubscription: false, onAccountChanged: _noop),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Нет аккаунта? Зарегистрироваться'));
    await tester.pump(const Duration(milliseconds: 50));

    await tester.enterText(find.widgetWithText(TextField, 'Email'), 'buyer@example.com');
    await tester.enterText(find.widgetWithText(TextField, 'Пароль'), 'Password123!');
    await tester.enterText(find.widgetWithText(TextField, 'Повторите пароль'), 'Password123!');
    await tester.pump();
  }

  Future<void> submit(WidgetTester tester) async {
    final button = find.text('Создать аккаунт');
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('registration is blocked until the terms are accepted', (tester) async {
    await fillRegistration(tester);

    await submit(tester);

    expect(find.text('Подтвердите согласие с офертой и политикой конфиденциальности'), findsOneWidget);
    expect(calls.contains('register'), isFalse);

    final checkbox = find.byType(Checkbox);
    await tester.ensureVisible(checkbox);
    await tester.pump();
    await tester.tap(checkbox);
    await tester.pump();

    await submit(tester);

    expect(calls.contains('register'), isTrue);
  });

  testWidgets('offer and privacy links are shown next to the consent box', (tester) async {
    await fillRegistration(tester);

    expect(find.text('оферту'), findsOneWidget);
    expect(find.text('политику конфиденциальности'), findsOneWidget);
  });
}

void _noop() {}
