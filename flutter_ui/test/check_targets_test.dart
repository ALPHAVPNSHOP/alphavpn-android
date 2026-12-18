import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:alphavpn/av_live.dart';

/// Проверка сайтов должна идти сквозь туннель: само приложение исключено из
/// своего же VPN, поэтому прямой запрос мерил бы доступ оператора, а не сервер.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const native = MethodChannel('alphavpn/native');
  final calls = <MethodCall>[];

  void mockHandler(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, handler);
  }

  tearDown(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(native, null);
  });

  test('цели проверяются нативным методом, а не напрямую из Dart', () async {
    mockHandler((call) async {
      calls.add(call);
      return <String, dynamic>{
        'ok': true,
        'mode': 'tunnel',
        'results': <Map<String, dynamic>>[
          {'name': 'Instagram', 'ok': true, 'ms': 420, 'code': 200},
          {'name': 'YouTube', 'ok': false, 'ms': 6000, 'code': 0},
        ],
      };
    });

    final proofs = await avProveSites([
      {'name': 'Instagram', 'url': 'https://www.instagram.com/'},
      {'name': 'YouTube', 'url': 'https://www.youtube.com/'},
    ]);

    expect(calls.single.method, 'prove_sites');
    final args = calls.single.arguments as Map;
    expect((args['targets'] as List).length, 2);
    expect(args['timeout_ms'], 6000);
    expect(proofs.map((p) => p.name).toList(), ['Instagram', 'YouTube']);
    expect(proofs.map((p) => p.ok).toList(), [true, false]);
    expect(proofs.first.ms, 420);
  });

  test('без подключённого туннеля отчёт не отправляется', () async {
    mockHandler((call) async => <String, dynamic>{'ok': false, 'error': 'not_connected'});

    final proofs = await avProveSites([
      {'name': 'Instagram', 'url': 'https://www.instagram.com/'},
    ]);

    expect(proofs, isEmpty);
  });

  test('пустой список целей не дергает нативный слой', () async {
    mockHandler((call) async {
      calls.add(call);
      return <String, dynamic>{'ok': true, 'results': <Map<String, dynamic>>[]};
    });

    expect(await avProveSites(const []), isEmpty);
    expect(calls, isEmpty);
  });
}
