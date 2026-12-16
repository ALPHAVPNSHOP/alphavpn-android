import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/main.dart';

/// The app must survive its own startup: initState fires several platform calls whose answers are
/// missing on a bare test host, and any throw there used to leave a blank screen on real devices.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const native = MethodChannel('alphavpn/native');
  const events = EventChannel('alphavpn/events');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, (call) async {
      switch (call.method) {
        case 'app_version':
          return {'code': 30, 'name': '3.7.3'};
        case 'servers':
          return <Map<String, dynamic>>[];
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

  testWidgets('startup renders the connection tab without throwing', (tester) async {
    await tester.pumpWidget(AlphaVpnApp());
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
    expect(find.byType(Scaffold), findsWidgets);
    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
