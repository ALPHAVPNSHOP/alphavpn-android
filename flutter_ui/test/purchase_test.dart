import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/account_center.dart';

/// The purchase tab must show the prices the panel publishes, honour promo codes and never leave a
/// dead button in front of a logged-out customer.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const native = MethodChannel('alphavpn/native');
  const events = EventChannel('alphavpn/events');

  Map<String, dynamic>? lastOrder;
  var identityEmail = '';
  var promoValid = true;

  List<Map<String, dynamic>> serverPlans() => [
        {'id': '1m', 'name': '1 месяц', 'days': 30, 'price': 199, 'description': 'Идеально, чтобы попробовать', 'popular': false},
        {'id': '1y', 'name': '1 год', 'days': 365, 'price': 1499, 'description': 'Максимальная выгода', 'popular': true},
      ];

  setUp(() {
    lastOrder = null;
    identityEmail = '';
    promoValid = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
      switch (call.method) {
        // Классическая светлая тема: эти тесты проверяют прежний экран «Защита».
        case 'theme_get':
          return 0;
        case 'plans':
          return serverPlans();
        case 'account_identity':
          return {'authenticated': identityEmail.isNotEmpty, 'email': identityEmail};
        case 'account_orders':
          return <Map<String, dynamic>>[];
        case 'verification_link':
          return false;
        case 'promo_check':
          return {'valid': promoValid, 'percent': promoValid ? 20 : 0, 'reason': promoValid ? '' : 'Промокод не найден'};
        case 'create_order':
          lastOrder = Map<String, dynamic>.from(call.arguments as Map);
          return {'order_id': 'AV-TEST', 'payment_url': 'https://pay.example/1'};
        case 'open_payment':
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

  Future<void> pumpPurchase(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: AccountCenter(
        email: identityEmail,
        guest: identityEmail.isEmpty,
        onAccountChanged: () {},
        connected: false,
        hasSubscription: identityEmail.isNotEmpty,
      )),
    ));
    await tester.pump(const Duration(milliseconds: 60));
  }

  testWidgets('shows the prices published by the server', (tester) async {
    await pumpPurchase(tester);

    expect(find.text('1 месяц'), findsOneWidget);
    expect(find.text('1 год'), findsOneWidget);
    expect(find.text('1499 ₽'), findsOneWidget);
    expect(find.text('Купить за 1499 ₽'), findsOneWidget);
    expect(find.text('1490 ₽'), findsNothing);
    expect(find.text('Популярный'), findsOneWidget);
    expect(find.text('≈ 125 ₽/мес'), findsOneWidget);
  });

  testWidgets('a valid promo code discounts every plan', (tester) async {
    await pumpPurchase(tester);

    await tester.enterText(find.byKey(const ValueKey('promo-field')), 'alpha10');
    await tester.tap(find.text('Применить'));
    await tester.pump(const Duration(milliseconds: 60));

    expect(find.text('−20%'), findsOneWidget);
    expect(find.text('159 ₽'), findsOneWidget);
    expect(find.text('1199 ₽'), findsOneWidget);
    expect(find.text('1499 ₽'), findsOneWidget); // struck-through original
    expect(find.text('Купить за 1199 ₽'), findsOneWidget);
  });

  testWidgets('an unknown promo code says why it was rejected', (tester) async {
    promoValid = false;
    await pumpPurchase(tester);

    await tester.enterText(find.byKey(const ValueKey('promo-field')), 'nope');
    await tester.tap(find.text('Применить'));
    await tester.pump(const Duration(milliseconds: 60));

    expect(find.text('Промокод не найден'), findsWidgets);
    expect(find.text('Купить за 199 ₽'), findsOneWidget);
  });

  testWidgets('a logged-out tap explains itself instead of doing nothing', (tester) async {
    await pumpPurchase(tester);

    await tester.tap(find.text('Купить за 199 ₽'));
    await tester.pump(const Duration(milliseconds: 60));

    expect(find.text('Войдите в аккаунт или создайте его — подписка привязана к аккаунту'), findsOneWidget);
    expect(lastOrder, isNull);
  });

  testWidgets('a signed-in customer sends the promo code with the order', (tester) async {
    identityEmail = 'user@example.com';
    await pumpPurchase(tester);

    await tester.enterText(find.byKey(const ValueKey('promo-field')), 'alpha10');
    await tester.tap(find.text('Применить'));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.text('Купить за 159 ₽'));
    await tester.pump(const Duration(milliseconds: 60));

    expect(lastOrder, isNotNull);
    expect(lastOrder!['plan_id'], '1m');
    expect(lastOrder!['promo'], 'ALPHA10');
  });
}
