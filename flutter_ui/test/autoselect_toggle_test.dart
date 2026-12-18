import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/main.dart';

/// The autoselect switch in the location sheet looked dead: the sheet is built by a
/// StatefulBuilder, so the parent setState never repainted it and the tap was lost.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const native = MethodChannel('alphavpn/native');
  const events = EventChannel('alphavpn/events');

  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
      calls.add(call);
      switch (call.method) {
        // Классическая светлая тема: эти тесты проверяют прежний экран «Защита».
        case 'theme_get':
          return 0;
        case 'app_version':
          return {'code': 71, 'name': '3.19.1'};
        case 'servers':
          return <Map<String, dynamic>>[
            {'name': 'Германия · Frankfurt', 'link': 'vless://de'},
            {'name': 'Нидерланды · Amsterdam', 'link': 'vless://nl'},
          ];
        case 'status':
          return {'connected': false, 'connecting': false};
        case 'refresh':
          return {
            'guest': false,
            'email': 'user@example.com',
            'active': true,
            'connected': false,
            'access': 'Активен',
            'traffic': '0 Б',
            'usage': '0 Б',
            'expireEpoch': 0,
            'servers': <Map<String, dynamic>>[
              {'name': 'Германия · Frankfurt', 'link': 'vless://de'},
              {'name': 'Нидерланды · Amsterdam', 'link': 'vless://nl'},
            ],
          };
        case 'favorites_get':
          return <String>[];
        case 'auto_connect_get':
          return false;
        case 'auto_connect_set':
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

  Future<void> openPicker(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(AlphaVpnApp());
    await tester.pump(const Duration(milliseconds: 300));
    final skip = find.text('Пропустить');
    if (skip.evaluate().isNotEmpty) {
      await tester.tap(skip);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Нажмите, чтобы сменить'));
    await tester.pumpAndSettle();
  }

  testWidgets('tapping the autoselect row saves the setting', (tester) async {
    await openPicker(tester);

    expect(find.text('Автовыбор'), findsOneWidget);
    await tester.tap(find.text('Автовыбор'));
    await tester.pumpAndSettle();

    final saved = calls.where((c) => c.method == 'auto_connect_set').toList();
    expect(saved, hasLength(1));
    expect(saved.single.arguments, {'enabled': true});

    // Второе нажатие снимает галочку, не закрывая шторку.
    await tester.tap(find.text('Автовыбор'));
    await tester.pumpAndSettle();
    expect(calls.where((c) => c.method == 'auto_connect_set').last.arguments, {'enabled': false});
    expect(find.text('Автовыбор'), findsOneWidget);
  });

  testWidgets('the autoselect row repaints after the tap', (tester) async {
    await openPicker(tester);

    Alignment alignmentOfSwitch() {
      final knob = find.descendant(
        of: find.ancestor(of: find.text('Автовыбор'), matching: find.byType(Row)).first,
        matching: find.byType(AnimatedAlign),
      );
      return tester.widget<AnimatedAlign>(knob).alignment as Alignment;
    }

    expect(alignmentOfSwitch(), Alignment.centerLeft);
    await tester.tap(find.text('Автовыбор'));
    await tester.pumpAndSettle();
    expect(alignmentOfSwitch(), Alignment.centerRight);
  });
}
